#!/usr/bin/env python3
"""Export isolated review probes with the release engine and unchanged game sources.

The export template cannot run --script. Wrap the SceneTree probes as Nodes in
a scratch project instead, changing only the review entry scene. On macOS, copy
the release app and replace its bundled Resources PCK: the release engine also
disables --main-pack path overrides. Ship the usual release, never this pack.
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PROBES = {
    "regressions": "profile_b66_regressions.gd",
    "home": "profile_b66_home.gd",
    "body": "check_first_person_body.gd",
    "skaters": "check_crowd_skates.gd",
    "performance": "profile_world_performance.gd",
}
WRAPPER = """signal process_frame
var root: Window:
	get: return get_tree().root
var current_scene: Node:
	set(value): get_tree().current_scene=value
	get: return get_tree().current_scene
func quit(code := 0): get_tree().quit(code)
func create_timer(seconds): return get_tree().create_timer(seconds)
func _ready():
	get_tree().process_frame.connect(func(): process_frame.emit())
	call_deferred("run")"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="native-review-", dir="/mnt/data_pool/srs-scratch") as temporary:
        scratch = Path(temporary)
        game = scratch / "game"
        subprocess.run(["cp", "-a", "--reflink=auto", str(ROOT / "game"), str(game)], check=True)
        for key, source in PROBES.items():
            text = (ROOT / "tools" / source).read_text()
            assert text.count("extends SceneTree") == 1
            assert text.count('func _initialize(): call_deferred("run")') == 1
            text = text.replace("extends SceneTree", "extends Node", 1)
            text = text.replace('func _initialize(): call_deferred("run")', WRAPPER, 1)
            (game / ("review_" + key + ".gd")).write_text(text)
        (game / "review_main.gd").write_text("""extends Node
func _ready():
	var probe := "regressions"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="): probe=arg.trim_prefix("--fixture=")
	if probe not in ["regressions","home","body","skaters","performance"]:
		get_tree().quit(64)
		return
	add_child(load("res://review_"+probe+".gd").new())
""")
        (game / "review_main.tscn").write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://review_main.gd" id="1"]\n[node name="NativeReview" type="Node"]\nscript = ExtResource("1")\n')
        project = game / "project.godot"
        project.write_text(re.sub(r"^run/main_scene=.*$", 'run/main_scene="res://review_main.tscn"', project.read_text(), flags=re.M))
        env = dict(os.environ, XDG_DATA_HOME=str(scratch / "xdg"))
        templates = scratch / "xdg/godot/export_templates"
        templates.parent.mkdir(parents=True)
        templates.symlink_to(Path.home() / ".local/share/godot/export_templates")
        for command, name in [
            (["godot", "--headless", "--path", str(game), "--import"], "import.log"),
            (["godot", "--headless", "--path", str(game), "--export-pack", "Linux", str(out / "review.pck")], "export.log"),
        ]:
            with (out / name).open("w") as log:
                subprocess.run(command, env=env, stdout=log, stderr=subprocess.STDOUT, check=True, timeout=300)
            assert "SCRIPT ERROR" not in (out / name).read_text(), name
        (out / "probes.json").write_text(json.dumps(PROBES, indent=2) + "\n")
        print("NATIVE_REVIEW_PACK PASS", out / "review.pck", flush=True)


if __name__ == "__main__":
    main()
