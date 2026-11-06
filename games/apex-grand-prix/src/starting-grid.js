/** Build a fresh grid order without rebuilding vehicles or changing their identities. */
export function startingGridCars(cars, settings, { client = false } = {}) {
  const ordered = [...cars];
  // A guest follows the host's roster, never its own saved solo preference.
  if (client) return ordered;

  const localIndex = ordered.findIndex(car => car.local || car.kind === 'local');
  if (localIndex >= 0) {
    const [player] = ordered.splice(localIndex, 1);
    ordered.splice(settings.playerLast === false ? 0 : ordered.length, 0, player);
  }

  // Qualifying takes precedence only in the main circuit race.
  if (settings.mode === 'drag' || settings.sessionKind || !Array.isArray(settings.qualifyingGrid)) return ordered;
  const byId = new Map(ordered.map(car => [car.nid, car]));
  const qualified = [];
  for (const id of settings.qualifyingGrid) {
    const car = byId.get(id);
    if (!car) continue;
    qualified.push(car);
    byId.delete(id);
  }
  return qualified.concat(ordered.filter(car => byId.has(car.nid)));
}
