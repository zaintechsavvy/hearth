// Creates the first account on a fresh Hearth and walks to the dashboard and settings, failing on any console error
// or error screen. Usage: node scripts/smoke.mjs http://<address>:3000 (needs `playwright` and its Chromium).
import { chromium } from "playwright";

const base = process.argv[2] ?? "http://127.0.0.1:3000";
const PROBLEM = "This screen hit a problem";
const problems = [];

const browser = await chromium.launch();
const page = await browser.newPage();
page.setDefaultTimeout(20_000);
page.on("console", message => message.type() === "error" && problems.push(`${page.url()}: ${message.text()}`));
page.on("pageerror", error => problems.push(`${page.url()}: ${error.message}`));

async function visible(path) {
  await page.waitForLoadState("networkidle");
  if (await page.getByText(PROBLEM).count()) problems.push(`${path} showed "${PROBLEM}"`);
  console.log(`ok ${path}`);
}

try {
  await page.goto(`${base}/sign-up`);
  await visible("/sign-up");
  await page.getByLabel("Email").fill(`smoke-${Date.now()}@example.com`);
  await page.getByLabel("Password", { exact: true }).fill("Calm wall tablet 2026!");
  await page.getByRole("button", { name: "Create account" }).click();
  await page.waitForURL(/\/welcome/);
  await visible("/welcome");
  const skip = page.getByRole("button", { name: "Skip", exact: true });
  while (!new URL(page.url()).pathname.startsWith("/dashboard") && await skip.isVisible({ timeout: 5000 }).catch(() => false)) {
    await skip.click();
    await page.waitForTimeout(800);
  }
  await page.waitForURL(/\/dashboard/);
  await visible("/dashboard");
  await page.goto(`${base}/settings`);
  await visible("/settings");
} catch (error) {
  problems.push(error instanceof Error ? error.message : String(error));
} finally {
  await browser.close();
}

if (problems.length) {
  console.error(problems.join("\n"));
  process.exit(1);
}
