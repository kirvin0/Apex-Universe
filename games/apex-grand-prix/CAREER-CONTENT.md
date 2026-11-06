# Career content

Career data lives in `src/career.js`. Keep content in the registries there so the garage, career page, rewards, and race setup read from the same source.

## Adding content

- **Car:** add its driving and display spec in `src/cars.js`, then add `{ id, price, level }` to `CAR_CATALOG`. Mark starter cars with `starter: true`.
- **Part:** add a row to `UPGRADE_PARTS` with three costs, three player-facing effect descriptions, and three `modifiers` entries. Each modifier can change `phys` values by multiplier and `stats` values by points. The garage and offline race physics both use this registry.
- **Career event:** add a `CAREER_EVENTS` row with its race settings, unlock level, and reward scale. Event starts and results are recorded by event ID.
- **Daily contract:** add a row to `DAILY_CONTRACTS` with a unique ID, display text, rewards, and a `condition(result, personalBest)` callback. Only IDs are saved, so changing display copy or adding a contract does not rewrite player profiles.
- **Mastery reward:** add a level and reward to `CAR_MASTERY_REWARDS`. Rewards are claimed once per car and milestone.

## Save data

Career profiles are local to the browser and are versioned with `CAREER_VERSION`. The desktop launcher reuses its saved localhost port so browser storage keeps the same origin between normal launches. When changing the saved profile shape, increment the version and add a step to `CAREER_MIGRATIONS`; migrations must preserve credits, unlocks, records, and already claimed rewards. Do not change `CAREER_KEY` for a schema update, or existing profiles will appear to reset.

This is a local progression system. Online race results can award progress on the device that played, but profiles do not sync between browsers or devices. The free public tunnel can also issue a different address after a restart, so remote browser storage may be a separate profile. Tuning applies only to solo races so garage upgrades do not give an advantage in online rooms.
