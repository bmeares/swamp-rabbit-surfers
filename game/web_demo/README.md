# Greenville Mini Ride (Web)

This is a separate, small Godot project with its own copies of the low-poly landmark assets. It does not change the full game's main scene or export presets. The scene is a condensed ride between Falls Park, RiverPlace and Unity Park.

After installing the matching Godot 4.7.2 Web export templates, build it from this directory:

```sh
godot --headless --path . --export-release "Web Mini Ride" ../../build/web/swamp_rabbit_web_demo.html
```

The exporter writes the HTML, JavaScript, WebAssembly and PCK files together. The convenience archive at `build/web/swamp_rabbit_web_demo.zip` contains the same files with `index.html` as its entry page and `serve_demo.py` for local play.

Extract the ZIP, run `python3 serve_demo.py` inside the extracted directory, and open the printed `http://localhost:8000/` address on **that same computer**. `localhost` is treated as a secure context by browsers. An `http://192.168.x.x` or other LAN address is not; phones and other computers need the files hosted at a trusted **HTTPS** address. The Web export has thread support disabled, so cross-origin isolation headers are not required, but HTTPS is still required for a non-localhost address. Opening `index.html` directly from disk will not work either.

For a quick Android phone test over USB, enable USB debugging, run `adb reverse tcp:8000 tcp:8000` on the computer while the launcher is running, then open `http://localhost:8000/` **on the phone**. This forwards the phone's localhost port to the computer and avoids the insecure LAN-IP address. For wireless testing or sharing a link, host the same ZIP contents behind trusted HTTPS.

Desktop: WASD or arrow keys to ride, right mouse drag to look, Shift to sprint, Tab to switch between walking and biking, Space to jump, Escape to pause. On touch browsers, drag the left side to steer, drag the right side to look, and use Jump or Walk/Bike buttons.
