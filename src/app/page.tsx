import { redirect } from "next/navigation";
import { Wallpaper } from "@/components/glass/wallpaper";
import { Landing } from "@/components/landing/landing";
import { siteOnly } from "@/lib/light-mode";
import { getUser } from "@/lib/session";

export default async function HomePage() {
  const site = siteOnly();
  if (!site && await getUser()) redirect("/dashboard");
  return (
    <>
      <Wallpaper plain />
      <Landing signIn={!site} />
    </>
  );
}
