"use client";

import { LocateFixed, MapPin } from "lucide-react";
import { useState } from "react";
import { Alert } from "@/components/arc/alert/alert";
import { Button } from "@/components/arc/button/button";
import { PlaceSearch } from "@/components/dashboard/place-search";
import { saveHomeLocation } from "@/lib/actions";
import type { HomeLocation } from "@/lib/automations/types";
import { cityOfTimeZone } from "@/lib/welcome";
import { StepActions, StepHeading, type StepNav } from "./step-actions";
import styles from "./welcome.module.css";

const round = (value: number) => Math.round(value * 1e4) / 1e4;

/** Where the home is, for the weather and sunrise: found by the browser, or a city searched for. */
export function HomeStep({ initial, onBack, onSkip, onNext }: StepNav & { initial: HomeLocation | null }) {
  const [place, setPlace] = useState(initial);
  const [locating, setLocating] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const save = async (next: HomeLocation) => {
    setError(null);
    const result = await saveHomeLocation(next);
    if (!result.ok) return setError(result.error);
    setPlace(next);
  };
  const locate = () => {
    setLocating(true);
    setError(null);
    navigator.geolocation.getCurrentPosition(async ({ coords }) => {
      const name = cityOfTimeZone(Intl.DateTimeFormat().resolvedOptions().timeZone) ?? "Home";
      await save({ name, latitude: round(coords.latitude), longitude: round(coords.longitude) });
      setLocating(false);
    }, failure => {
      setLocating(false);
      setError(failure.code === failure.PERMISSION_DENIED ? "Location is off for this site. Search for your city instead." : "Hearth could not find where you are. Search for your city instead.");
    }, { timeout: 10_000, maximumAge: 600_000 });
  };

  return (
    <div className={styles.step}>
      <StepHeading title="Where's home?" description="For the weather, and for sunrise and sunset." />
      {place ? (
        <div className={styles.chosen}>
          <MapPin size={18} strokeWidth={1.75} aria-hidden="true" />
          <span className={styles.chosenName}>{place.name}</span>
          <Button variant="ghost" size="sm" onClick={() => setPlace(null)}>Change</Button>
        </div>
      ) : (
        <>
          <Button variant="secondary" onClick={locate} loading={locating}><LocateFixed size={16} strokeWidth={1.75} aria-hidden="true" />Use my location</Button>
          <p className={styles.or}>or search</p>
          <PlaceSearch onChoose={save} />
        </>
      )}
      <Alert tone="warning" title="Location not found" open={Boolean(error)}>{error ?? ""}</Alert>
      <StepActions onBack={onBack} onSkip={onSkip} onContinue={onNext} disabled={!place} />
    </div>
  );
}
