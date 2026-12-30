import { useEffect, useState } from "react";
import { motion } from "framer-motion";
import { useNavigate } from "react-router-dom";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { Eye, EyeOff, Loader2 } from "lucide-react";
import { toast } from "sonner";
import { useAuth } from "@/contexts/AuthContext";
import { authErrorMessage, loginSchema, signupSchema, type LoginFormData, type SignupFormData } from "@/lib/auth-schemas";
import { syncWithCloud } from "@/lib/cloud-sync";
import { supabase } from "@/lib/supabase";

type Mode = "login" | "signup";

const LoginPage = () => {
  const navigate = useNavigate();
  const { user, signIn, signUp } = useAuth();
  const [mode, setMode] = useState<Mode>("login");
  const [showPassword, setShowPassword] = useState(false);
  const [showConfirm, setShowConfirm] = useState(false);
  const [isLoading, setIsLoading] = useState(false);

  const loginForm = useForm<LoginFormData>({
    resolver: zodResolver(loginSchema),
  });

  const signupForm = useForm<SignupFormData>({
    resolver: zodResolver(signupSchema),
  });

  // Runs after signing in here, and when arriving signed in from an email link.
  const userId = user?.id;
  useEffect(() => {
    if (!userId) return;
    setIsLoading(true);
    syncWithCloud(userId)
      .catch((err) => console.warn("[Kala Sync] failed, will retry:", err))
      .finally(() => {
        localStorage.setItem("kala_onboarded", "true");
        navigate("/today", { replace: true });
      });
  }, [userId, navigate]);

  const handleForgotPassword = async () => {
    const email = loginForm.getValues("email");
    if (!email) {
      toast.error("Masukkan email kamu terlebih dahulu");
      return;
    }
    const { error } = await supabase.auth.resetPasswordForEmail(email, {
      redirectTo: `${window.location.origin}/reset-password`,
    });
    if (error) toast.error(authErrorMessage(error, "Gagal mengirim email, coba lagi"));
    else toast.success("Kalau email ini terdaftar, link reset password sudah dikirim");
  };

  const handleGuest = () => {
    localStorage.setItem("kala_onboarded", "true");
    navigate("/today");
  };

  const handleLogin = async (data: LoginFormData) => {
    setIsLoading(true);
    try {
      await signIn(data.email, data.password);
    } catch (err) {
      toast.error(authErrorMessage(err, "Gagal masuk, coba lagi"));
      setIsLoading(false);
    }
  };

  const handleSignup = async (data: SignupFormData) => {
    setIsLoading(true);
    try {
      const needsConfirmation = await signUp(data.email, data.password, data.displayName);
      if (needsConfirmation) {
        toast.success("Cek email kamu untuk konfirmasi, lalu masuk");
        loginForm.setValue("email", data.email);
        setMode("login");
        setIsLoading(false);
      }
    } catch (err) {
      toast.error(authErrorMessage(err, "Gagal mendaftar, coba lagi"));
      setIsLoading(false);
    }
  };

  const inputClass = "w-full rounded-2xl border px-4 py-3.5 text-base font-medium outline-none transition-colors focus:ring-2 focus:ring-primary/30";
  const inputStyle = { background: "var(--c-surface-alt)", border: "1px solid var(--c-border-warm)", color: "var(--c-text)" };
  const errorClass = "text-xs mt-1 pl-1" ;

  return (
    <div className="flex min-h-screen flex-col items-center justify-between bg-background px-6 py-12 mx-auto max-w-md">
      <div className="flex flex-1 flex-col items-center justify-center w-full gap-8">
        {/* Logo */}
        <motion.div
          initial={{ scale: 0.8, opacity: 0 }}
          animate={{ scale: 1, opacity: 1 }}
          transition={{ duration: 0.5, ease: "easeOut" }}
          className="relative"
        >
          <div className="absolute inset-0 -m-6 rounded-full bg-accent opacity-50 blur-2xl animate-glow" />
          <div className="relative flex h-20 w-20 items-center justify-center rounded-full bg-card shadow-lg">
            <span className="text-4xl">🌙</span>
          </div>
        </motion.div>

        <motion.div
          initial={{ y: 16, opacity: 0 }}
          animate={{ y: 0, opacity: 1 }}
          transition={{ delay: 0.2, duration: 0.4 }}
          className="w-full"
        >
          {/* Tab Toggle */}
          <div className="flex rounded-2xl p-1 mb-6" style={{ background: "var(--c-surface-alt)", border: "1px solid var(--c-border-warm)" }}>
            {(["login", "signup"] as Mode[]).map((tab) => (
              <button
                key={tab}
                onClick={() => setMode(tab)}
                className="flex-1 py-2.5 rounded-xl text-sm font-semibold transition-all"
                style={{
                  background: mode === tab ? "var(--c-surface)" : "transparent",
                  color: mode === tab ? "var(--c-text)" : "var(--c-text-muted)",
                  boxShadow: mode === tab ? "var(--s-card-light)" : "none",
                }}
              >
                {tab === "login" ? "Masuk" : "Daftar"}
              </button>
            ))}
          </div>

          {/* Login Form */}
          {mode === "login" && (
            <motion.form
              key="login"
              initial={{ opacity: 0, x: -12 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ duration: 0.25 }}
              onSubmit={loginForm.handleSubmit(handleLogin)}
              className="flex flex-col gap-3"
            >
              <div>
                <input
                  {...loginForm.register("email")}
                  type="email"
                  placeholder="Email"
                  autoComplete="email"
                  className={inputClass}
                  style={inputStyle}
                />
                {loginForm.formState.errors.email && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{loginForm.formState.errors.email.message}</p>
                )}
              </div>
              <div>
                <div className="relative">
                  <input
                    {...loginForm.register("password")}
                    type={showPassword ? "text" : "password"}
                    placeholder="Password"
                    autoComplete="current-password"
                    className={inputClass}
                    style={{ ...inputStyle, paddingRight: "3rem" }}
                  />
                  <button type="button" onClick={() => setShowPassword((p) => !p)}
                    className="absolute right-3.5 top-1/2 -translate-y-1/2"
                    style={{ color: "var(--c-text-muted)" }}
                  >
                    {showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                </div>
                {loginForm.formState.errors.password && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{loginForm.formState.errors.password.message}</p>
                )}
              </div>
              <div className="text-right -mt-1">
                <button
                  type="button"
                  onClick={handleForgotPassword}
                  className="text-xs font-medium"
                  style={{ color: "var(--c-text-muted)" }}
                >
                  Lupa password?
                </button>
              </div>
              <button
                type="submit"
                disabled={isLoading}
                className="w-full flex items-center justify-center gap-2 rounded-[40px] py-5 text-lg font-bold mt-2 disabled:opacity-70"
                style={{
                  background: "linear-gradient(180deg, #7DF8AD 0%, #F9FFD2 100%)",
                  border: "1px solid var(--c-surface)",
                  boxShadow: "var(--s-complex)",
                  color: "#1a1a1a",
                }}
              >
                {isLoading ? <Loader2 className="h-5 w-5 animate-spin" /> : "Masuk"}
              </button>
            </motion.form>
          )}

          {/* Signup Form */}
          {mode === "signup" && (
            <motion.form
              key="signup"
              initial={{ opacity: 0, x: 12 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ duration: 0.25 }}
              onSubmit={signupForm.handleSubmit(handleSignup)}
              className="flex flex-col gap-3"
            >
              <div>
                <input
                  {...signupForm.register("displayName")}
                  type="text"
                  placeholder="Nama (opsional)"
                  autoComplete="name"
                  className={inputClass}
                  style={inputStyle}
                />
                {signupForm.formState.errors.displayName && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{signupForm.formState.errors.displayName.message}</p>
                )}
              </div>
              <div>
                <input
                  {...signupForm.register("email")}
                  type="email"
                  placeholder="Email"
                  autoComplete="email"
                  className={inputClass}
                  style={inputStyle}
                />
                {signupForm.formState.errors.email && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{signupForm.formState.errors.email.message}</p>
                )}
              </div>
              <div>
                <div className="relative">
                  <input
                    {...signupForm.register("password")}
                    type={showPassword ? "text" : "password"}
                    placeholder="Password"
                    autoComplete="new-password"
                    className={inputClass}
                    style={{ ...inputStyle, paddingRight: "3rem" }}
                  />
                  <button type="button" onClick={() => setShowPassword((p) => !p)}
                    className="absolute right-3.5 top-1/2 -translate-y-1/2"
                    style={{ color: "var(--c-text-muted)" }}
                  >
                    {showPassword ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                </div>
                {signupForm.formState.errors.password && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{signupForm.formState.errors.password.message}</p>
                )}
              </div>
              <div>
                <div className="relative">
                  <input
                    {...signupForm.register("confirmPassword")}
                    type={showConfirm ? "text" : "password"}
                    placeholder="Konfirmasi Password"
                    autoComplete="new-password"
                    className={inputClass}
                    style={{ ...inputStyle, paddingRight: "3rem" }}
                  />
                  <button type="button" onClick={() => setShowConfirm((p) => !p)}
                    className="absolute right-3.5 top-1/2 -translate-y-1/2"
                    style={{ color: "var(--c-text-muted)" }}
                  >
                    {showConfirm ? <EyeOff className="h-4 w-4" /> : <Eye className="h-4 w-4" />}
                  </button>
                </div>
                {signupForm.formState.errors.confirmPassword && (
                  <p className={errorClass} style={{ color: "#ef4444" }}>{signupForm.formState.errors.confirmPassword.message}</p>
                )}
              </div>
              <button
                type="submit"
                disabled={isLoading}
                className="w-full flex items-center justify-center gap-2 rounded-[40px] py-5 text-lg font-bold mt-2 disabled:opacity-70"
                style={{
                  background: "linear-gradient(180deg, #7DF8AD 0%, #F9FFD2 100%)",
                  border: "1px solid var(--c-surface)",
                  boxShadow: "var(--s-complex)",
                  color: "#1a1a1a",
                }}
              >
                {isLoading ? <Loader2 className="h-5 w-5 animate-spin" /> : "Daftar"}
              </button>
            </motion.form>
          )}
        </motion.div>
      </div>

      {/* Guest option */}
      <motion.button
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        transition={{ delay: 0.5 }}
        onClick={handleGuest}
        className="text-sm font-medium py-3 px-6"
        style={{ color: "var(--c-text-muted)" }}
      >
        Lanjut tanpa akun
      </motion.button>
    </div>
  );
};

export default LoginPage;
