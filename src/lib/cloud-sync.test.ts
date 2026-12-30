/* eslint-disable @typescript-eslint/no-explicit-any */
import { beforeEach, describe, expect, it, vi } from "vitest";

// In-memory stand-in for the two Supabase tables.
const h = vi.hoisted(() => ({
  days: new Map<string, unknown>(), users: new Map<string, Record<string, unknown>>(),
  offline: false, onUpsert: null as null | (() => void),
}));

vi.mock("@/lib/supabase", () => ({
  supabase: {
    from: (table: string) => {
      const q = { user: "", from: 0, to: Infinity, rows: null as null | Record<string, unknown>[], single: false };
      const run = () => {
        if (h.offline) return { data: null, error: new Error("offline") };
        if (q.rows) {
          for (const r of q.rows) {
            if (table === "daily_data") h.days.set(`${r.user_id}|${r.date}`, r.data);
            else h.users.set(r.user_id as string, { ...h.users.get(r.user_id as string), ...r });
          }
          h.onUpsert?.();
          return { data: null, error: null };
        }
        if (q.single) return { data: h.users.get(q.user) ?? null, error: null };
        const all = [...h.days].filter(([k]) => k.startsWith(q.user + "|")).sort()
          .map(([k, data]) => ({ date: k.split("|")[1], data }));
        return { data: all.slice(q.from, q.to + 1), error: null };
      };
      const b: any = {
        select: () => b, order: () => b,
        eq: (_: string, v: string) => { q.user = v; return b; },
        range: (f: number, t: number) => { q.from = f; q.to = t; return b; },
        upsert: (r: any) => { q.rows = Array.isArray(r) ? r : [r]; return b; },
        maybeSingle: () => { q.single = true; return b; },
        then: (ok: any, no: any) => Promise.resolve().then(run).then(ok, no),
      };
      return b;
    },
  },
}));

import { isSyncDue, saveSynced, setSyncUser, syncWithCloud } from "./cloud-sync";

const DAY = "kala_data_2026-03-01";
const local = (k: string) => JSON.parse(localStorage.getItem(k) ?? "null");
const pending = () => local("kala_sync_pending") ?? [];

beforeEach(() => {
  localStorage.clear(); h.days.clear(); h.users.clear();
  h.offline = false; h.onUpsert = null; setSyncUser(null);
});

describe("cloud sync", () => {
  it("uploads guest data on first sign-in, but the cloud wins where both exist", async () => {
    saveSynced(DAY, { v: "guest" });
    saveSynced("kala_data_2026-03-02", { v: "guest" });
    saveSynced("kala_quran_progress", { lastSurah: 2 });
    h.days.set("A|2026-03-01", { v: "cloud" });
    await syncWithCloud("A");
    expect(local(DAY)).toEqual({ v: "cloud" });
    expect(h.days.get("A|2026-03-02")).toEqual({ v: "guest" });
    expect(h.users.get("A")?.quran_progress).toEqual({ lastSurah: 2 });
    expect(pending()).toEqual([]);
  });

  it("keeps offline edits and sends them later instead of losing them to old cloud data", async () => {
    h.days.set("A|2026-03-01", { v: "old" });
    await syncWithCloud("A");
    setSyncUser("A");
    h.offline = true;
    saveSynced(DAY, { v: "new" });
    await expect(syncWithCloud("A")).rejects.toThrow("offline");
    expect(local(DAY)).toEqual({ v: "new" });
    expect(isSyncDue("A")).toBe(true);
    h.offline = false;
    await syncWithCloud("A");
    expect(h.days.get("A|2026-03-01")).toEqual({ v: "new" });
    expect(isSyncDue("A")).toBe(false);
  });

  it("does not leak one account's data into another on a shared device", async () => {
    saveSynced(DAY, { v: "A" });
    await syncWithCloud("A");
    await syncWithCloud("B");
    expect(localStorage.getItem(DAY)).toBeNull();
    expect([...h.days.keys()]).toEqual(["A|2026-03-01"]);
  });

  it("keeps a key pending when it is edited while being uploaded", async () => {
    await syncWithCloud("A");
    saveSynced(DAY, { v: 1 });
    h.onUpsert = () => { h.onUpsert = null; saveSynced(DAY, { v: 2 }); };
    await syncWithCloud("A");
    expect(local(DAY)).toEqual({ v: 2 });
    expect(pending()).toEqual([DAY]);
  });

  it("loads more than one page of days", async () => {
    for (let i = 0; i < 1100; i++) {
      h.days.set(`A|${new Date(Date.UTC(2024, 0, 1 + i)).toISOString().slice(0, 10)}`, { i });
    }
    await syncWithCloud("A");
    expect(Object.keys(localStorage).filter((k) => k.startsWith("kala_data_"))).toHaveLength(1100);
  });

  it("never queues an impossible date from an imported file", () => {
    saveSynced("kala_data_2026-02-31", {});
    saveSynced("kala_data_foo", {});
    expect(pending()).toEqual([]);
  });
});
