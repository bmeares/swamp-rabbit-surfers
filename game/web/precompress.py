#!/usr/bin/env python3
"""Write brotli (.br) and gzip (.gz) copies of the big web files next to them and print a size table.
serve.py serves them with Content-Encoding; static hosts that compress on the fly (Netlify, Cloudflare Pages, GitHub Pages) do not need them."""
import brotli, gzip, os, sys
d = sys.argv[1]
rows = []
for f in sorted(sys.argv[2:] or os.listdir(d)):
    p = os.path.join(d, f)
    if not os.path.isfile(p) or f.endswith((".br", ".gz", ".py")) or f.startswith("_") :
        continue
    if not f.endswith((".wasm", ".pck", ".js", ".html")):
        continue
    raw = open(p, "rb").read()
    q = 5  # Keep full-world browser builds quick to publish; gzip is also generated for nginx.
    br = brotli.compress(raw, quality=q, lgwin=24)
    gz = gzip.compress(raw, 9)
    open(p + ".br", "wb").write(br)
    open(p + ".gz", "wb").write(gz)
    rows.append((f, len(raw), len(gz), len(br)))
tot = [sum(r[i] for r in rows) for i in (1, 2, 3)]
print("%-34s %10s %10s %10s" % ("file", "raw", "gzip", "brotli"))
for r in rows:
    print("%-34s %10.1f %10.1f %10.1f MB" % (r[0], r[1] / 1e6, r[2] / 1e6, r[3] / 1e6))
print("%-34s %10.1f %10.1f %10.1f MB" % ("TOTAL", tot[0] / 1e6, tot[1] / 1e6, tot[2] / 1e6))
