"use client";

import { BellRing, Cctv, Copy, Cpu, House, Library, Plus, Radio, Sparkles } from "lucide-react";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { Badge } from "@/components/arc/badge/badge";
import { Button } from "@/components/arc/button/button";
import { ConfirmMorph } from "@/components/arc/confirm-morph/confirm-morph";
import { EmptyState } from "@/components/arc/empty-state/empty-state";
import { useHome } from "@/components/dashboard/use-home";
import { Glass } from "@/components/glass/glass";
import { removeIntegration } from "@/lib/actions";
import { isSupervisorConnection } from "@/lib/integrations/supervisor";
import { INTEGRATION_LABELS, type IntegrationKind } from "@/lib/integrations/types";
import { AddIntegrationDialog } from "./add-integration-dialog";
import { PairMatterDialog } from "./pair-matter-dialog";
import styles from "./connections.module.css";
import { SettingsSection } from "./settings-section";

export interface IntegrationSummary {
  id: string;
  name: string;
  kind: IntegrationKind;
  address: string | null;
  locked?: boolean;
}

const ICONS: Record<IntegrationKind, typeof House> = { "home-assistant": House, matter: Radio, frigate: Cctv, demo: Sparkles, jellyfin: Library };

/** Where Home Assistant sends state changes, and the bearer token that names this home. */
export interface StateWebhook {
  url: string;
  token: string;
}

export function IntegrationsSection({ integrations, webhook }: { integrations: IntegrationSummary[]; webhook: StateWebhook | null }) {
  const router = useRouter();
  const { home, refresh } = useHome();
  const [adding, setAdding] = useState(false);
  const [pairing, setPairing] = useState<IntegrationSummary | null>(null);
  const [removing, setRemoving] = useState<string | null>(null);
  const [copied, setCopied] = useState<"url" | "token" | "blocked" | null>(null);

  const copy = async (what: "url" | "token", text: string) => {
    try {
      await navigator.clipboard.writeText(text);
      setCopied(what);
    } catch {
      setCopied("blocked");
    }
  };

  const changed = () => {
    router.refresh();
    refresh();
  };

  return (
    <SettingsSection id="connections" title="Connections" description={<>Where Hearth finds your devices and music.</>} action={<Button variant="secondary" onClick={() => setAdding(true)}><Plus size={16} strokeWidth={1.75} aria-hidden="true" /> Add</Button>}>

      <Glass shape="panel" className={styles.group}>
        {integrations.length === 0 ? (
          <EmptyState
            className={styles.empty}
            icon={<Cpu size={24} strokeWidth={1.75} />}
            title="Nothing connected yet"
            description="Add Home Assistant or a Matter server, or try the demo home to look around."
          />
        ) : integrations.map(integration => {
          const Icon = ICONS[integration.kind];
          const status = home?.integrations.find(item => item.id === integration.id);
          return (
            <div key={integration.id} className={styles.row}>
              <Icon className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
              <div className={styles.rowText}>
                <span className={styles.rowTitle}>{integration.name}</span>
                <span className={styles.rowMeta}>{removing === integration.id && integration.kind === "home-assistant" ? "Its tiles are kept and come back if you connect this Home Assistant again." : integration.locked ? "Sign in again: add it once more with the same address, and its tiles stay" : integration.address ?? (integration.kind === "demo" ? "Simulated devices" : isSupervisorConnection(integration.id) ? "Hearth runs inside it" : INTEGRATION_LABELS[integration.kind])}</span>
                {status && Object.keys(status.unsupported).length > 0 && (
                  <span className={styles.rowNote} title="Hearth can see these but cannot show them yet">
                    Not shown yet: {Object.entries(status.unsupported).sort((a, b) => b[1] - a[1]).map(([type, count]) => `${type.replaceAll("_", " ")} ${count}`).join(" · ")}
                  </span>
                )}
              </div>
              <div className={styles.rowActions}>
                {status && (
                  <Badge tone={status.ok ? "success" : "danger"} size="sm" title={status.error ?? undefined}>
                    {!status.ok ? "Not responding" : integration.kind === "jellyfin" ? "Music library" : `${status.deviceCount} ${status.deviceCount === 1 ? "device" : "devices"}`}
                  </Badge>
                )}
                {integration.kind === "matter" && <Button variant="ghost" size="sm" onClick={() => setPairing(integration)}>Pair device</Button>}
                <ConfirmMorph label="Remove" prompt={`Remove ${integration.name}?`} confirmLabel="Remove" pendingLabel="Removing" doneLabel="Removed" onStateChange={state => setRemoving(state === "idle" ? null : integration.id)} onConfirm={async () => {
                  const result = await removeIntegration(integration.id);
                  if (!result.ok) throw new Error(result.error);
                  changed();
                }} />
              </div>
            </div>
          );
        })}
      </Glass>

      {webhook && (
        <Glass shape="panel" className={styles.group}>
          <div className={styles.row}>
            <BellRing className={styles.rowIcon} size={20} strokeWidth={1.75} aria-hidden="true" />
            <div className={styles.rowText}>
              <span className={styles.rowTitle}>Instant updates</span>
              <span className={styles.rowMeta}>Home Assistant tells Hearth when a door, lock, or sensor changes, so alerts and Live Activities reach the iPhone app while it is closed. Paste the address and token into the automation in docs/push.md.</span>
              {copied === "blocked" && <span className={styles.rowNote}>Copying was blocked here. Try again from another browser.</span>}
            </div>
            <div className={styles.rowActions}>
              <Button variant="ghost" size="sm" onClick={() => copy("url", webhook.url)}><Copy size={16} strokeWidth={1.75} aria-hidden="true" /> {copied === "url" ? "Copied" : "Address"}</Button>
              <Button variant="secondary" size="sm" onClick={() => copy("token", webhook.token)}><Copy size={16} strokeWidth={1.75} aria-hidden="true" /> {copied === "token" ? "Copied" : "Token"}</Button>
            </div>
          </div>
        </Glass>
      )}

      <AddIntegrationDialog open={adding} onOpenChange={setAdding} onAdded={() => { refresh(); router.push("/"); }} />
      <PairMatterDialog integration={pairing} onOpenChange={open => !open && setPairing(null)} onPaired={changed} />
    </SettingsSection>
  );
}
