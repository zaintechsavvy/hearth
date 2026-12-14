import type { Metadata, Viewport } from "next";
import type { CSSProperties } from "react";
import { Geist, Inter, Source_Serif_4 } from "next/font/google";
import localFont from "next/font/local";
import Script from "next/script";
import { ServiceWorker } from "@/components/shell/service-worker";
import { BUILT_IN_PHOTOS, THEME_BOOTSTRAP } from "@/lib/theme";
import "./globals.css";

const geist = Geist({ variable: "--font-geist", subsets: ["latin"] });
const inter = Inter({ variable: "--font-inter", subsets: ["latin"] });
const serif = Source_Serif_4({ variable: "--font-serif", subsets: ["latin"], weight: ["400", "500"], style: ["normal", "italic"] });
/** Noto Serif Medium, Latin only, for the "Hearth" wordmark and nothing else. */
const brand = localFont({ src: "./fonts/NotoSerif-Medium-Latin.woff2", variable: "--font-brand", weight: "500", display: "swap" });

const SITE = process.env.BETTER_AUTH_URL ?? (process.env.VERCEL_PROJECT_PRODUCTION_URL ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}` : "http://localhost:3000");
const DESCRIPTION = "A calm dashboard for your home: lights, locks, climate, and cameras from Home Assistant and Matter, on any screen, with a native iPhone and iPad app.";

export const metadata: Metadata = {
  metadataBase: new URL(SITE),
  title: { default: "Hearth", template: "%s · Hearth" },
  description: DESCRIPTION,
  openGraph: { type: "website", siteName: "Hearth", title: "Hearth", description: DESCRIPTION },
  twitter: { card: "summary_large_image", title: "Hearth", description: DESCRIPTION },
  icons: { icon: "/icon.svg", apple: "/icons/icon-180.png" },
  appleWebApp: { capable: true, title: "Hearth", statusBarStyle: "black-translucent" },
};

export const viewport: Viewport = {
  viewportFit: "cover",
  colorScheme: "only light",
  themeColor: [
    { media: "(prefers-color-scheme: light)", color: "#ffffff" },
    { media: "(prefers-color-scheme: dark)", color: "#1b1b1b" },
  ],
};

/** The default backdrop in full, so the server's markup already paints it before the bootstrap script runs. */
const LAKE_STYLE = { "--photo": `url(${BUILT_IN_PHOTOS.lake.src})`, "--photo-blur": `${BUILT_IN_PHOTOS.lake.blur}px` } as CSSProperties;

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" data-theme="light" data-accent="neutral" data-wallpaper="lake" data-photo="" data-backdrop="dark" style={LAKE_STYLE} className={`${geist.variable} ${inter.variable} ${serif.variable} ${brand.variable}`} suppressHydrationWarning>
      <body>
        <Script id="theme-bootstrap" strategy="beforeInteractive">{THEME_BOOTSTRAP}</Script>
        {children}
        <ServiceWorker />
      </body>
    </html>
  );
}
