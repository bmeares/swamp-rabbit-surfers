#!/usr/bin/env python3
"""Export the native fixture with the release engine, on an isolated project copy."""
import argparse, json, os, re, shutil, subprocess, tempfile
from pathlib import Path
from pack_report import pck_entries

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('label')
parser.add_argument('--baseline', action='store_true')
parser.add_argument('--repack', type=Path, help='Frozen pack: replace diagnostics only, preserving game code/assets')
parser.add_argument('--current-main', action='store_true', help='Also replace main.gd when repacking (no world/cache changes)')
args = parser.parse_args()
assert re.fullmatch(r'[a-zA-Z0-9_-]+', args.label)
out = root / 'build/b65-review/packs' / args.label
out.mkdir(parents=True, exist_ok=True)
scratch = Path(tempfile.mkdtemp(prefix='perf-', dir='/mnt/data_pool/srs-scratch'))
try:
    script = (root / 'tools/profile_world_performance.gd').read_text()
    script = script.replace('extends SceneTree\n', 'extends Node\n')
    wrapper = '''signal process_frame
var root: Window:
    get: return get_tree().root
var current_scene: Node:
    set(value): get_tree().current_scene=value
    get: return get_tree().current_scene
func quit(code := 0): get_tree().quit(code)
func create_timer(seconds): return get_tree().create_timer(seconds)
func _ready():
    get_tree().process_frame.connect(func(): process_frame.emit())
    call_deferred("run")'''.replace('\n    ', '\n\t')
    script = script.replace('func _initialize(): call_deferred("run")', wrapper)
    if args.repack:
        replacements = {}
        for name, text in [('perf_fixture_live.gd', script), ('perf_telemetry_live.gd', (root / 'game/debug/perf_telemetry.gd').read_text())]:
            path = scratch / name
            path.write_text(text)
            replacements[name] = str(path)
        for name, target in [('performance.gd.remap', 'perf_fixture_live.gd'), ('debug/perf_telemetry.gd.remap', 'perf_telemetry_live.gd')]:
            path = scratch / name.replace('/', '_')
            path.write_text('[remap]\n\npath="res://' + target + '"\n')
            replacements[name] = str(path)
        if args.current_main:
            path = scratch / 'perf_main_live.gd'
            path.write_text((root / 'game/main.gd').read_text())
            replacements['perf_main_live.gd'] = str(path)
            remap = scratch / 'main.gd.remap'
            remap.write_text('[remap]\n\npath="res://perf_main_live.gd"\n')
            replacements['main.gd.remap'] = str(remap)
        spec = scratch / 'repack.json'
        spec.write_text(json.dumps({'base': str(args.repack.resolve()), 'output': str(out / 'profile.pck'), 'files': [n for n, _ in pck_entries(args.repack)], 'replacements': replacements}))
        env = dict(os.environ, XDG_DATA_HOME=str(scratch / 'xdg'))
        with (out / 'export.log').open('w') as log:
            subprocess.run(['godot', '--headless', '--path', str(root / 'game'), '--script', '../tools/repack_perf.gd', '--', str(spec)], env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
        shutil.copy2(root / 'build/b64-release/linux/swamp_rabbit_surfers.x86_64', out / 'profile')
        shutil.copy2(root / 'build/b64-release/linux/libterrain.linux.release.x86_64.so', out)
        print(out, flush=True)
        raise SystemExit(0)
    subprocess.run(['cp', '-a', '--reflink=auto', str(root / 'game'), str(scratch / 'game')], check=True)
    game = scratch / 'game'
    if args.baseline:
        for name in ['main.gd', 'world/world_builder.gd', 'world/env.gd', 'world/pipeline_warmup.gd', 'ui/display_prefs.gd', 'ui/menus.gd']:
            (game / name).write_bytes(subprocess.check_output(['git', 'show', 'HEAD:game/' + name], cwd=root))
    (game / 'performance.gd').write_text(script)
    (game / 'performance.tscn').write_text('[gd_scene load_steps=2 format=3]\n[ext_resource type="Script" path="res://performance.gd" id="1"]\n[node name="PerformanceFixture" type="Node"]\nscript = ExtResource("1")\n')
    project = game / 'project.godot'
    project.write_text(re.sub(r'^run/main_scene=.*$', 'run/main_scene="res://performance.tscn"', project.read_text(), flags=re.M))
    env = dict(os.environ, XDG_DATA_HOME=str(scratch / 'xdg'))
    templates = Path(env['XDG_DATA_HOME']) / 'godot/export_templates'
    templates.parent.mkdir(parents=True, exist_ok=True)
    templates.symlink_to(Path.home() / '.local/share/godot/export_templates')
    with (out / 'export.log').open('w') as log:
        subprocess.run(['godot', '--headless', '--path', str(game), '--import'], env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
        log.flush()
        if 'SCRIPT ERROR' in (out / 'export.log').read_text():
            raise RuntimeError('Script errors during performance pack import')
        subprocess.run(['godot', '--headless', '--path', str(game), '--export-pack', 'Linux', str(out / 'profile.pck')], env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
    shutil.copy2(root / 'build/b64-release/linux/swamp_rabbit_surfers.x86_64', out / 'profile')
    shutil.copy2(root / 'build/b64-release/linux/libterrain.linux.release.x86_64.so', out)
    print(out, flush=True)
finally:
    shutil.rmtree(scratch)
