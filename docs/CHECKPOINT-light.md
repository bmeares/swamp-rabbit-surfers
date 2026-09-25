# Checkpoint: lighting, sky, water (2026-09-25)

Scope: sky, clouds, exposure, ambient, fog, grade, falls water / whitewater / spray, river water, night-window
moire, snow and rain visuals, floating labels. Verified with GPU stills on the Mac Mini (Metal, M1) in both
renderers; headless `check_env`, `check_weather` PASS on this box (`check_ui` see "Left").

Stills (the Mac display now gives 1280x720 fullscreen, the originals were 1920x1080):
- `build/renders_light/before_forward_plus/`, `before_mobile/`: the first GPU stills (copies of build/renders*).
- `build/renders_light/v1_* .. v4_*`: the iterations (physically based pass), `s1_*, s2_*`: after the art
  direction arrived (Firewatch / Sable / A Short Hike, DESIGN.md): painted sky, strong haze, flat water.
- `build/renders_light/after_forward_plus/`, `after_mobile/`: final, all nine world poses.
The v1..after stills were rendered with the hand-off edits below applied temporarily to the Mac's copy of
world_builder.gd (restored after each run); without them the spray and landmark labels stay as before.

## What changed

1. **One painted sky for every hour and both renderers** (`game/world/sky.gdshader`, new). Replaces PhysicalSky
   (grey-teal under Forward+ auto exposure, beige on Mobile because the depth fog had sky_affect 1) and the
   night_sky swap (night_sky.gdshader deleted, unused). A three-stop gradient horizon -> band -> zenith per hour
   (env.LOOK) tinted per season (SEASON_SKY: summer hazier, fall deeper, winter paler), warm glow round the sun,
   sun disk, simple soft cloud shapes that drift (a 512 px seamless noise made at runtime in
   `env.cloud_texture()`, mostly its big shapes, soft-edged blobs in two tones, lit tops / shaded bellies, a rim
   toward the sun), a few long cirrus strokes, stars / Milky Way / moon at night, clouds hide stars. Radiance
   128 px. Per season: cloud cover (fall 0.36, summer 0.46), cirrus, haze. Weather: overcast greys the stops and
   closes the deck, snow closes it fully and flattens it to a soft grey.
2. **Deterministic exposure and ambient** (`env.gd` LOOK table, below). Auto exposure is off everywhere; the
   curve drives `camera_attributes.exposure_multiplier` (so menus.gd's +0.35 EV title bump on
   `tonemap_exposure` still stacks), ambient colour + energy (sky contribution 0.35), sky colours, cloud colours.
   Without SDFGI (Mobile, Low/Medium) ambient x1.35 stands in for bounce light. Night: dark blue sky, windows and
   lamp pools warm, trees lit only by lamps and the moon (moon light 0.06..0.20 by phase).
   Golden hour: sun reaches full energy at 6 deg (was 10), warmer sun colour, peach horizon, blue zenith.
3. **Fog / atmospheric perspective**: the same exponential depth fog on every renderer, strong (fall 0.0003/m:
   26% at 1 km, 78% at 5 km; summer 0.0004) so far ridges stack in paler bands, colour = the painted horizon
   (+15% band), aerial perspective 0.25, sky affect 0, light sun scatter (Godot's height fog is distance-
   independent, so it would haze the foreground: unused); volumetric fog on Forward+ cut from
   0.006 to 0.0009/m (it was the "orange soup": 45% extinction per 100 m), length 250 m, sky affect 0.
   Grade: saturation 1.12, contrast 1.06, a milder warm 1D correction (blue ceiling 0.94, was 0.86).
   `golden_hour.tres` ships SDFGI/SSR/SSAO/volumetric fog off; `apply()` turns them on for Forward+ only
   (Mobile logged four "only available in Forward+" warnings at load).
4. **Mobile "Index p_mipmap = 1 is out of bounds"**: caused by falls_water's SCREEN_TEXTURE copy on Mobile
   (confirmed: it disappeared when the screen read went). falls_water no longer reads the screen at all. Glow
   also waits for a >= 256 px viewport (harmless, kept).
5. **Windows moire** (`windows.gdshader`): the wall axis came from `dot(world xz, tangent of the interpolated
   normal)`, which on smooth-shaded kits swung metres per pixel (the zebra "barcodes"). Now: the flat face
   normal from screen derivatives picks the world axis, the window pulse is box-filtered over the pixel
   footprint (analytic integral), and once a cell is under ~8 px the lit/unlit pattern fades to its average.
