# Rider and vehicle integration

Three outfit exports share the same eighteen-bone rig and eleven animations:
casual, cycling, and Furman hoodie. The original v1 names are retained, with
`neck`, `hand.L/R`, and `toe.L/R` added. Clips are in-place at 24 fps: idle, walk,
run, sprint, jump, pedal, coast, skate, fly, sit, lie. Set locomotion loops in
Godot; jump should play once. Sit and lie are stable activity poses with mild
hand motion. These are authored stylized people, not scans.

The revised body is one voxel-unioned sculpt across the torso, neck, arms, legs
and five-finger hands. `continuous_body.py` transfers bone ownership from the
sculpt surfaces, then smooths weights along connected mesh edges. This avoids
assigning an adjacent hand and thigh to the same bone merely because they are
close in the rest pose. Facial relief includes sockets, bridge and tip of nose,
lips and ears; hair variants are crop, tied-back and curls. Garment trim is
joined into the same material/skin. The mannequin-style primitive body is
superseded.

`check_rider_deformation.py` additionally evaluates five frames of every clip
after GLB import and rejects extreme edge extension. Joint alignment alone
cannot detect a wrongly weighted patch of skin.

`check_rider_pose.py` reimports the actual GLBs and checks every animation frame
for gaps at elbows, wrists, knees and ankles. The generator separately rejects
unreachable hand/foot targets. `validate_assets.py` checks exact clip/bone sets,
weights, loop seams, budgets and external maps. These checks caught and corrected
an overly upright cycling torso and overextended walking arms/legs before
handoff. The cycling torso now leans forward enough to reach the handlebar.

Bike and ebike use the v1 rider root offset `(0,0,0)`; trishaw uses Godot
`(0,0,0.22)`. Pedal radius is 0.165 m and duration one second. Rotate crank about
its bone-local Y by `-2*pi*pedal_clip_time`; coast uses `-pi/2`. Wheel spin also
uses bone-local Y (axle along skeleton X), driven from distance/radius. Wheel
radius is 0.34 m; trishaw front pair is 0.30 m. The handlebar's local Y is vertical
and therefore steers. Trishaw axle remains visually fixed, as in v1.

Skates have independent `foot.L/R` transforms. Copy rider foot global poses with
skeleton-space conversion, and lift the rider 0.08 m. Do not attach the entire
pair to a single foot. Their wheel marker bones preserve the required names;
individual skate wheels are rigid geometry, not separate spinning bones.

The jetpack is modeled upright with its base at Y=0. Its nominal rest-pose root
position is Godot `(0,1.12,0.20)`, behind the rider's torso. When attaching to the
spine, convert that world/rest position to the spine bone's local transform;
do not add the full height again to a bone already at torso height. Thruster
bones `thruster.L/R` support tilt. Particles and player collision are supplied by
the game. Animated rideables use the controller's collision, not static trimeshes
inside their skins; parked collision can be created separately by the game.

All vehicles share `vehicle_atlas_*` 2K PNGs. Each outfit has its own 2K PBR set.
`surface_atlas.py` creates original image-space cloth, skin and hard-surface
maps; no unresolved procedural Blender shader is required at runtime. Normal
maps are OpenGL, ORM uses occlusion/roughness/metallic. Only foliage uses vertex
colors for wind; rider and vehicle colors come from their textures.

```sh
python3 assets-src/surface_atlas.py
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_rider.py -- casual cycling furman
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/build_vehicles.py -- bike ebike skates trishaw jetpack
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/check_rider_pose.py
python3 assets-src/validate_assets.py game/assets/v2/rider/*.glb game/assets/v2/vehicles/*.glb
OCIO="$PWD/assets-src/preview.ocio" blender -b --factory-startup --python-exit-code 1 --python assets-src/render_preview.py -- rider_cycling@pedal bike
```
