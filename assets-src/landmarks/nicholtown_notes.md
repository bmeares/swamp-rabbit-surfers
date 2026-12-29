# Nicholtown Community Center

The [City of Greenville renovation](https://www.greenvillesc.gov/nicholtown-community-center-renovation)
at 112 Rebecca Street reopened on April 23, 2026. The older building outlines still
locate the main hall, gym and shelter. Use the reopening photographs for the sloping
entrance canopy, exposed rafters, cedar siding, windows, lime panel, porch ramp
and arched neighborhood sign. The model, lettering and surface patterns are made in code.

The generator places the entrance floor at (2042.6, 13.85, 531.4) in world metres.
The gym sits at 13.00 m and the north shelter at 14.80 m. These pads blend back
into the 4 m survey grid before Rebecca Street. Grading leaves x ≥ 2066.6 m
alone. The building outlines, parking and sidewalks come from the project GIS layers
in `data/geo`. The site plan is an approximation at game scale.

## Rebuilding

Run the generator from the repository root, then import the model in Godot.
The matching JSON includes the floor grid, building outlines, lights and prop exclusions.

```sh
python3 assets-src/landmarks/nicholtown_center.py
godot --headless --path game --import
tools/run_check.sh check_nicholtown_center
```

The check samples the finished grade, entrance, exclusions and collision shapes.
For the same views on a graphical desktop, run `godot --path game --script
../tools/check_nicholtown_center.gd -- --out=/absolute/path/to/shots`.