6. **Water, stylised** (flat colour with foam lines). `water.gdshader` (river, lakes): world_builder's muted
   SEASON_WATER pushed to a bold teal-green (saturate 1.9, lift 1.25), lighter painterly patches, thin drifting
   foam lines (contours of a slow noise field carried by the flow), round flickering sun glints (day only), a
   soft sky sheen at grazing angles; opaque, no depth read (the ribbons float 0.1 m over the terrain, so
   depth-based shore foam lit the whole river). `falls_water.gdshader`: steepness from the face normal (no
   sawtooth at the lips), crisp flow-stretched white streaks racing downhill (~70% cover on the drops, teal
   water between), crisp lace where the water thins, flat teal pools with glints, no SCREEN_TEXTURE.
   `whitewater.gdshader`: Codex sheets flattened toward white with crisp alpha edges. `spray.gdshader` (new):
   a few soft round lit puffs with a lumpy rim, life fade, depth fade (needs hand-off 1: 6 per anchor).
7. **Labels** (`content.gd`): sign, NPC and bus Label3Ds are "floating tags": invisible until within range
   (signs 24 m, NPC names 14 m, buses 40 m) and within ~35 deg of the view axis, eased in; never with no
   player (title). `Content.floating_tag(label, range)` is static so world_builder can use it (hand-off 2, 3).
8. **Snow / rain** (`weather.gd`, `precip.gdshader` new): camera-facing, vertical, motion-streaked soft quads
   (snow 2.8 x 6.5 cm, rain 0.7 x 50 cm) emitted round the eye (snow was spawned 12 m up with a 9.8 m fall:
   it never reached eye level, so only "stars" above showed), faded in near the lens and out by 11..12 m,
   dimmed at night. Weather globals: checked via ProjectSettings `shader_globals/*` instead of the editor-only
   `global_shader_parameter_get_list` (it logged an error and a duplicate-add error per global).
   Env re-applies weather while the clock is frozen (a frozen still in "snow" had a clear sky).

## Exposure curve

Interpolated with smoothstep between rows of `env.LOOK` by sun elevation (deg):

| sun elev | exposure | ambient colour (sRGB) | ambient energy |
|---|---|---|---|
| <= -18 | 2.30 | 0.14, 0.20, 0.42 | 0.17 |
| -10 | 2.25 | 0.15, 0.20, 0.42 | 0.18 |
| -6 | 2.00 | 0.24, 0.24, 0.44 | 0.22 |
| -3 | 1.70 | 0.40, 0.34, 0.48 | 0.30 |
| 0 | 1.35 | 0.62, 0.50, 0.50 | 0.42 |
| 4 | 1.15 | 0.78, 0.64, 0.54 | 0.48 |
| 10 | 1.05 | 0.74, 0.70, 0.66 | 0.50 |
| 20 | 1.00 | 0.66, 0.72, 0.84 | 0.50 |
| >= 45 | 1.00 | 0.66, 0.73, 0.86 | 0.50 |

By clock hour (ambient x1.35 without SDFGI; overcast adds up to x1.12 exposure, x1.15 ambient):

| hour | fall elev | exposure | ambient | summer elev / exp | winter elev / exp |
|---|---|---|---|---|---|
| 00:00 | -57.0 | 2.30 | 0.17 | -29.5 / 2.30 | -74.9 / 2.30 |
| 06:00 | -21.8 | 2.30 | 0.17 | -3.9 / 1.76 | -17.1 / 2.30 |
| 07:00 | -9.5 | 2.24 | 0.18 | 7.2 / 1.10 | -5.4 / 1.97 |
| 07:30 | -3.3 | 1.71 | 0.30 | 12.9 / 1.04 | 0.2 / 1.35 |
| 08:00 | 2.7 | 1.20 | 0.47 | 18.9 / 1.00 | 5.6 / 1.13 |
| 09:00 | 14.5 | 1.03 | 0.50 | 31.0 / 1.00 | 15.6 / 1.02 |
| 12:00 | 42.8 | 1.00 | 0.50 | 67.0 / 1.00 | 33.8 / 1.00 |
| 16:30 | 28.7 | 1.00 | 0.50 | 48.2 / 1.00 | 9.8 / 1.05 |
| 17:30 | 18.0 | 1.01 | 0.50 | 35.9 / 1.00 | -0.9 / 1.43 |
| 18:00 | 12.2 | 1.04 | 0.50 | 29.7 / 1.00 | -6.6 / 2.01 |
| 18:30 | 6.3 | 1.12 | 0.49 | 23.7 / 1.00 | -12.4 / 2.26 |
| 18:45 | 3.3 | 1.16 | 0.48 | 20.7 / 1.00 | -15.4 / 2.29 |
| 19:00 | 0.3 | 1.35 | 0.42 | 17.7 / 1.01 | -18.3 / 2.30 |
| 19:15 | -2.7 | 1.69 | 0.30 | 14.7 / 1.03 | -21.4 / 2.30 |
| 19:30 | -5.8 | 2.00 | 0.22 | 11.8 / 1.05 | -24.4 / 2.30 |
| 20:00 | -11.9 | 2.26 | 0.18 | 6.0 / 1.12 | -30.5 / 2.30 |
| 21:15 | -27.3 | 2.30 | 0.17 | -7.5 / 2.08 | -45.8 / 2.30 |

