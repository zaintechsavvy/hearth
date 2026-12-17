import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { DashboardView } from "@/components/dashboard/dashboard-view";
import { dismissedTiles } from "@/lib/dismissed-tiles";
import { requireHome } from "@/lib/session";
import { welcomeState } from "@/lib/welcome-state";

export const metadata: Metadata = { title: "Home" };

export default async function DashboardPage() {
  const home = await requireHome();
  if (home.role === "owner" && (await welcomeState(home)).needed) redirect("/welcome");
  return <DashboardView userName={home.user.name} canEdit={home.role !== "guest"} dismissed={await dismissedTiles(home)} />;
}
