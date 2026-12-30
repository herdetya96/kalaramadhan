import { useState, type FormEvent } from "react";
import { useNavigate } from "react-router-dom";
import { Loader2 } from "lucide-react";
import { toast } from "sonner";
import { useAuth } from "@/contexts/AuthContext";
import { authErrorMessage } from "@/lib/auth-schemas";
import { supabase } from "@/lib/supabase";

// Opened from the reset email. The link signs the user in, then they pick a new password here.
const ResetPasswordPage = () => {
  const navigate = useNavigate();
  const { user, loading } = useAuth();
  const [password, setPassword] = useState("");
  const [isSaving, setIsSaving] = useState(false);

  const handleSubmit = async (e: FormEvent) => {
    e.preventDefault();
    setIsSaving(true);
    const { error } = await supabase.auth.updateUser({ password });
    setIsSaving(false);
    if (error) {
      toast.error(authErrorMessage(error, "Gagal menyimpan password, coba lagi"));
      return;
    }
    toast.success("Password baru disimpan");
    navigate("/login", { replace: true }); // signed in already, so this continues to the app
  };

  return (
    <div className="flex min-h-screen flex-col items-center justify-center gap-6 bg-background px-6 py-12 mx-auto max-w-md">
      <h1 className="text-xl font-bold" style={{ color: "var(--c-text)" }}>Buat password baru</h1>
      {loading ? (
        <Loader2 className="h-8 w-8 animate-spin text-primary" />
      ) : !user ? (
        <>
          <p className="text-sm text-center" style={{ color: "var(--c-text-muted)" }}>
            Link ini tidak valid atau sudah kedaluwarsa. Minta link baru dari halaman masuk.
          </p>
          <button onClick={() => navigate("/login", { replace: true })} className="text-sm font-semibold text-primary">
            Ke halaman masuk
          </button>
        </>
      ) : (
        <form onSubmit={handleSubmit} className="flex w-full flex-col gap-3">
          <input
            type="password"
            aria-label="Password baru"
            placeholder="Password baru (minimal 6 karakter)"
            autoComplete="new-password"
            minLength={6}
            required
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            className="w-full rounded-2xl px-4 py-3.5 text-base font-medium outline-none focus:ring-2 focus:ring-primary/30"
            style={{ background: "var(--c-surface-alt)", border: "1px solid var(--c-border-warm)", color: "var(--c-text)" }}
          />
          <button
            type="submit"
            disabled={isSaving}
            className="w-full flex items-center justify-center rounded-[40px] py-5 text-lg font-bold disabled:opacity-70"
            style={{ background: "linear-gradient(180deg, #7DF8AD 0%, #F9FFD2 100%)", border: "1px solid var(--c-surface)", boxShadow: "var(--s-complex)", color: "#1a1a1a" }}
          >
            {isSaving ? <Loader2 className="h-5 w-5 animate-spin" /> : "Simpan"}
          </button>
        </form>
      )}
    </div>
  );
};

export default ResetPasswordPage;
