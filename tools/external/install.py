"""Swap an external asset in under one of OUR ids, so world_builder / wildlife.gd / traffic.gd load it with no code
change (they load by file name): copies <ext>.glb, <ext>_lod1.glb, the impostor JSON/PNGs and the atlas PNGs to
game/assets/v2/<category>/<our id>*, rewriting the glb image URIs and the impostor JSON to the new stem.
Dry run by default (prints what it would write); --apply writes (OVERWRITES our file of that id: back it up first).
  python3 tools/external/install.py foliage usn_maple_mature red_maple_mature [--apply]"""
import sys, json, struct, shutil
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
a = [x for x in sys.argv[1:] if not x.startswith('--')]; apply = '--apply' in sys.argv
cat, ext, ours = a
src, dst = ROOT / 'game/assets/v2/external' / cat, ROOT / 'game/assets/v2' / cat
def glb(p, q):
    b = p.read_bytes(); n = struct.unpack_from('<I', b, 12)[0]; doc = json.loads(b[20:20 + n]); rest = b[20 + n:]
    for im in doc.get('images', []):
        im['uri'] = im['uri'].replace(ext + '_', ours + '_', 1)
    for m in doc.get('materials', []): m['name'] = ours
    enc = json.dumps(doc, separators=(',', ':')).encode(); enc += b' ' * ((-len(enc)) % 4)
    out = struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(enc) + len(rest)) + struct.pack('<I4s', len(enc), b'JSON') + enc + rest
    print('write', q); apply and q.write_bytes(out)
for f in sorted(src.glob(ext + '*')):
    if f.suffix == '.import' or not (f.stem == ext or f.stem.startswith(ext + '_')):
        continue
    tok = f.stem[len(ext) + 1:].split('_')[0] if f.stem != ext else ''
    if tok and tok != 'lod1' and (src / (ext + '_' + tok + '.glb')).exists():
        continue  # a longer sibling id's file (usn_bush vs usn_bush_large)
    q = dst / f.name.replace(ext, ours, 1)
    if f.suffix == '.glb': glb(f, q)
    elif f.name.endswith('_impostor.json'):
        d = json.loads(f.read_text()); d['source_glb'] = str((dst / (ours + '.glb')).relative_to(ROOT))
        for t in d['textures'].values(): t['file'] = t['file'].replace(ext, ours, 1)
        print('write', q); apply and q.write_text(json.dumps(d, indent=2) + '\n')
    else:
        print('copy', f.name, '->', q); apply and shutil.copyfile(f, q)
print('applied' if apply else 'dry run (add --apply)')
