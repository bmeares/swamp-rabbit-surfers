#!/usr/bin/env python3
"""Write Brotli and gzip versions of the Web files without holding three full packs in RAM."""

import gzip
import os
from pathlib import Path
import sys
import tempfile

import brotli


def compress(source: Path):
    # Do not truncate an older linked output or expose a half-written compressed file.
    with tempfile.TemporaryDirectory(dir=source.parent) as temporary:
        br = Path(temporary) / "data.br"
        gz = Path(temporary) / "data.gz"
        compressor = brotli.Compressor(quality=5, lgwin=24)
        with source.open("rb") as raw, br.open("wb") as brotli_file, gz.open("wb") as gzip_file:
            with gzip.GzipFile(filename="", mode="wb", fileobj=gzip_file, mtime=0) as archive:
                while chunk := raw.read(1024 * 1024):
                    brotli_file.write(compressor.process(chunk))
                    archive.write(chunk)
                brotli_file.write(compressor.finish())
        sizes = (source.stat().st_size, gz.stat().st_size, br.stat().st_size)
        os.replace(br, str(source) + ".br")
        os.replace(gz, str(source) + ".gz")
        return sizes


def main():
    directory = Path(sys.argv[1])
    totals = [0, 0, 0]
    print(f"{'file':34} {'raw':>10} {'gzip':>10} {'brotli':>10}")
    for name in sorted(sys.argv[2:] or os.listdir(directory)):
        source = directory / name
        if name.startswith("_") or source.suffix not in (".wasm", ".pck", ".js", ".html") or not source.is_file():
            continue
        sizes = compress(source)
        totals = [a + b for a, b in zip(totals, sizes)]
        print(f"{name:34}" + "".join(f" {n / 1e6:10.1f}" for n in sizes) + " MB")
    print(f"{'TOTAL':34}" + "".join(f" {n / 1e6:10.1f}" for n in totals) + " MB")


if __name__ == "__main__":
    main()
