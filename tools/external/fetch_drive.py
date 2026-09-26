"""Download a public Google Drive folder (Quaternius packs) recursively with plain HTTP (no API key).
usage: fetch_drive.py <folder_id> <dest_dir> [--only=glTF,Textures,License.txt] [--list]
Lists via drive.google.com/embeddedfolderview, downloads via drive.usercontent.google.com (confirm=t)."""
import re, sys, os, time, urllib.request, html
UA = {"User-Agent": "Mozilla/5.0"}
def get(url):
    for i in range(4):
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120).read()
        except Exception as e:
            print("retry", url, e, flush=True); time.sleep(2 + i * 3)
    raise SystemExit("failed " + url)
def ls(fid):
    page = get("https://drive.google.com/embeddedfolderview?id=" + fid).decode("utf8", "replace")
    out = []
    for m in re.finditer(r'href="https://drive.google.com/(drive/folders|file/d)/([A-Za-z0-9_-]+)[^"]*".*?flip-entry-title">([^<]*)<', page, re.S):
        out.append(("dir" if m.group(1) == "drive/folders" else "file", m.group(2), html.unescape(m.group(3))))
    return out
def walk(fid, dest, only, listing, depth=0):
    for kind, cid, name in ls(fid):
        if depth == 0 and only and name not in only:
            continue
        p = os.path.join(dest, name)
        if listing:
            print("  " * depth + ("[%s] " % kind) + name, cid)
        if kind == "dir":
            walk(cid, p, only, listing, depth + 1)
        elif not listing and not os.path.exists(p):
            os.makedirs(dest, exist_ok=True)
            data = get("https://drive.usercontent.google.com/download?id=%s&export=download&confirm=t" % cid)
            if data[:15].lower().startswith(b"<!doctype html"):
                print("HTML instead of file:", p); continue
            open(p, "wb").write(data)
            print("got", p, len(data), flush=True)
a = sys.argv[1:]
only = next((x.split("=", 1)[1].split(",") for x in a if x.startswith("--only=")), None)
walk(a[0], a[1], only, "--list" in a)
