import { Toaster } from "@/components/ui/toaster";
import { Toaster as Sonner } from "@/components/ui/sonner";
import { TooltipProvider } from "@/components/ui/tooltip";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { BrowserRouter, Routes, Route, Navigate } from "react-router-dom";
import { Fragment, useEffect, useState } from "react";
import { AuthProvider, useAuth } from "./contexts/AuthContext";
import { isSyncDue, setSyncUser, syncWithCloud, SYNCED_EVENT } from "./lib/cloud-sync";
import Welcome from "./pages/Welcome";
import LoginPage from "./pages/LoginPage";
import ResetPasswordPage from "./pages/ResetPasswordPage";
import Today from "./pages/Today";
import Tracker from "./pages/Tracker";
import Puasa from "./pages/Puasa";
import Quran from "./pages/Quran";
import DoaHarian from "./pages/DoaHarian";
import Qibla from "./pages/Qibla";
import Tools from "./pages/Tools";
import ZakatCalculator from "./pages/ZakatCalculator";
import HijriCalendar from "./pages/HijriCalendar";
import RamadanInfo from "./pages/RamadanInfo";
import SettingsPage from "./pages/SettingsPage";
import Progress from "./pages/Progress";
import Install from "./pages/Install";
import BottomNav from "./components/BottomNav";
import NotFound from "./pages/NotFound";

const queryClient = new QueryClient();

// Keeps this device and the cloud in step: on open, on return to the app, and when back online.
const SyncManager = () => {
  const { user } = useAuth();
  const userId = user?.id;

  useEffect(() => {
    setSyncUser(userId ?? null);
    if (!userId) return;
    const syncIfDue = () => {
      if (document.visibilityState !== "visible" || !navigator.onLine || !isSyncDue(userId)) return;
      syncWithCloud(userId).catch((err) => console.warn("[Kala Sync] failed, will retry:", err));
    };
    syncIfDue();
    document.addEventListener("visibilitychange", syncIfDue);
    window.addEventListener("online", syncIfDue);
    return () => {
      document.removeEventListener("visibilitychange", syncIfDue);
      window.removeEventListener("online", syncIfDue);
    };
  }, [userId]);

  return null;
};

// Apply saved theme on app load (without useTheme hook, just read localStorage)
const initTheme = () => {
  const saved = localStorage.getItem("kala-theme");
  if (saved === "dark") {
    document.documentElement.classList.add("dark");
  } else {
    document.documentElement.classList.remove("dark");
  }
};
initTheme();

const AppLayout = ({ children }: { children: React.ReactNode }) => (
  <div className="mx-auto max-w-md min-h-screen relative">
    {children}
    <BottomNav />
  </div>
);

// Shows local data at once and re-mounts the page when a sync brings in changes.
const ProtectedRoute = ({ children }: { children: React.ReactNode }) => {
  const [version, setVersion] = useState(0);

  useEffect(() => {
    const refresh = () => setVersion((v) => v + 1);
    window.addEventListener(SYNCED_EVENT, refresh);
    return () => window.removeEventListener(SYNCED_EVENT, refresh);
  }, []);

  if (localStorage.getItem("kala_onboarded") !== "true") return <Navigate to="/welcome" replace />;
  return <Fragment key={version}>{children}</Fragment>;
};

const App = () => {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <SyncManager />
        <TooltipProvider>
          <Toaster />
          <Sonner />
          <BrowserRouter>
            <Routes>
              <Route path="/" element={
                <ProtectedRoute>
                  <Navigate to="/today" replace />
                </ProtectedRoute>
              } />
              <Route path="/welcome" element={<div className="mx-auto max-w-md"><Welcome /></div>} />
              <Route path="/login" element={<LoginPage />} />
              <Route path="/reset-password" element={<ResetPasswordPage />} />
              <Route path="/today" element={<ProtectedRoute><AppLayout><Today /></AppLayout></ProtectedRoute>} />
              <Route path="/tracker" element={<ProtectedRoute><AppLayout><Tracker /></AppLayout></ProtectedRoute>} />
              <Route path="/progress" element={<ProtectedRoute><AppLayout><Progress /></AppLayout></ProtectedRoute>} />
              <Route path="/puasa" element={<ProtectedRoute><AppLayout><Puasa /></AppLayout></ProtectedRoute>} />
              <Route path="/quran" element={<ProtectedRoute><AppLayout><Quran /></AppLayout></ProtectedRoute>} />
              <Route path="/doa" element={<ProtectedRoute><AppLayout><DoaHarian /></AppLayout></ProtectedRoute>} />
              <Route path="/qibla" element={<ProtectedRoute><AppLayout><Qibla /></AppLayout></ProtectedRoute>} />
              <Route path="/tools" element={<ProtectedRoute><AppLayout><ZakatCalculator /></AppLayout></ProtectedRoute>} />
              <Route path="/tools/zakat" element={<ProtectedRoute><AppLayout><ZakatCalculator /></AppLayout></ProtectedRoute>} />
              <Route path="/tools/ramadan" element={<ProtectedRoute><AppLayout><RamadanInfo /></AppLayout></ProtectedRoute>} />
              <Route path="/settings" element={<ProtectedRoute><AppLayout><SettingsPage /></AppLayout></ProtectedRoute>} />
              <Route path="/install" element={<div className="mx-auto max-w-md"><Install /></div>} />
              <Route path="*" element={<NotFound />} />
            </Routes>
          </BrowserRouter>
        </TooltipProvider>
      </AuthProvider>
    </QueryClientProvider>
  );
};

export default App;
