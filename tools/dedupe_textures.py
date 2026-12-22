"""Byte-identical textures across the Codex kits import and ship once (docs/CHECKPOINT-pack.md).
Codex exported every module with its own copy of the kit atlas (58 houses/storefronts/mills share one normal map,
one emissive, one ORM ...): 626 duplicate pngs, 309 MB of the pack. This tool
  1. groups game/assets/v2/**/*.png (not external/, the staging pool that is not exported) by content hash, split
     by import class (normal map or not); the canonical file of a group is the one in the directory with the highest
     texture cap (landmarks 2048), then the directory with most members, then an *_atlas_* name, then the shortest path;
  2. points every glb's image uri at the canonical file (relative, e.g. ../buildings/x.png); the original uri stays
     in the image's extras.srs_uri, so a rerun recomputes from the originals (idempotent, and reversible: --restore);
  3. writes game/data/texture_alias.json {res://dup.png: res://canonical.png}: the code's derived-name loads
     (<glb>_emissive.png, impostor pngs, ...) resolve through TexAlias.of() (game/world/tex_alias.gd);
  4. marks each duplicate's .png.import importer="skip": Godot neither imports nor exports it.
A png that stops being a duplicate gets its .import deleted (the next --import makes it again; then run
tools/texture_imports.py). Run: python3 tools/dedupe_textures.py [--check|--restore], then
`godot --headless --path game --import`.  --check: exit 1 if anything would change."""
import glob, hashlib, json, os, re, struct, sys

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", "game"))
V2 = os.path.join(GAME, "assets", "v2")
ALIAS = os.path.join(GAME, "data", "texture_alias.json")
SKIP_DIRS = ("external", "pipeline", "sky", "vista")  # staging pool / probes / env-shader pngs: left alone
CAPS = {"landmarks": 2048}
SKIP_IMPORT = '[remap]\n\nimporter="skip"\n'
CHECK = "--check" in sys.argv
RESTORE = "--restore" in sys.argv
changes = []


def write_new(path, text):
    """A new file in its place: older build folders may share the old one through a hard link."""
    with open(path + ".tmp", "w") as f:
        f.write(text)
    os.replace(path + ".tmp", path)


def res(p):
    return "res://" + os.path.relpath(p, GAME).replace(os.sep, "/")


def is_skip(imp):
    return os.path.exists(imp) and 'importer="skip"' in open(imp).read()


def pngs():
    out = []
    for p in glob.glob(os.path.join(V2, "**", "*.png"), recursive=True):
        rel = os.path.relpath(p, V2).split(os.sep)
        if rel[0] in SKIP_DIRS:
            continue
        out.append(p)
    return sorted(out)


def klass(p):
    b = os.path.basename(p)[:-4]
    return "normal" if b.endswith("_normal") and not b.endswith("impostor_normal") else "color"


def pick(group):
    def key(p):
        d = os.path.relpath(p, V2).split(os.sep)[0]
        same = sum(1 for q in group if os.path.dirname(q) == os.path.dirname(p))
        return (-CAPS.get(d, 1024), -same, "_atlas" not in os.path.basename(p), len(p), p)
    return min(group, key=key)


def glb_rewrite(path, alias):
    b = open(path, "rb").read()
    if b[:4] != b"glTF":
        return
    n = struct.unpack_from("<I", b, 12)[0]
    doc = json.loads(b[20:20 + n])
    rest = b[20 + n:]
    dirty = False
    for im in doc.get("images", []):
        ex = im.get("extras", {})
        orig = ex.get("srs_uri", im.get("uri"))
        if not orig or orig.startswith("data:"):
            continue
        tgt_abs = os.path.normpath(os.path.join(os.path.dirname(path), orig))
        want = orig
        if not RESTORE and res(tgt_abs) in alias:
            can = os.path.join(GAME, alias[res(tgt_abs)][len("res://"):])
            want = os.path.relpath(can, os.path.dirname(path)).replace(os.sep, "/")
        if want != im.get("uri"):
            im["uri"] = want
            dirty = True
        if want != orig and ex.get("srs_uri") != orig:
            im.setdefault("extras", {})["srs_uri"] = orig
            dirty = True
        if want == orig and "srs_uri" in ex:
            del im["extras"]["srs_uri"]
            if not im["extras"]:
                del im["extras"]
            dirty = True
    if not dirty:
        return
    changes.append(path)
    if CHECK:
        return
    enc = json.dumps(doc, separators=(",", ":")).encode()
    enc += b" " * ((-len(enc)) % 4)
    out = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(enc) + len(rest)) + struct.pack("<I4s", len(enc), b"JSON") + enc + rest
    tmp = path + ".tmp"
    open(tmp, "wb").write(out)
    os.replace(tmp, path)


def main():
    groups = {}
    for p in pngs():
        h = hashlib.md5(open(p, "rb").read()).hexdigest()
        groups.setdefault((h, klass(p)), []).append(p)
    alias = {}
    if not RESTORE:
        for g in groups.values():
            if len(g) < 2:
                continue
            can = pick(g)
            for p in g:
                if p != can:
                    alias[res(p)] = res(can)
    # glbs first (nothing may point at a skipped png), then the import files
    for glb in sorted(glob.glob(os.path.join(V2, "**", "*.glb"), recursive=True)):
        if os.path.relpath(glb, V2).split(os.sep)[0] == "external":
            continue
        glb_rewrite(glb, alias)
    for p in pngs():
        imp = p + ".import"
        if res(p) in alias and not is_skip(imp):
            changes.append(imp)
            if not CHECK:
                write_new(imp, SKIP_IMPORT)
        elif res(p) not in alias and is_skip(imp):
            changes.append(imp)
            if not CHECK:
                os.remove(imp)  # re-imported with defaults; tools/texture_imports.py sets the caps
    old = json.load(open(ALIAS)) if os.path.exists(ALIAS) else {}
    if old != alias:
        changes.append(ALIAS)
        if not CHECK:
            if alias:
                write_new(ALIAS, json.dumps(dict(sorted(alias.items())), indent=0))
            elif os.path.exists(ALIAS):
                os.remove(ALIAS)
    print("duplicate pngs: %d in %d groups; changes: %d" % (len(alias), sum(1 for g in groups.values() if len(g) > 1), len(changes)))
    if CHECK and changes:
        for c in changes[:20]:
            print("  stale:", os.path.relpath(c, GAME))
        sys.exit(1)


if __name__ == "__main__":
    if "--check" not in __import__('sys').argv: import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), ".")); import srs_write_gate; srs_write_gate.require("glb texture uris + .import settings")  # b36: real data build only with --write (docs/TESTING.md)
    main()
