# Engineering workshop validation

## Reproduction and result

Run `npm test` from `games/apex-grand-prix` and independently from `games/apex-motorsport-manager`. The new feature requires no dependency installation or service. Final local results: **78 Grand Prix tests and 125 Manager tests passed**. The configured pre-push gate also runs both games on the committed tree.

## Model, ownership and persistence

- Ten explicit ICE/electric profiles and four assembly types per car are covered structurally: 40 factory and 40 fully upgraded assemblies. Geometry is finite; EV models/options exclude induction and clutch assemblies.
- Factory component multipliers remain neutral. Existing tuning, electric drive, online factory behavior, economy and the 10-car × 3-track qualification matrix pass.
- Shared thermal reservoirs include airflow/fan cooling and temperature-dependent protection. Power protection feeds back into waste heat. Tests cover timestep consistency, bounded long stationary loads, brake/damper fade, cooling changes and invalid values.
- v9 -> v10 migration preserves money, XP, garage, existing packages, saved/active setups, records and career programmes. Legacy v1 setups gain new defaults without changing their format version. Imports cannot install unowned or incompatible parts.
- Quotes and purchases share the catalogue. Duplicate orders, insufficient funds, skipped tiers, unowned cars and unsupported components are rejected. Closed park blocks installation and history changes. Normal free undo/redo still works.
- An independent review found and closed two defects: HUD milliseconds were converted at the thermal-alert boundary; resuming a bench invalidates a factory snapshot from an earlier time. New regressions failed before each fix and pass afterward. Final review found no blocking P1/P2 issues.

## Thermal comparison

The real UI ran the 180-second programmed endurance load at 35°C with no incoming airflow. At the same modeled time:

| Aurora configuration | Coolant | Available output |
| --- | --- | --- |
| Factory cooling | 159.2°C | 58.8% |
| Cooling tier 2 | 134.3°C | 83.7% |

These are deterministic game-model outputs, not physical measurements or a claim of real engine engineering accuracy. The bench exposes the model time multiplier explicitly. Fixed-step traces, completed-run stopping, pause/reset, bounded histories and stock comparison are tested.

## Browser checks

Checked the running game at desktop size and a 390 × 844 viewport. No physical phone certification or long driving/AI playtest is claimed.

- All ten cars open their own engine construction and one live assembly canvas. ICE, electric drive, reduction gear and suspension were inspected. Pointer orbit and exploded view work; installed cooling equipment changes the actual assembly.
- A cancelled radiator order retains 50,000 CR. Tier 1 costs 330 CR; tier 2 subsequently costs 780 CR, leaving 48,890 CR. Purchased ownership/installation survives reload. Returning to factory is free.
- Explicit quota failure during a paid induction order restores money, ownership, draft and active setup. The UI reports the failure.
- Rookie factory scrutineering rejects the installed cooling tier and gives a repair route. Bronze's prepared series accepts tier 1. Event preview is explicitly distinguished from career access.
- The heat overlay and live sensors agree with the shared bench state. The mobile suspension rig completes its 150-second programme without horizontal panel overflow.
- Leaving an active rig at 0.3 seconds cancels simulation and removes its canvas. Its elapsed DOM value remains unchanged after navigating home and garage.
- A practice session launched from the real garage/workshop reaches the driving HUD with the configured Aurora and returns through “Завершить сессию”. It records 517 telemetry samples, including the actual thermal sensors, without a wallet reward. It did not include a manually driven timed lap.
- Rapid viewport changes initially exposed a ResizeObserver delivery loop. Both assembly and existing car preview now coalesce resize work outside observer delivery, skip unchanged/zero sizes and cancel pending work on stop/disposal. Regression tests cover the callbacks; repeated real compact/desktop transitions and the original home/garage preview work afterward. The global error handler remains intact. This follows the platform's [ResizeObserver observation-error guidance](https://developer.mozilla.org/en-US/docs/Web/API/ResizeObserver#observation_errors).

Render/lifecycle tests also cover finite explosion, idle scheduling, pause, visibility, reduced motion and resource disposal. Repeated installed-component changes release old geometry; unchanged telemetry does not rebuild it. Screenshots, diagnostics, controlled profiles and fixtures remain local and excluded from Git.
