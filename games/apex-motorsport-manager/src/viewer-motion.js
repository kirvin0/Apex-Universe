const modulo = (distance, length) => ((distance % length) + length) % length;

/** Interpolate unwrapped simulation distance, then project onto the closed presentation path. */
export function interpolatedDistance(current, previous, alpha = 1, length) {
  if (!Number.isFinite(length) || length <= 0 || !Number.isFinite(current)) return 0;
  if (!Number.isFinite(previous)) return modulo(current, length);
  const blend = Number.isFinite(alpha) ? Math.min(1, Math.max(0, alpha)) : 1;
  let delta = current - previous;
  // Normalized snapshots from older callers can still cross the start line forwards.
  if (previous >= 0 && previous < length && current >= 0 && current < length && delta < -length / 2) delta += length;
  return modulo(previous + delta * blend, length);
}

export function trackPose(track, distance, lane = 0) {
  const d = modulo(distance, track.length);
  const section = Math.max(0, track.segments.findLastIndex(segment => segment.start <= d));
  const segment = track.segments[section], a = track.coords[section], b = track.coords[(section + 1) % track.coords.length];
  const dx = b[0] - a[0], dz = b[1] - a[1], progress = (d - segment.start) / segment.length;
  return {x: a[0] + dx * progress - dz * lane / segment.length, y: .02, z: a[1] + dz * progress + dx * lane / segment.length, heading: Math.atan2(dx, dz)};
}

export function presentedRacePoses(race, {alpha = 1, previous} = {}) {
  return race.participants.map(participant => {
    const distance = interpolatedDistance(participant.distance, previous?.get(participant.id), alpha, race.track.length);
    const lane = participant.pit ? 9 : participant.passingUntil > race.clock ? -2 : 1;
    return {id: participant.id, ...trackPose(race.track, distance, lane)};
  });
}

export function selectFocusIndex(race, angle = 'follow') {
  const wanted = angle === 'leader' ? race.participants.findIndex(participant => participant.position === 1) : -1;
  return wanted >= 0 ? wanted : Math.max(0, race.participants.findIndex(participant => participant.player));
}

export function participantColour(race, participant) {
  return (participant.player ? race.teamColor ?? participant.color : participant.color) ?? participant.spec.color;
}

/** Field identity, body finish and path changes all own a fresh scene and a complete disposal. */
export function raceSceneKey(race) {
  return JSON.stringify(['race', race.track.id, race.track.coords, race.participants.map(participant => [participant.id, participant.spec.id, participantColour(race, participant)])]);
}
