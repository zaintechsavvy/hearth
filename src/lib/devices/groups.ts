import { clamp, type Device, type MediaPlayerDevice } from "./types";

/** The players in `device`'s group that the home lists, leader first; `device` alone when it plays by itself. */
export function groupMembers(device: MediaPlayerDevice, devices: Device[]): MediaPlayerDevice[] {
  if (device.group.length < 2) return [device];
  const members = device.group.flatMap(id => {
    const member = id === device.id ? device : devices.find(item => item.id === id);
    return member?.kind === "media_player" ? [member] : [];
  });
  return members.length ? members : [device];
}

/** The group's volume: the average of its members that have one, or null when none does. */
export function groupVolume(members: MediaPlayerDevice[]) {
  const levels = members.map(member => member.volume).filter((level): level is number => level !== null);
  return levels.length ? Math.round(levels.reduce((sum, level) => sum + level, 0) / levels.length) : null;
}

/**
 * Each member's volume for the group to sit at `target`, keeping how loud they are against each other as a Sonos
 * group does. A silent group moves together. Members already there are left out.
 */
export function groupVolumes(members: MediaPlayerDevice[], target: number) {
  const level = clamp(Math.round(target), 0, 100);
  const now = groupVolume(members);
  return members.flatMap(member => {
    const current = member.volume;
    if (current === null || !member.can.volume) return [];
    const value = now ? clamp(Math.round(current * level / now), 0, 100) : level;
    return value === current ? [] : [{ id: member.id, value }];
  });
}
