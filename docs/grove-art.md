# Sunday Rides artwork

The title, Play menu, loading screens, season selector and library images are photographs of the Godot world. They use the same bike, rider, clothing, materials and lighting as the ride. Keep the title treatment, controls, loading messages and focus states in the interface so they scale with the player's text size.

## Photograph the city

Use the release version of Godot 4.8, the mobile renderer and an isolated save directory. The camera tools need a rendered viewport. Run the following from the repository root on a machine with a display.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
ART="$PWD/build/sunday-art"
mkdir -p "$ART"
godot --headless --path game --import
godot --path game --rendering-method mobile -s ../tools/render_postcards.gd -- --out="$ART/falls"
godot --path game --rendering-method mobile -s ../tools/render_postcards.gd -- --out="$ART/unity" --unity
godot --path game --rendering-method mobile -s ../tools/render_ride_menu.gd -- --out="$ART/play"
godot --path game --rendering-method mobile -s ../tools/render_postcards.gd -- --out="$ART/seasons" --seasons
```

Use `--scout` on the first two cameras for location studies and `--proof` on the Play camera for faster previews. For the final files use the default resolution. The camera scripts set the time of day, wardrobe, aim, picture size and crop.

| View | Selected frame | Destination under `game/ui/loading/` |
| --- | --- | --- |
| Title | `falls/tour.png` | `reedy.png` |
| Falls Park, opening and loading | `falls/stream.png` | `falls_park.png` |
| Free Play at Unity Park | `unity/oak.png` | `unity_park.png` |
| Story at Belladina's | `play/story4.png` | `story.png` |
| Party on Main Street | `play/party0.png` | `party.png` |
| Friends at the Duck Derby | `play/river1.png` | `derby.png` |

Place spring, summer, fall and winter from the seasons directory in `game/ui/seasons/`. Inspect the full frames before replacing the selected files. At Unity Park the front wheel and flower basket lead to the right. The location and lettering should read naturally. Keep faces clear of the menu on the left and check the top and bottom crop on a widescreen monitor. Verify at 1280 × 800 with Large and Larger text, including long loading tips and the first-download screen. Reimport after changing PNG files.

## Residents and the field guide

```sh
godot --path game -s ../tools/render_neighbors.gd -- --out="$ART/neighbors" --everyone
godot --path game -s ../tools/render_field_notes.gd -- --out="$ART/guide"
```

Check the cast against the actual street and conversation models. Keep the original personal reference photographs outside the game, exports and artwork directories. The guide miniatures in `game/ui/guide/` use models from the scene or activity they represent.

## Steam library

```sh
godot --path game --rendering-method mobile -s ../tools/render_postcards.gd -- --out="$ART/library" --library
godot --headless --path game -s ../tools/compose_library.gd
python3 tools/check_steam_art.py
```

The last two commands check the selected source files. To refresh the art, review the new cover, capsule and banner frames, copy the approved sources to `assets-src/steam/sunday/raw/` and run the composition script with `-- --write`. Run both checks again. Preserve the separate logo placement used by the Steam client.

## Pinckney Street and the Children’s Garden

Rebuild the house, furniture, and park separately. The room, in-store preview and placement editor share the furniture meshes. The garden paths use the same coordinates for art and walkable surfaces.

```sh
godot --headless --path game -s ../tools/bake_pinckney.gd -- --write
godot --headless --path game -s ../tools/bake_cottage_decor.gd -- --write
godot --headless --path game -s ../tools/bake_linky_stone.gd -- --write
```

The prints in the cottage are photographs taken in the game. Export a 16∶10 frame at 576 × 360 for each subject. Keep the source snapshots out of the export. Use `tools/check_pinckney.gd` to check placement, playback and persistence and `tools/check_linky_stone.gd` to check the garden.

To record **The Long Way Home** again, install the CC0 instruments with `bash tools/audio/fetch_samples.sh` and run `python3 tools/audio/pinckney.py`. Pass a scratch directory as the first argument to audition a different mix. Only the Ogg recording goes into the game.

## Sharing the trail

The city riders use the same bike and helmet geometry as the player. Run `tools/run_check.sh check_trail_cyclists` to measure hands and pedals over a complete turn of the crank.

Regenerate the Unity Park signs and course arrows with `godot --headless --path game -s ../tools/bake_trail_events.gd -- --write`. Run `tools/run_check.sh --fps --timeout=600 check_trail_steering` to ride out of Unity Park with a virtual stick, test both approaches at the Falls Park fork and play through the race controls using the default gamepad mapping.
