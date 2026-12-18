import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { DashboardView } from "@/components/dashboard/dashboard-view";
import { dismissedTiles } from "@/lib/dismissed-tiles";
import { connectSupervisor } from "@/lib/integrations/supervisor-connection";
import { requireHome } from "@/lib/session";
import { welcomeState } from "@/lib/welcome-state";

export const metadata: Metadata = { title: "Home" };

export default async function DashboardPage() {
  const home = await requireHome();
  if (home.role === "owner" && (await welcomeState(home)).needed) redirect("/welcome");
  if (home.role === "owner") await connectSupervisor(home.homeId);
  return <DashboardView userName={home.user.name} canEdit={home.role !== "guest"} dismissed={await dismissedTiles(home)} />;
}
