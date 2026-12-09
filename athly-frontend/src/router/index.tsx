/* eslint-disable react-refresh/only-export-components */
import { useEffect } from "react";
import { createBrowserRouter, Navigate } from "react-router-dom";
import { MainLayout } from "@/layouts/MainLayout";
import { AuthLayout } from "@/layouts/AuthLayout";
import { useAuthStore } from "@/store/authStore";
import { CompanyPage } from "@/pages/CompanyPage";
import { PrivacyPage } from "@/pages/PrivacyPage";
import { SupportPage } from "@/pages/SupportPage";
import { TermsPage } from "@/pages/TermsPage";
import { REGISTRATION_ENABLED } from "@/config/features";

// Pages - lazy loaded for better performance
import { LoginPage } from "@/pages/LoginPage";
import { RegisterPage } from "@/pages/RegisterPage";
import { DashboardPage } from "@/pages/DashboardPage";
import { PlanPage } from "@/pages/PlanPage";
import { WorkoutPage } from "@/pages/WorkoutPage";
import { FeedbackPage } from "@/pages/FeedbackPage";
import { HistoryPage } from "@/pages/HistoryPage";
import { ProfilePage } from "@/pages/ProfilePage";
import { SettingsPage } from "@/pages/SettingsPage";
import { TrainingPlanCalendarPage } from "@/pages/TrainingPlanCalendarPage";
import { DesignSystemPage } from "@/pages/DesignSystemPage";
import { AssessmentPage } from "@/pages/AssessmentPage";

function ProtectedRoute({ children }: { children: React.ReactNode }) {
  const isAuthenticated = useAuthStore((s) => s.isAuthenticated);
  const user = useAuthStore((s) => s.user);
  if (!isAuthenticated) return <Navigate to="/login" replace />;
  if (user && !user.assessmentCompleted) return <Navigate to="/assessment" replace />;
  return <>{children}</>;
}

function AssessmentGuard({ children }: { children: React.ReactNode }) {
  const isAuthenticated = useAuthStore((s) => s.isAuthenticated);
  const user = useAuthStore((s) => s.user);
  if (!isAuthenticated) return <Navigate to="/login" replace />;
  if (user && user.assessmentCompleted) return <Navigate to="/app/dashboard" replace />;
  return <>{children}</>;
}

// The home page (/) is the static Astro landing in /landing, not part of this app.
// Unknown paths leave the app with a full page load so they land on it.
function GoToLanding() {
  useEffect(() => {
    window.location.replace("/");
  }, []);
  return null;
}

export const router = createBrowserRouter([
  // Only reached when this app is served at / (the Vite dev server).
  { path: "/", element: <Navigate to="/login" replace /> },
  {
    path: "/company",
    element: <CompanyPage />,
  },
  {
    path: "/privacy",
    element: <PrivacyPage />,
  },
  {
    path: "/terms",
    element: <TermsPage />,
  },
  {
    path: "/support",
    element: <SupportPage />,
  },
  {
    path: "/login",
    element: (
      <AuthLayout>
        <LoginPage />
      </AuthLayout>
    ),
  },
  ...(REGISTRATION_ENABLED
    ? [
        {
          path: "/register",
          element: (
            <AuthLayout>
              <RegisterPage />
            </AuthLayout>
          ),
        },
      ]
    : []),
  {
    path: "/assessment",
    element: (
      <AssessmentGuard>
        <AuthLayout>
          <AssessmentPage />
        </AuthLayout>
      </AssessmentGuard>
    ),
  },
  {
    path: "/app",
    element: (
      <ProtectedRoute>
        <MainLayout />
      </ProtectedRoute>
    ),
    children: [
      { index: true, element: <Navigate to="/app/dashboard" replace /> },
      { path: "dashboard", element: <DashboardPage /> },
      { path: "plan", element: <PlanPage /> },
      { path: "training-plan", element: <TrainingPlanCalendarPage /> },
      { path: "workout/:id", element: <WorkoutPage /> },
      { path: "feedback/:id", element: <FeedbackPage /> },
      { path: "history", element: <HistoryPage /> },
      { path: "profile", element: <ProfilePage /> },
      { path: "settings", element: <SettingsPage /> },
    ],
  },
  { path: "design-system", element: <DesignSystemPage /> },
  { path: "*", element: <GoToLanding /> },
]);
