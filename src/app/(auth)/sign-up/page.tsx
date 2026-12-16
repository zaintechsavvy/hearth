import type { Metadata } from "next";
import { signUpOpen } from "@/lib/invites";
import { safeNext } from "@/lib/safe-next";
import { SignUpForm } from "@/components/auth/sign-up-form";

export const metadata: Metadata = { title: "Create account" };

const JOIN = /^\/join\/([\w-]{1,64})$/;

export default async function SignUpPage({ searchParams }: PageProps<"/sign-up">) {
  const { next, invite } = await searchParams;
  const back = safeNext(next);
  const code = typeof invite === "string" && invite ? invite : back?.match(JOIN)?.[1] ?? null;
  const closed = process.env.DISABLE_SIGNUP === "true" || (!code && !(await signUpOpen()));
  return <SignUpForm next={code && back?.match(JOIN) ? null : back} invite={code} closed={closed} />;
}
