#!/usr/bin/env python3
"""Install an app icon candidate in one step.

Usage: python3 tools/apply_app_icon.py build/b40/art/icons/rabbit [--dry-run]

The candidate directory holds app_1024.png (opaque, 1024x1024), foreground_432.png (RGBA, transparent padding),
background_432.png (opaque) and monochrome_432.png (RGBA white silhouette). They become game/icon.png
(project config/icon: Linux/macOS/Windows exports and the Android 192 legacy icon) and game/icon_{fg,bg,mono}_432.png
(export_presets.cfg launcher_icons/adaptive_*). The next `godot --import` (build_release.py runs one) reimports them.
The icon is an installer-level asset: it reaches players only with new installers (build_small_launchers.py copies
game/icon.png into every launcher), not through a content update.
"""
import argparse, shutil, sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
GAME = ROOT / 'game'
# candidate name -> (game file, size, needs alpha)
FILES = {'app_1024.png': ('icon.png', 1024, False), 'foreground_432.png': ('icon_fg_432.png', 432, True),
         'background_432.png': ('icon_bg_432.png', 432, False), 'monochrome_432.png': ('icon_mono_432.png', 432, True)}

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('candidate', type=Path)
    ap.add_argument('--dry-run', action='store_true')
    a = ap.parse_args()
    src = a.candidate if a.candidate.is_absolute() else Path.cwd() / a.candidate
    problems = []
    for name, (dest, size, alpha) in FILES.items():
        p = src / name
        if not p.exists():
            problems.append(f'missing {p}'); continue
        with Image.open(p) as im:
            if im.format != 'PNG': problems.append(f'{name}: not a PNG')
            if im.size != (size, size): problems.append(f'{name}: {im.size}, expected {size}x{size}')
            has_alpha = im.mode in ('RGBA', 'LA') or 'transparency' in im.info
            if alpha and not has_alpha: problems.append(f'{name}: needs an alpha channel (adaptive layer)')
            if alpha and has_alpha and im.convert('RGBA').getchannel('A').getextrema()[0] == 255:
                problems.append(f'{name}: alpha is fully opaque (adaptive layers need transparent padding)')
    presets = (GAME / 'export_presets.cfg').read_text()
    for dest in ('icon_fg_432.png', 'icon_bg_432.png', 'icon_mono_432.png'):
        if f'"res://{dest}"' not in presets: problems.append(f'export_presets.cfg no longer names res://{dest}')
    if 'config/icon="res://icon.png"' not in (GAME / 'project.godot').read_text():
        problems.append('project.godot config/icon is not res://icon.png')
    if problems:
        print('APPLY_ICON FAIL\n  ' + '\n  '.join(problems)); sys.exit(1)
    for name, (dest, size, alpha) in FILES.items():
        target = GAME / dest
        print(f'{src / name} -> {target}')
        if a.dry_run: continue
        with Image.open(src / name) as im:
            # icon.png and the background stay opaque RGB (as before); the layers keep RGBA.
            im.convert('RGBA' if alpha else 'RGB').save(target, optimize=True)
    print('APPLY_ICON', 'DRY RUN OK' if a.dry_run else 'OK', '- run godot --headless --path game --import (build_release.py does)')

if __name__ == '__main__':
    main()
