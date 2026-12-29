# Cleveland Park Zoo Entry Playground

The [city renovation](https://www.greenvillesc.gov/cleveland-park-playground-renovations)
and [October 2026 walkthrough](https://kiddingaroundgreenville.com/cleveland-park)
show the two play areas between Cleveland Park Drive and the Swamp Rabbit Trail
northeast of the zoo gate. Look for the roughly 27-foot tower, three slides, the
lower play area and the pair of shelters. Brooks’ Playground and the play space
inside the zoo are separate sites.

## Location and grade

The midpoint is (1375.3, −150.4) in the game’s east and south coordinates.
The line between the shelters runs southwest to northeast, about 42° north of
east. The two play areas follow OpenStreetMap ways 65698564 and 65698499.
The shelter footprints anchor the ends of the model. Ground heights are approximate
and blend back into the 4 m survey at both the road and the trail.

| Area from southwest to northeast | Finished height in metres |
| --- | ---: |
| Shelter 2, formerly 30, way 65698541 | −18.84 |
| Tower and climbing area | −18.92 |
| Central plaza | −18.62 |
| Lower play equipment | −18.54 |
| Shelter 1, formerly 29, way 65698556 | −18.40 |

## Rebuilding

Run these commands from the repository root. The generator creates the geometry
and surface details without embedding the reference photographs.

```sh
python3 assets-src/landmarks/cleveland_play_build.py
python3 tools/check_cleveland_play.py
godot --headless --path game --import
tools/run_check.sh check_cleveland_play
```

Use the `cleveland` and `cleveland_little` cameras in the
[Greenville reference guide](greenville-reference-routes.md) to compare the
views of the tower and smaller play area from the trail.
