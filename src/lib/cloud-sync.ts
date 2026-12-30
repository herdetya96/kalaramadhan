import { supabase } from "@/lib/supabase";

// localStorage is the working copy; Supabase is a per-user copy of it.
// Every edit marks its key as pending until the cloud has it, so edits made
// offline are sent later and are never overwritten by older cloud data.

const DAY_PREFIX = "kala_data_";
const USER_COLUMNS: Record<string, string> = {
  kala_quran_progress: "quran_progress",
  kala_quran_bookmarks: "quran_bookmarks",
  kala_quran_khatam: "quran_khatam",
};

const PENDING_KEY = "kala_sync_pending";
const OWNER_KEY = "kala_sync_owner"; // user id the local data belongs to
const LAST_SYNC_KEY = "kala_last_sync";
const SYNC_COOLDOWN_MS = 5 * 60 * 1000;
const PAGE_SIZE = 500; // PostgREST returns at most 1000 rows per request

/** Fired on window when a sync changed local data, so open pages can re-read it. */
export const SYNCED_EVENT = "kala-cloud-synced";

let activeUser: string | null = null;
export const setSyncUser = (userId: string | null) => { activeUser = userId; };

// One sync job at a time, so an older write can't land after a newer one.
let queue: Promise<unknown> = Promise.resolve();
const enqueue = (job: () => Promise<void>): Promise<void> => {
  const run = queue.then(job);
  queue = run.catch(() => {});
  return run;
};

const isRealDate = (s: string) => {
  const d = new Date(s);
  return !isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
};
const isSyncKey = (key: string) =>
  key in USER_COLUMNS || (key.startsWith(DAY_PREFIX) && isRealDate(key.slice(DAY_PREFIX.length)));
const localSyncKeys = () => Object.keys(localStorage).filter(isSyncKey);

const getPending = (): string[] => JSON.parse(localStorage.getItem(PENDING_KEY) || "[]");
const setPending = (keys: string[]) => localStorage.setItem(PENDING_KEY, JSON.stringify([...new Set(keys)]));

/** Save to this device now, and to the cloud when signed in and online. */
export function saveSynced(key: string, value: unknown): void {
  localStorage.setItem(key, JSON.stringify(value));
  if (!isSyncKey(key)) return;
  setPending([...getPending(), key]);
  const userId = activeUser;
  if (userId && navigator.onLine) {
    enqueue(() => pushPending(userId)).catch((err) => console.warn("[Kala Sync] push failed, will retry:", err));
  }
}

export function isSyncDue(userId: string): boolean {
  return (
    localStorage.getItem(OWNER_KEY) !== userId ||
    getPending().length > 0 ||
    Date.now() - Number(localStorage.getItem(LAST_SYNC_KEY) || 0) > SYNC_COOLDOWN_MS
  );
}

/** Push pending edits, then pull. Rejects if the cloud can't be reached; nothing is lost. */
export const syncWithCloud = (userId: string): Promise<void> => enqueue(() => sync(userId));

async function pushPending(userId: string): Promise<void> {
  // Data not yet claimed by this user is handled by the first full sync.
  if (localStorage.getItem(OWNER_KEY) !== userId) return;

  const sent = new Map<string, string | null>();
  const days: { user_id: string; date: string; data: unknown }[] = [];
  const userRow: Record<string, unknown> = {};
  for (const key of getPending()) {
    const raw = localStorage.getItem(key);
    sent.set(key, raw);
    if (raw === null) continue;
    let value: unknown;
    try { value = JSON.parse(raw); } catch { continue; }
    if (key in USER_COLUMNS) userRow[USER_COLUMNS[key]] = value;
    else days.push({ user_id: userId, date: key.slice(DAY_PREFIX.length), data: value });
  }

  for (let i = 0; i < days.length; i += PAGE_SIZE) {
    const { error } = await supabase.from("daily_data")
      .upsert(days.slice(i, i + PAGE_SIZE));
    if (error) throw error;
  }
  if (Object.keys(userRow).length > 0) {
    const { error } = await supabase.from("user_data")
      .upsert({ user_id: userId, ...userRow });
    if (error) throw error;
  }

  // Keys edited again while the request was running stay pending.
  setPending(getPending().filter((k) => !sent.has(k) || localStorage.getItem(k) !== sent.get(k)));
}

async function fetchCloud(userId: string): Promise<Map<string, string>> {
  const cloud = new Map<string, string>();
  for (let from = 0; ; from += PAGE_SIZE) {
    const { data, error } = await supabase.from("daily_data").select("date, data")
      .eq("user_id", userId).order("date").range(from, from + PAGE_SIZE - 1);
    if (error) throw error;
    for (const row of data) cloud.set(DAY_PREFIX + row.date, JSON.stringify(row.data));
    if (data.length < PAGE_SIZE) break;
  }
  const { data, error } = await supabase.from("user_data").select("*")
    .eq("user_id", userId).maybeSingle();
  if (error) throw error;
  for (const [key, column] of Object.entries(USER_COLUMNS)) {
    if (data?.[column] != null) cloud.set(key, JSON.stringify(data[column]));
  }
  return cloud;
}

async function sync(userId: string): Promise<void> {
  const owner = localStorage.getItem(OWNER_KEY);
  const firstSync = owner !== userId;
  let changed = false;

  if (firstSync) {
    // Another account's data must not end up in this one. It is already in that account's cloud copy.
    if (owner) {
      localSyncKeys().forEach((k) => localStorage.removeItem(k));
      localStorage.removeItem(OWNER_KEY);
      changed = true;
    }
    setPending([]);
  } else {
    await pushPending(userId);
  }

  const cloud = await fetchCloud(userId);

  const pending = new Set(getPending()); // edits made while we were fetching
  for (const [key, value] of cloud) {
    if (pending.has(key) || localStorage.getItem(key) === value) continue;
    localStorage.setItem(key, value);
    changed = true;
  }

  if (firstSync) {
    // Guest data joins the account: the cloud wins where both exist, the rest is uploaded.
    setPending([...pending, ...localSyncKeys().filter((k) => !cloud.has(k))]);
    localStorage.setItem(OWNER_KEY, userId);
  }
  if (changed) window.dispatchEvent(new Event(SYNCED_EVENT));
  if (firstSync) await pushPending(userId);
  localStorage.setItem(LAST_SYNC_KEY, String(Date.now()));
}
