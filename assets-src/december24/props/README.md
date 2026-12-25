# Town props and road traffic

Run the five Python scripts from the repository root with NumPy installed.

```bash
for group in play cars street garden signs; do
    python3 "assets-src/december24/props/$group.py" || exit
done
```

Pass base model names to rebuild individual items. For example, `python3 assets-src/december24/props/cars.py pickup` also rebuilds the pickup's existing far mesh. Run the groups in sequence because the prop groups share a catalog.

Keep the committed GLBs present. The exporter reads them as templates for the original skeletons, skin binds, collision meshes, named sockets, glass, maps and changeable sign faces. It replaces the primary visible mesh and updates existing catalog rows. Rebuilding in place is deterministic. The exporter replaces changed files atomically, so shared hard links remain untouched elsewhere.

## Integration

* Coordinates are metres with Y up. Most props face −Z. The two junction signs face −X to match the world builder's additional rotation.
* Prop pigment is linear vertex color. The cobra lens and gazebo globe sample the emissive cell. The other prop surfaces use dark emission UVs so night overrides can apply the shared texture safely. Keep the shelter's independently named glass, map and sign surfaces intact.
* Both car levels use one skinned mesh. The road shader and parked-car multimeshes read the same atlas UVs. Keep the paint, lamp and wheel cells inside their gutters. The game chooses paint per car and spins the four wheels around local Y. The wheel centers, cabin heights and bumper limits must match the contact bounds and distant meshes in `game/crowd/traffic.gd`.
* Reimport changed GLBs in Godot. Run `godot --headless --path game --script ../tools/check_ambient_vehicles.gd` to check wheel travel, contact bounds, pooling and painting. The Python check in `assets-src/check_ambient_vehicles.py` still enforces older minimum triangle counts that exceed these models' budgets.
