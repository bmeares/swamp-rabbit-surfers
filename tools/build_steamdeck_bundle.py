#!/usr/bin/env python3
"""Bundle the checked native x86-64 b10 export for Steam Deck, with diagnostic launchers."""
from pathlib import Path
import shutil,hashlib,tarfile
root=Path(__file__).resolve().parents[1];out=root/'build/b10-release/steamdeck';out.mkdir(parents=True,exist_ok=True)
stage=out/'swamp-rabbit-surfers-b10-steamdeck';stage.mkdir(exist_ok=True)
for name in ['swamp_rabbit_surfers.x86_64','swamp_rabbit_surfers.pck','libterrain.linux.release.x86_64.so']:
 shutil.copy2(root/'build/b10-release/linux'/name,stage/name)
for name in ['launch.sh','launch-safe.sh']:shutil.copy2(root/'tools/steamdeck'/name,stage/name)
(stage/'README.txt').write_text('''Steam Deck b10 (Godot 2.0.4), native Linux x86-64

Extract this entire archive. Keep the executable, PCK and terrain library together.
In Desktop Mode, open Konsole in this folder and run: ./launch-safe.sh
This diagnostic run uses Vulkan Mobile rendering and Low detail at 1280x800/60 FPS.
It does not clear saves. The quality override is for this process; it does not rewrite a saved quality choice.
Normal launch: ./launch.sh (uses the game's saved/default quality and renderer).

For Gaming Mode, add launch.sh as a Non-Steam Game. Do not force Proton for this native Linux package.
The Deck controller can use Steam Input; this package does not claim a tested controller layout.
Logs: ~/.local/state/swamp-rabbit-surfers/deck-*.log (or XDG_STATE_HOME/swamp-rabbit-surfers).
If loading stalls, send the last 100 lines of the newest log and say whether normal or safe launch was used.
The log includes renderer, frame-time/hitch telemetry and terrain-library dependency diagnostics.

This package reuses the verified b10 Linux executable and assets. Steam Deck GPU/runtime testing has not occurred.
The loading stall reported on Deck remains unconfirmed until device logs are available.
Existing full-world forced headless shutdown allocator aborts are documented in the b10 checkpoint.
''')
files=sorted(p for p in stage.iterdir() if p.is_file())
(stage/'SHA256SUMS').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in files))
archive=out/'swamp_rabbit_surfers_b10-steamdeck-x86_64.tar.gz'
with tarfile.open(archive,'w:gz') as tar:tar.add(stage,arcname=stage.name)
with tarfile.open(archive) as tar:
 for name in ['swamp_rabbit_surfers.x86_64','swamp_rabbit_surfers.pck','libterrain.linux.release.x86_64.so']:
  data=tar.extractfile(stage.name+'/'+name).read()
  assert hashlib.sha256(data).digest()==hashlib.sha256((root/'build/b10-release/linux'/name).read_bytes()).digest()
(out/'SHA256SUMS').write_text(hashlib.sha256(archive.read_bytes()).hexdigest()+'  '+archive.name+'\n')
release_sums=root/'build/b10-release/SHA256SUMS'
relative='steamdeck/'+archive.name
lines=[line for line in release_sums.read_text().splitlines() if not line.endswith('  '+relative)] if release_sums.exists() else []
release_sums.write_text('\n'.join(lines+[hashlib.sha256(archive.read_bytes()).hexdigest()+'  '+relative])+'\n')
shutil.rmtree(stage) # Keep the shipping archive; avoid duplicating the entire asset pack.
print('STEAMDECK_BUNDLE PASS unchanged b10 native assets, launchers, README and checksums:',archive)
