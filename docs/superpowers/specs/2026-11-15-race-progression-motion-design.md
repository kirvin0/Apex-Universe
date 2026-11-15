# Grand Prix race progression and menu motion

The user requested animated rewards after every race, visible level and league progression, and more contextual menu motion. Existing visual direction remains a restrained racing presentation without neon or cyberpunk effects. Work is authorized for implementation in the installed shared checkout; preserve the synchronized track update at 88cf2cd.

## Approach

Keep reward calculation and immediate saving unchanged. Capture immutable before/after snapshots around the existing race transaction and animate a separate presentation model. This avoids coupling saved rewards to animation completion. CSS-only counters cannot faithfully show level boundaries; a new animation dependency is unnecessary. Use a bounded requestAnimationFrame sequence for counters and native Web Animations for screen/card entrances.

## Behavior

- Every rewarded finish shows credits, XP, the previous/current level and an XP gauge.
- League results show the actual league rating before/after; free races and non-improving results clearly show why rating did not change.
- Level and league promotions receive a finite, distinct reveal; never announce a promotion for a failed objective or identical result.
- Multiple level crossings, maximum level, zero gains, replaying the results and leaving mid-animation preserve exact saved totals.
- Menu, track cards, career, garage and settings use short staggered entrances and restrained hover/press feedback. No infinite decorative animation or layout animation during driving.
- Reduced-motion preference shows final values immediately, including if changed during an animation. Hidden pages and closed screens cancel outstanding work.
- Results remain usable during animation. Responsive layout and keyboard focus remain intact.

## Validation

Test snapshots against real career rewards, level boundaries, rating idempotency and promotion. Test the animation lifecycle with a controlled frame scheduler. Inspect actual menu/results in a browser, plus compact results and reduced motion. Run both game suites before publishing the scoped commit to main, as requested by the shared repository workflow.
