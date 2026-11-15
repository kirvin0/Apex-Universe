# Grand Prix economy validation

## Reproduce

From `games/apex-grand-prix` run `npm test` and `node tools/audit-career-economy.mjs`. The Manager regression suite runs independently from its own directory. No new package dependencies are required.

## Balance model

The audit calls the actual purchase, payout, programme and technical-entry functions. It disables daily contract rewards and assumes completed, predetermined race results. Campaign victories and special objectives are assumed; this is not a simulation of AI win probability, driving skill or measured play time. Cars must satisfy each event's real factory-setup technical inspection before entering.

| Scenario | Result |
| --- | --- |
| Varied beginner finishes, alternating clean/unclean, three venues | Veloce purchased after race 3 |
| Last place in a four-car field, alternating clean/unclean, three venues | Veloce purchased after race 3 |
| Legal-car winning campaign | All five leagues reached; all 15 events won by race 37 |
| Campaign plus continued driving | All 10 cars owned by race 112 |
| Recurring income, races 51–150, explicit sponsor renewal | Circuit 69,900 CR / 21,930 XP; drag 4,600 CR / 1,000 XP |

Using declared cycle assumptions of 205 seconds for a two-lap circuit and 30 seconds for drag, recurring drag income is 0.45 times the circuit CR rate and 0.31 times its XP rate. These comparisons include repeatable sponsor bonuses, not only the base payout. Venue medals and career milestones are finite first-time awards and intentionally excluded from this steady-state comparison. Precision/Pace require circuit races; Explorer includes drag as one distinct venue.

## Regression coverage

- Grand Prix: 42 tests passed. Manager: 125 tests passed.
- v8 saves retain credits, XP, cars, upgrades, active/saved setups, mastery claims, drag records and league access. Legacy circuit lap times remain unassigned to an unknown venue; drag times have known provenance and populate Drag Strip records without a repeat bonus.
- Sponsor switching, completed-deal renewal, partial progress, offer locking before promotion, programme normalization and reloads are covered.
- Solo practice, failed drift goals, false starts and incomplete results cannot produce competitive programme awards. Small lap improvements update the record while accumulating toward a paid improvement threshold.
- Late positions in a 16-driver field retain distinct base rewards. Pre-race UI quotes pass the actual field size.
- Independent final review found no remaining blocking P1/P2 issues after the regression fixes.

## Browser evidence

Checked the running local game at desktop size and 390 × 844. This is viewport testing, not a physical-phone certification.

- Sponsor selection survives reload; switching and renewing do not charge or pay money.
- Pinning a different car survives reload without purchasing it.
- A controlled finish through the game's finish handler awards the sponsor, venue medal and career milestone together. Reopening the same result retains exactly 3 races, 5,368 CR and 1,397 XP.
- Buying Veloce through the regular confirmation spends exactly 4,500 CR, leaving 868 CR. The car remains selected and owned after reload.
- The next sponsor deal starts with zero counters and no extra wallet change.
- Separate Apex Park / Sierra Alta records display their respective 1:19.000 / 1:50.000 times.
- Programme route actions open the correct preparation screen with opponents. Goal, venue and sponsor cards have no horizontal overflow at the checked narrow width. All 13 milestones are available in the expanded list.
- Explicit storage-write failures show an error and roll back both sponsor and goal actions.
- An ordinary practice session starts with the purchased car, reaches the racing HUD and returns through pause/confirmation without a race reward. Solo preparation says “За финиш”.

Screenshots and controlled profile fixtures remain local and are excluded from version control. Full manual race completion, physical mobile devices and the public hosting deployment were not checked in this change.
