"""What a release pack holds, by category (docs/CHECKPOINT-pack.md).
Reads a Godot .pck (Linux/Windows: format 2 or 3, also a pck embedded in an executable) or an Android .apk (the
project files are zip entries under assets/; the size is the stored, compressed size), maps every
.godot/imported file back to its source through the project's .import files, and prints MB and file count per
category (assets/v2/<dir>, music, data, ...), largest first.
Run: python3 tools/pack_report.py <pck|apk> [game dir] [--files N] [--json out.json]"""
import collections, glob, json, os, re, struct, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))


def pck_entries(path):
    f = open(path, "rb")
    base = 0
    if f.read(4) != b"GDPC":  # embedded: the pck size sits before the trailing magic
        f.seek(-12, 2)
        size = struct.unpack("<Q", f.read(8))[0]
        f.seek(-12 - size, 2)
        base = f.tell()
        assert f.read(4) == b"GDPC", "not a Godot pack"
    ver = struct.unpack("<I", f.read(4))[0]
    f.read(16)  # engine version, pack flags
    f.read(8)   # file base
    if ver >= 3:
        f.seek(base + struct.unpack("<Q", f.read(8))[0])
    else:
        f.read(64)
    out = []
    for _ in range(struct.unpack("<I", f.read(4))[0]):
        n = struct.unpack("<I", f.read(4))[0]
        p = f.read(n).rstrip(b"\0").decode()
        _, size = struct.unpack("<QQ", f.read(16))
        f.read(20)
        out.append((p[6:] if p.startswith("res://") else p, size))
    return out


def apk_entries(path):
    z = zipfile.ZipFile(path)
    out = []
    for i in z.infolist():
        if i.filename.startswith("assets/"):
            out.append((i.filename[7:], i.compress_size))
        else:
            out.append(("(apk) " + i.filename.split("/")[0], i.compress_size))
    return out


def category(src):
    parts = src.split("/")
    if src.startswith("(apk)"):
        return "apk: engine + libs" if "lib" in src or "classes" in src or ".so" in src else "apk: other"
    if parts[0] == "assets" and len(parts) > 2 and parts[1] == "v2":
        if parts[2] == "audio":
            return "v2/audio/music" if len(parts) > 3 and parts[3] == "music" else "v2/audio (effects, ambience)"
        return "v2/" + parts[2]
    if parts[0] == "assets":
        return "assets/models (v1)"
    if parts[0] == "data":
        return "data"
    if parts[0] == "ui":
        return "ui (loading stills, fonts)"
    if parts[0] == "addons":
        return "addons"
    return "code, scenes, other"


def main():
    argv = sys.argv[1:]
    args = [a for i, a in enumerate(argv) if not a.startswith("--") and not (i > 0 and argv[i - 1] in ("--json", "--files"))]
    pack = args[0]
    game = os.path.abspath(args[1] if len(args) > 1 else os.path.join(HERE, "..", "game"))
    nfiles = int(sys.argv[sys.argv.index("--files") + 1]) if "--files" in sys.argv else 0
    imp2src = {}
    for imp in glob.glob(os.path.join(game, "**", "*.import"), recursive=True):
        src = os.path.relpath(imp[:-7], game)
        for m in re.finditer(r'res://(\.godot/imported/[^"]+)', open(imp, errors="ignore").read()):
            imp2src[m.group(1)] = src
    ents = apk_entries(pack) if zipfile.is_zipfile(pack) else pck_entries(pack)
    tot, cnt, rows = collections.Counter(), collections.Counter(), []
    for p, s in ents:
        src = imp2src.get(p, p)
        c = category(src)
        tot[c] += s
        cnt[c] += 1
        rows.append((s, src))
    T = sum(tot.values())
    print("%9s %6s  %s" % ("MB", "files", "category"))
    for c, s in tot.most_common():
        print("%9.1f %6d  %s" % (s / 1e6, cnt[c], c))
    print("%9.1f %6d  total (file %.1f MB)" % (T / 1e6, sum(cnt.values()), os.path.getsize(pack) / 1e6))
    for s, src in sorted(rows)[::-1][:nfiles]:
        print("%9.2f  %s" % (s / 1e6, src))
    if "--json" in sys.argv:
        json.dump({c: [round(s / 1e6, 2), cnt[c]] for c, s in tot.items()}, open(sys.argv[sys.argv.index("--json") + 1], "w"), indent=1)


if __name__ == "__main__":
    main()
