# Grand Prix career and economy revision

## Intent

Rework the existing Grand Prix career so buying cars, improving driving and moving between disciplines remain achievable and worth returning for. The user requested implementation and delegated the detailed balance and mechanics. Preserve the restrained UI and the recently added post-race progression animation.

## Audit

At the current baseline a two-lap Rookie win pays 335 CR / 79 XP, while an easy drag win pays 94 CR / 41 XP. Using explicit comparison assumptions of 205 seconds for the circuit cycle and 30 seconds for a drag cycle, drag yields 3.6 times as much XP per minute. A deterministic repeated-podium example still cannot buy Veloce after 20 races: credits are sufficient but level 4 requires 2250 XP. First three Rookie events are additionally gated at pilot levels 1, 2 and 3. Lap records are compared across tracks for the same car.

## Chosen approach

Revise the existing economy and add connected, persistent driving programs. Retuning numbers alone would leave few goals; a separate battle pass or new currencies would increase complexity without making races better. Keep CR, XP and league rating, with distinct purposes. No real-money mechanics, random reward boxes, login penalties or expiring progression.

## Economy and access

- Initial balance stays 900 CR. Preserve existing credits, XP, cars, upgrades, setups, records and league unlocks through a v8 -> v9 migration; keep the same storage key.
- Pilot XP threshold becomes `180*n + 100*n*n`, where `n = level - 1`; this never lowers an existing pilot level.
- Car prices/levels: Aurora 0/1, Veloce 4500/3, Nord 8000/4, Kerbside 11000/5, Tempest 14500/6, Cinder 21000/8, Pinnacle 28000/10, Volt 36000/11, Stratos 46000/13, Apex GT-R 58000/15. Existing purchased cars remain purchased.
- Maintain meaningful upgrade purchase/install choices and the existing technical classes. Do not change physics or regulations to fake progression.
- All Rookie events open at pilot level 1. The three events in Bronze/Silver/Gold/Elite open at levels 2/4/6/8 respectively, alongside the existing league and previous-win conditions.
- Circuit base reward per planned track-distance unit: credits `130 + placeCredits * .45`, XP `55 + placeXP * .5`, multiplied by existing difficulty/field/event factors. Drag base: credits `30 + placeCredits * .085`, XP `6 + placeXP * .055`. Circuit clean bonuses remain 30 CR / 10 XP per unit; drag clean bonuses become 8 CR / 3 XP. Retain planned-distance payout to prevent distance farming; cap result positions to their actual field and event multipliers to the supported range.
- Every official event gains a first-win bonus where absent: 350/160 in Rookie, 650/220 Bronze, 1000/280 Silver, 1400/360 Gold, 2200/480 Elite (CR/XP). Preserve authored drag bonuses. Repeat results do not farm league rating or first-win rewards.
- Personal bests are stored per track and car. A record always updates if improved; monetary record bonuses require a first record or a meaningful improvement of at least 0.5 percent (minimum 50 ms), avoiding one-millisecond bonus farming.

## Persistent mechanics

1. **Sponsor programs:** select Precision (three competitive circuit finishes, two clean), Pace (three competitive circuit finishes, two podiums), or Explorer (three different competitive venues, including drag). Completing the first deal awards 750 CR / 180 XP, with bounded renewal-tier and league scaling. Precision/Pace exclude short drag duels to avoid recurring-bonus farming. One program progresses at a time. Switching preserves partial progress; a completed deal pays once and needs explicit renewal. The quoted reward locks before a race can promote the player. No calendar expiry or entry fee.
2. **Venue mastery:** all four venues maintain competitive finishes, clean finishes, podiums, driven cars and per-car records. Bronze requires 2 finishes and 1 clean finish (350 CR / 100 XP), Silver 3 podiums and 2 different cars (700 / 180), Gold 6 clean finishes and 3 cars (1600 / 350). Tiers are awarded in order, once each. Solo practice cannot mint podium medals or sponsor progress.
3. **Career milestones:** one-time driving, exploration, car-use and league milestones from actual progress, with fixed disclosed rewards. These make the early ladder active and reward returning to starter cars and old venues. Preserve all claimed IDs across reloads.
4. **Garage goal:** pin a car to save for; display both credit and XP requirements and direct links to the garage. Choosing or changing a goal is free and does not buy, reserve, lock or deduct anything. On purchase, select a sensible next goal.

## Presentation

- Add a concise next-goal card, a Programs tab, sponsor choices in Contracts, and a goal button in the car inspector. Keep the league and event flows intact. Each program card shows the next concrete requirement and an action to race or inspect the target.
- Post-race animation includes all earned bonuses in the same before/after transaction. Show a concise program-completion highlight and keep the full breakdown expandable.
- Pre-race quotes remain the exact base reward; explain first-win and program bonuses separately. Explain CR (purchases), XP (pilot/car unlocks), rating (best official results) in a short help disclosure.

## Acceptance and validation

- First non-starter car is reachable in roughly 3-6 varied podium races, or within 10 modeled ordinary finishes. Treat these as simulated balance targets, not claims of measured play time or win probability.
- A deterministic legal-car campaign reaches every league and can eventually complete every existing event without a progression deadlock. Report assumptions and race counts using a checked-in audit tool.
- Tests cover migration without reset, exact-once sponsor/medal/milestone payments, goal actions without spending, per-track records, drag/circuit comparison, failed objectives, repeat league results, malformed saves, and complete UI-to-save/reload behavior.
- Inspect actual browser flows and compact layout; retain both game test suites and the shared Git synchronization/publish workflow.
