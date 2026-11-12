# b95 / 2.62.1 — owner playtest batch (content only, ABI 5, Godot 4.8 beta 3)

Version 2.62.1, Android 86. Content-only under ABI 5: `updater.gd`, `project.godot` (other than the version), native
libraries and export options are unchanged from 2.62.0.

## What changed

1. **Shannon's tour:** the delegation moves at 4.8 m/s (was 3.6), the player's on-foot cruise, and catches up to 5.8 m/s
   when far behind. At that speed they use an easy jog between stops and walk in. Par 6:00 / 5:30 / 5:00.
2. **Knox turf:** turf cells and finished lawns follow the drawn ground (dirt layer included) point by point instead of
   one flat height per cell. Clipping cells 232 of 232 -> 0.
3. **Dark shadows:** cause was the Ultra tier's SDFGI replacing the ambient fill, not the engine (beta 1 and beta 3
   render the same). Ultra no longer enables SDFGI (`game/world/env.gd`); it loses SDFGI's coloured bounce.
4. **Knox rally:** back to visiting Mary, Steve, Shannon, Mike and Tina at their own places (stop briefly in each ring).
   No followers, bell or pizza catch. The optional post-credits victory lap still has the crew riding behind.
5. **Ty and Calin:** listen to five neighbors along the county trail -> trishaw ride with a grandmother -> calm first
   ride on the city link (lamps, no clock, no opponent) -> light the board. Count, blazes and race removed.
6. **Victory sound:** `victory_chime` (2.25 s C-major bell phrase, `tools/audio/build_victory_chime.py`) replaces the
   fireworks bang on mission victories. `fireworks_burst` remains for festival fireworks only.
7. **Fort Fight turret:** W/A/S/D (and arrows) steer the turret on keyboard; a third-person aim runaway is fixed.
8. **Duck Derby:** about 30% faster races; the result split renders at window resolution and shows the winner's duck
   in both halves.
9. **Night windows:** the lit-pattern seed was an interpolated varying (one-ulp differences per pixel -> speckle); it is
   now flat, and the pattern is keyed per wall plane so coplanar facets agree. Lit windows re-roll once.

## Evidence

- Gate on the final tree (beta 3): smoke suite 21/21; Party suite 150 rows, with the four rows that failed under
  parallel load passing when run alone (one, delayed batting, after a real test-load-order fix in `bat_chaos.gd`);
  story checks: trail network 122/0, Greenville welcome 307/0, Knox finale 228/0, Room to Grow, story flow 75/0,
  UI polish; `check_b95_lighting` 38/0, `check_b95_turret_wasd` 21/0, `check_audio` 98/0. Logs `build/b95/gate/`.
- Lighting and windows were reproduced and re-shot on the RTX 5060 (`build/b95/render/gpu/`).

## Not done / known

- 630 downtown facade seams where two coplanar wall pieces have window grids that do not line up (582 truncate a
  window at the seam, day and night; 48 can still half-light one). Needs a massing rebake or a wall-plane window grid.
- `hero_glass` and `district_facade` got the flat-seed change but were not photographed at night.
- No Steam Deck, macOS, Android, Windows or real-browser device run; Deck cost of the full-resolution duck result and
  of the lawn rebuild not measured. Steam Deck pipeline seed is still the beta 1 one (skipped by the launcher).
- Nobody has listened to the chime or played the turret on a real keyboard.
- Three older batting checks (`check_b78_batting_online`, `check_b78_batting_transport`, `check_b79_bat_rebind`) fail on
  fields removed in 2.61.0; `check_b36_seasons` timed out with one terrain row failing (not established as new).
- The Foam Tag renderer crash from 2.61.0 remains unreproduced.
