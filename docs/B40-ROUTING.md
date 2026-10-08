# b40 cross-agent requests (main routes)

## For UX (from FEEL)
Settings screen, Controls/Accessibility section, two CheckButtons. Backend: game/player/feel_prefs.gd (user://settings.json), `const FEEL = preload("res://player/feel_prefs.gd")`
1. "Sprint: Hold / Toggle" -> FEEL.sprint_toggle() -> bool; FEEL.set_sprint_toggle(on) (default false = hold)
2. "Reduce motion" -> FEEL.reduce_motion() -> bool; FEEL.set_reduce_motion(on) (default false; disables FOV kick, speed lines, camera roll, landing squash)
Both live, no restart.

## Final step (main, after all scenery + HERO rebake): loading-screen stills
Bennett 2026-10-07: the loading stills (game/ui/loading/b9_*_ultra.png, used by menus.gd STILLS and the title background at menus.gd:312/1467) are from b9, with odd Falls Park buildings and missing textures. Re-render them on the Mac from the final b40 world (canopy on, char kit on, HERO Falls/Main/Unity work), e.g. via tools/render_stills.gd poses, as b40_falls / b40_unity / b40_mchan (+ maybe a Main St golden hour). Swap STILLS and the title background, and drop unused old loading pngs from the pack.

## For UX (from EVENTS): "what's on" lines on map + journal/scrapbook
Autoload /root/Events: `Events.whats_on_line() -> String` ("On now: Fall for Greenville, Main St (until 22:00)" / "Today: ..." / ""), `Events.next_line() -> String` ("Next: Artisphere, Fri May 8" / ""), `Events.upcoming(n := 3) -> Array[{id,name,day,date_text,in_days,hours:[a,b],where}]`. Call on open, not per frame. One line each under the map title and at the top of the journal/Scrapbook; hide empty strings.

## Release notes (main)
- Pack trim candidates (only if export filters are simple and safe): unused old music fragments (trail/downtown/night/dawn/rain/night_city/winter; festival_* and layer_* still play) per FEEL; old Codex v2/npc + v2/rider glbs are fallback-only (CHAR) — keep one release; old loading pngs after new stills.
