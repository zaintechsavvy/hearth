"use client";

import { useState } from "react";
import type { Device } from "@/lib/devices/types";

/**
 * Why the last command to a device failed, shown only while the device is as it was when the command was sent. Any
 * report that it changed since, such as coming back or being switched from its own remote, clears it, so a tile never
 * keeps saying a device is not responding once it is.
 */
export function useDeviceError(device: Device) {
  const [failure, setFailure] = useState<{ message: string; state: string } | null>(null);
  const state = JSON.stringify(device);
  const error = failure?.state === state ? failure.message : null;
  /** Sends through `send`, noting a failure against the device as it is now. */
  const attempt = <T,>(send: () => Promise<T>) => {
    setFailure(null);
    return send().catch((cause: unknown) => {
      setFailure({ message: cause instanceof Error ? cause.message : "The device did not respond.", state });
      return undefined;
    });
  };
  return { error, attempt };
}
