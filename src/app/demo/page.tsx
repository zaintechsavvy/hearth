import type { Metadata } from "next";
import Link from "next/link";
import { DemoLook } from "@/components/demo/demo-look";
import { DemoPill } from "@/components/demo/demo-pill";
import { DashboardView } from "@/components/dashboard/dashboard-view";
import { DemoHomeProvider } from "@/components/dashboard/home-source";
import { Logo } from "@/components/brand/logo";
import { Wallpaper } from "@/components/glass/wallpaper";
import styles from "./demo.module.css";

export const metadata: Metadata = { title: "Demo home", description: "Try Hearth on a simulated home, right in your browser. No account needed." };

/** The real dashboard on a simulated home held in the browser, open to anyone. */
export default function DemoPage() {
  return (
    <>
      <DemoLook />
      <Wallpaper preset="lake" />
      <DemoHomeProvider>
        <header className={styles.header}>
          <Link href="/" className={styles.brand} aria-label="Hearth"><Logo /></Link>
          <DemoPill />
        </header>
        <main className={styles.page}><DashboardView userName="" /></main>
      </DemoHomeProvider>
    </>
  );
}
