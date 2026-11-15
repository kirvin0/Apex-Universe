# Grand Prix engineering workshop

## Intent and authority

The user requested implementation of a polished, animated component workshop: isolated unique engines, transmissions, suspension/chassis for each of the ten cars; an optional geek-oriented loaded bench with sensors and visible overheating; paid parts and free adjustments; league-dependent scrutineering. They delegated detailed design and asked for serious depth. Build on the existing JavaScript/Three.js game, restrained race-weekend palette, real driving setup and shared Git workflow.

## Approach

Extend the existing workshop and physics instead of making an unrelated showroom or replacing the driving model. Reuse its validated setups, undo/redo, save/import, practice telemetry and technical inspection. A pure engineering model supplies both race thermal behavior and the bench; a dedicated procedural Three.js assembly viewer supplies isolated components. No external assets, new runtime dependency, service, paid API or fictitious laboratory measurements.

## Components and data

- Ten explicit engineering profiles identify engine architecture, cylinders/displacement or electric drive, gearbox and suspension construction. Procedural models must visibly reflect those differences; Volt has electric motors, inverter/reduction gear, no combustion cylinder block or clutch upgrades.
- Seven component categories: induction, internals, cooling, transmission, clutch, dampers, brakeCooling. Factory 0 plus two paid tiers, car-dependent prices/compatibility, free installation/removal of owned tiers. Existing four upgrade packages remain intact.
- Ownership lives in `profile.upgrades[carId].components`; installation in `setup.components`. Keep SETUP_VERSION=1 and add defaults through validation so old active/saved/exported setups still work. Career v9 -> v10 preserves all balances, cars, setups, programmes and records. Unknown/unowned/incompatible tiers are rejected or sanitized without minting purchases.
- Each option states its price and concrete tradeoffs. Purchases validate funds/ownership, cannot double-charge, use regular confirmation and must roll back on storage failure. No delivery timers or real payments.
- Free ECU/gearing/suspension settings remain. Add cooling duct and fan duty controls with cooling/drag/accessory-power tradeoffs. New component effects enter the same forecast and race drivetrain; dampers affect contact/fade, brake cooling affects brake fade.

## Shared simulation and interfaces

`src/engineering.js` is pure and imports no career, tuning, Three.js or DOM code.

- `engineeringProfile(specOrId)` -> immutable per-car construction/thermal metadata.
- `COMPONENT_CATEGORIES` -> `{id,section,name}` list.
- `componentOptions(specOrId, category)` -> array `{tier,name,price,description}`; stock price 0. Unsupported categories return only stock.
- `normalizeComponents(specOrId, raw, owned)` -> `{components,errors}`; seven numeric tiers 0..2 bounded to compatibility and owned levels.
- `componentEffects(specOrId, setup)` -> deterministic drivetrain/contact/cooling multipliers with factory neutral power/efficiency/mass.
- `createThermalState(specOrId, ambient=25)` -> numeric sensors `{coolant,oil,gearbox,clutch,brakes,damperF,damperR,motor,inverter,time,powerFactor,brakeFactor,damperFactor}`; all finite.
- `stepThermal(state, specOrId, setup, input, dt)` mutates/returns state. Inputs `{rpmFraction,throttle,speedKmh,brake,slip,roadLoad,ambient}`. Bounded timestep/substeps make results insensitive to rendering frame rate. The bench and race use this same function; online factory prediction must retain existing deterministic network behavior.
- `thermalStatus(specOrId,state)` -> `{level:'normal'|'warm'|'hot',label,hotspots:[sensorKeys]}`.
- `benchSample(specOrId, setup, mode, seconds)` -> `{input,rpm,gear,powerKw,torqueNm}` using actual tuning drivetrain functions in a separate `src/engineering-bench.js` to avoid a dependency cycle. Modes pull/endurance/gearing/suspension; scenarios disclose modeled duration, not measured vehicle performance.

Viewer `src/engineering-viewer.js`: `AssemblyViewer({container,spec,section,setup})`, `.setState({section,setup,telemetry,exploded,heat,running})`, `.dispose()`. Sections engine/gearing/suspension/chassis; telemetry uses the thermal sensors above plus `rpm`, `gear`, `suspensionPhase`. Export `buildAssembly(specOrId,section)` for structural tests. Drag orbit, zoom, reset, explosion and thermal overlay; no continuous render loop when hidden/disposed. Respect reduced motion and cap resolution on compact screens.

## Experience

- Workshop opens to an understandable overview with car identity, subsystem choices and a clear route to bench and accreditation.
- Engine/transmission/suspension/chassis pages show a detached assembly, restrained entrance motion, orbit/zoom, exploded view and sensor-linked heat colors. Existing useful free controls, gearing plot and parameter explanations remain accessible.
- Component shop cards show installed/owned/price, effects and compatibility. A paid part is purchased only after confirmation; installing stock or a purchased tier is free. Closed-park changes are blocked and explicitly explained.
- Bench: select subsystem, scenario, start/pause/reset; animate the actual modeled load and sensors, draw a bounded time-history chart, show warnings and return-to-stock comparisons. Stop work when leaving; no rewards for bench runs. Clearly label simulation and units. A thermal overlay is user-selectable; hot parts become visibly orange/red without neon decoration.
- Accreditation shows selected league/event, current technical class/power/weight, component-tier checks and repair links. Forecast class must use installed engineering effects. No arbitrary fake certificates or hidden gates.
- Same light monochrome/red team palette, dark neutral assembly bay, legible sensor cards, accessible buttons and 390px layout. Animations finite or limited to an explicitly running bench/viewer; reduced motion supported.

## Validation

Meaningful tests cover all ten unique profiles/assemblies, EV compatibility, owned installation and exact purchases, v9 migration/round trips, component power/thermal effects, long loaded versus cooled runs, timestep stability, hot-part power/brake/damper fade, and league/closed-park checks. Retain old factory forecasts/driving, setups, purchases, economy and both games' tests. Browser-check the real workshop, part purchase/cancel/install, heat visualization/bench controls, different architectures and compact layout. Do not claim real-world engineering accuracy or physical-phone certification.
