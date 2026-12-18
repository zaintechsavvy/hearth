import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { Logo } from "@/components/brand/logo";
import { Wallpaper } from "@/components/glass/wallpaper";
import { WelcomeFlow } from "@/components/welcome/welcome-flow";
import { connectSupervisor } from "@/lib/integrations/supervisor-connection";
import { requireHome } from "@/lib/session";
import { welcomeState } from "@/lib/welcome-state";
import styles from "./welcome.module.css";

export const metadata: Metadata = { title: "Welcome" };

export default async function WelcomePage({ searchParams }: PageProps<"/welcome">) {
  const home = await requireHome();
  if (home.role === "owner") await connectSupervisor(home.homeId);
  const state = await welcomeState(home);
  if (state.onboardedAt) redirect("/dashboard");
  const { step } = await searchParams;
  return (
    <div className={styles.page}>
      <Wallpaper plain />
      <header className={styles.header}><Logo /></header>
      <main className={styles.main}>
        <WelcomeFlow name={home.user.name} owner={home.role === "owner"} requested={typeof step === "string" ? step : null} location={state.location} connections={state.connections} />
      </main>
    </div>
  );
}
