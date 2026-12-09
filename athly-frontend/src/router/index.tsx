/* eslint-disable react-refresh/only-export-components */
import { useEffect } from "react";
import { createBrowserRouter } from "react-router-dom";
import { CompanyPage } from "@/pages/CompanyPage";
import { PrivacyPage } from "@/pages/PrivacyPage";
import { SupportPage } from "@/pages/SupportPage";
import { TermsPage } from "@/pages/TermsPage";

// This app only serves the public company and legal pages. The home page (/)
// is the static Astro landing in /landing; any other path leaves the app with
// a full page load so it ends up there.
function GoToLanding() {
  useEffect(() => {
    window.location.replace("/");
  }, []);
  return null;
}

export const router = createBrowserRouter([
  { path: "/company", element: <CompanyPage /> },
  { path: "/privacy", element: <PrivacyPage /> },
  { path: "/terms", element: <TermsPage /> },
  { path: "/support", element: <SupportPage /> },
  // In production / is never served by this app; on the Vite dev server,
  // send it to a page that exists instead of reloading in a loop.
  {
    path: "/",
    element: <CompanyPage />,
  },
  { path: "*", element: <GoToLanding /> },
]);