## Hand-off edits (game/world/world_builder.gd, not mine)

The Mac renders applied exactly these three edits (a temporary patch, reverted after each run).

1. `_falls_setup`: replace everything from `var pm := ParticleProcessMaterial.new()  # small rising, drifting spray`
   through `mists.append(p)` with:

```gdscript
	var pm := ParticleProcessMaterial.new()  # soft mist rising off the plunge (world/spray.gdshader puffs)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 35.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.6
	pm.gravity = Vector3(0, 0.05, 0)
	pm.damping_min = 0.2
	pm.damping_max = 0.4
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.8
	pm.scale_min = 0.9
	pm.scale_max = 1.6
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var qm := ShaderMaterial.new()
	qm.shader = load("res://world/spray.gdshader")
	quad.material = qm
	for e in inst.find_children("mist_*", "Node3D", true, false):
		var p := GPUParticles3D.new()
		p.name = "mist"
		p.amount = 6
		p.lifetime = 3.0
		p.process_material = pm
		p.draw_pass_1 = quad
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_range_end = 250.0
		p.emitting = true
		e.add_child(p)
		mists.append(p)
```

2. `_landmarks` (the placeholder landmark name label: "Charles Townes statue", "Huguenot Mill", "Unity Park",
   "Main Street storefronts", "Shoeless Joe Jackson statue"), replace

```gdscript
		label.pixel_size = 0.03
		label.font_size = 48
		label.no_depth_test = true
		node.add_child(label)
```
   with
```gdscript
		label.pixel_size = 0.012
		label.font_size = 48
		node.add_child(load("res://content/content.gd").floating_tag(label, 30.0))
```

3. `_placeholder` (every module label, drawn even when the glb exists), replace

```gdscript
	l.pixel_size = 0.01 if module == "neighborhood_sign" else 0.02
	l.visibility_range_end = 150.0
	node.add_child(l)
```
   with
```gdscript
	l.pixel_size = 0.01 if module == "neighborhood_sign" else 0.02
	node.add_child(load("res://content/content.gd").floating_tag(l, 30.0))
```

## Left / for other owners

- **Title vista (terrain)**: the Reedy below the falls is under the terrain: the big flat green "lawn" in
  front of the cascade in title_vista.png is terrain covering the river channel and the plunge pool; only a
  sliver of the pool shows at the foot of the falls, and the `mist_*` anchors sit under / on that lawn, so the
  (now soft) spray puffs float over grass. Needs the terrain carved to the river bed (terrain.gd owner). The
  vista itself (Codex camera) mostly sees shade at 18:30; with the river open it should carry the shot.
- **Terrain albedo**: grass reads pastel/flat mint and has tan "dry" blotches (terrain textures, not the grade:
  saturation/contrast are up and the ambient is neutral-warm by day); Paris Mountain is a brown dune texture
  (reads as desert under any light); Main St's roadway in main_street_night is terrain dirt lit orange by the
  lamps (no asphalt). Placeholder white box buildings dominate the Paris Mountain view.
- **Forward+ vs Mobile at night**: SDFGI bounces lamp light onto the Main St trees and ground, so Forward+ night
  is warmer/brighter near lamps than Mobile; both read as night. Lamp energies are world_builder's.
- `tools/check_ui.gd` "continue" fails here: the `Loading` control is still up 70 frames after Continue.
  game/ui/menus.gd has 244 uncommitted lines from the UI agent; nothing in my files touches the loading screen.
- `interact/field.gd:47` still calls the editor-only `global_shader_parameter_get_list` (one error per launch).
- trail.gdshader untouched (now owned by the roads agent).
- Not done: planar reflections (stylised flat water does not want them), cloud shadows on the ground.
- Suggest to the world_builder owner: SEASON_WATER could be authored bold (the shader saturates it now), and
  real river depth (carved bed) would allow true shore foam lines; the falls mist anchors want checking once
  the terrain is carved (they are placed at pool level).
- trail_tunnel_summer: the densest-trail pose moved (world changes by others); under the canopy the ground
  reads dark green-teal on Forward+ (SDFGI green bounce + sky ambient); check after the roads/terrain passes.
