# Race stability and rendering load — 2026-11-15

## Report and scope

The player reports complete freezes during races and low/unstable FPS. The exact original freeze was not reproduced, so this change does not claim a single confirmed cause or guarantee that all freezes are eliminated. It repairs demonstrated resource ownership and context-recovery defects, bounds optional startup work, and reduces optional effects under sustained frame pressure.

## Changes and reproduced failures

- Wheel materials and the tyre texture are shared across cars and engineering viewers. Teardown previously disposed resources still used by another live car. Canonical resources now stay owned by the application; per-instance resources still dispose normally.
- Desktop HDR loading, decoding and reflection prefiltering now settle before shader warmup. One five-second deadline covers both optional HDR requests and response bodies; a late response cannot restart decoding after fallback. Medium/low and mobile retain their existing lighter environment paths.
- Adaptive cinematic effects reuse their existing targets and move from six rendering passes to three, then one under sustained presented-frame pressure. The desktop drawing buffer stays fixed. Recovery is gradual; background/unfocused samples do not trigger this adaptation, and disabling automatic quality preserves the selected effects.
- A lost WebGL context disables local input and pauses a solo session. Resource rebuilding is cancellable, serialized and waits for scene construction. A second loss invalidates the previous job. Recovery leaves a solo session paused for explicit continuation; it does not globally pause a multiplayer room.
- A targeted reproduction exposed a pending shader compilation poll reading a replaced program cache after context restoration. The bundled Three.js poll now rejects on context loss/cache replacement instead of throwing outside its promise and leaving loading blocked.
- Another reproduction showed an online countdown re-enabling input while graphics were unavailable. Countdown and start transitions now preserve the recovery input/UI guards.
- Once-per-second DOM diagnostics expose frame, context and resource counters for subsequent reports.

## Verification

- Grand Prix: **155/155 tests passed**, serial execution.
- Motorsport Manager regression: **125/125 tests passed**, serial execution.
- Regression tests reproduced the broken shared-resource teardown, stalled HDR body, shader-poll failure, blocked warmup and countdown input before their fixes. Existing quality/resize behavior also remains covered.
- Independent code review identified the startup and countdown issues above; re-review found no remaining concrete blocker.
- Actual local browser check: APEX Park, Aurora S1, seven AI opponents, cinematic preset, cockpit, automatic quality enabled. The drawing buffer was verified as **1920 × 1080**, ratio 1.0. Short samples during the checked session were approximately **57–61 FPS**, with full cinematic effects. This is an absolute smoke-test observation, not a measured before/after speedup or a long-session benchmark.
- Controlled context loss during initial shader warmup: loading completed, the pause screen showed recovery, then the countdown and race continued normally.
- A second controlled loss during the same race preserved its clock (about 53.25 seconds), rebuilt the picture and allowed explicit continuation; acceleration subsequently reached 69 km/h. Ordinary pause/continue also worked afterward.
- Resource counters returned to 645 geometries, 271 textures and 61 programs in the checked race after recovery. No monotonic growth was demonstrated in this short check; that does not establish long-session leak freedom.

## Limits and follow-up

The original user's Chrome race freeze, a real driver reset, long online sessions, every circuit/car combination and physical mobile devices remain unverified. A separate browser window produced a one-frame-per-second throttle while its DOM stayed responsive; that result was excluded from GPU performance conclusions. No user browser tabs or applications were closed. The temporary isolated test tab was closed after verification.

Moving to Godot is a separate project decision. Existing career/economy data and behavior can guide a port, while rendering, physics integration, scenes and online transport require deliberate adaptation and device measurements. An executable wrapper alone would retain the browser rendering engine.
