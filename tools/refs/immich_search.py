#!/usr/bin/env python3
"""Search Bennett's local Immich library for reference photos (reference use only; never shipped).

Uses the Immich REST API on localhost:2283 with the key from ~/immich/.env (IMMICH_API_KEY). Two modes:
  smart:    CLIP text search ("waterfall with a curved suspension footbridge"), optionally inside a bbox
  metadata: by bbox / date only
Results are written as a contact sheet + index (path, lat, lon, taken) into --out, and optionally copies of the
originals (EXIF-rotated, max 2048 px) with --copy. Container paths (/data/... or /usr/src/app/upload/...) are mapped to the host
library root (--library, default ~/data_pool/immich).

Examples:
  python3 tools/refs/immich_search.py smart "Greenville city hall brick tower" --out /tmp/refs/city_hall --copy
  python3 tools/refs/immich_search.py smart "zoo giraffe" --bbox 34.845,-82.390,34.852,-82.380 --size 40
  python3 tools/refs/immich_search.py metadata --bbox 34.8440,-82.4020,34.8460,-82.3990 --size 200
"""
import argparse, json, os, sys, urllib.request

API = os.environ.get("IMMICH_URL", "http://localhost:2283/api")


def api_key() -> str:
    k = os.environ.get("IMMICH_API_KEY")
    if k:
        return k
    env = os.path.expanduser("~/immich/.env")
    for line in open(env):
        if line.startswith("IMMICH_API_KEY="):
            return line.split("=", 1)[1].strip()
    sys.exit("no IMMICH_API_KEY in env or ~/immich/.env")


def call(path: str, body: dict | None = None):
    req = urllib.request.Request(API + path, headers={"x-api-key": api_key(), "Content-Type": "application/json", "Accept": "application/json"},
                                 data=json.dumps(body).encode() if body is not None else None, method="POST" if body is not None else "GET")
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r)


def host_path(container_path: str, library: str) -> str:
    if container_path.startswith("/data/"):
        return os.path.join(library, container_path.removeprefix("/data/"))
    marker = "/upload/"
    i = container_path.find(marker)
    return os.path.join(library, container_path[i + len(marker):]) if i >= 0 else container_path


def bbox_filter(b):
    if not b:
        return None
    s, w, n, e = [float(x) for x in b.split(",")]
    return (s, w, n, e)


def images(body, mode, box):
    """Filter geotags across pages, including older trips through the area."""
    if mode == "smart" or not box:
        yield from call(f"/search/{mode}", body)["assets"]["items"]
        return
    # A tiny park may only have one match in thousands of Greenville photos.
    # Read coordinates in bulk instead of fetching every asset separately.
    page = 1
    while page:
        result = call("/search/metadata", dict(body, size=1000, withExif=True, page=page))["assets"]
        yield from result["items"]
        next_page = int(result.get("nextPage") or 0)
        if next_page <= page:
            break
        page = next_page


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["smart", "metadata"])
    ap.add_argument("query", nargs="?", default="")
    ap.add_argument("--bbox", help="south,west,north,east")
    ap.add_argument("--size", type=int, default=24)
    ap.add_argument("--after", help="YYYY-MM-DD")
    ap.add_argument("--city", default="Greenville", help="Immich city tag filter; pass '' to disable")
    ap.add_argument("--out", required=True)
    ap.add_argument("--copy", action="store_true", help="copy originals (EXIF-rotated, <=2048 px) into --out")
    ap.add_argument("--library", default=os.path.expanduser("~/data_pool/immich"))
    ap.add_argument("--no-video", action="store_true", default=True)
    a = ap.parse_args()
    if a.mode == "smart" and not a.query:
        sys.exit("smart mode needs a query")

    body = {"size": min(a.size * 3, 1000) if a.bbox else a.size, "type": "IMAGE"}
    if a.city:
        body["city"] = a.city
    if a.after:
        body["takenAfter"] = a.after + "T00:00:00.000Z"
    if a.mode == "smart":
        body["query"] = a.query
    items = images(body, a.mode, a.bbox)

    bb = bbox_filter(a.bbox)
    rows = []
    for it in items:
        full = it if "exifInfo" in it else call(f"/assets/{it['id']}")
        ex = full.get("exifInfo") or {}
        lat, lon = ex.get("latitude"), ex.get("longitude")
        if bb and (lat is None or lon is None or not (bb[0] <= lat <= bb[2] and bb[1] <= lon <= bb[3])):
            continue
        rows.append({"file": it["originalFileName"], "path": host_path(it["originalPath"], a.library), "lat": lat, "lon": lon,
                     "taken": (ex.get("dateTimeOriginal") or "")[:19], "id": it["id"]})
        if len(rows) >= a.size:
            break

    os.makedirs(a.out, exist_ok=True)
    with open(os.path.join(a.out, "index.tsv"), "w") as f:
        f.write("n\tfile\tlat\tlon\ttaken\tpath\n")
        for n, r in enumerate(rows):
            f.write(f"{n}\t{r['file']}\t{r['lat']}\t{r['lon']}\t{r['taken']}\t{r['path']}\n")

    try:
        from PIL import Image, ImageOps, ImageDraw
    except ImportError:
        print(f"{len(rows)} results; PIL missing so no sheet"); return
    W, H, cols = 320, 240, 6
    nrows = max(1, (len(rows) + cols - 1) // cols)
    sheet = Image.new("RGB", (cols * W, nrows * H), "black"); d = ImageDraw.Draw(sheet)
    for n, r in enumerate(rows):
        try:
            im = ImageOps.exif_transpose(Image.open(r["path"]))
        except Exception as e:
            print("skip", r["path"], e); continue
        if a.copy:
            c = im.copy(); c.thumbnail((2048, 2048)); c.save(os.path.join(a.out, f"{n:02d}_{os.path.splitext(r['file'])[0]}.jpg"), quality=88)
        im.thumbnail((W, H)); x, y = (n % cols) * W, (n // cols) * H
        sheet.paste(im, (x, y)); d.rectangle((x, y, x + 36, y + 14), fill="black"); d.text((x + 3, y + 1), str(n), fill="yellow")
    sheet.save(os.path.join(a.out, "sheet.jpg"), quality=82)
    print(f"{len(rows)} results -> {a.out}/sheet.jpg, index.tsv" + (", copies" if a.copy else ""))


if __name__ == "__main__":
    main()
