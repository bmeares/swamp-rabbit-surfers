#!/usr/bin/env python3
"""Build 4 size pass: Godot's Android export leaves every imported .ctex (GPU textures, 37.9 MB) and .scn (meshes, 110 MB) STORED
in the APK; ETC2 / ASTC data deflates to 29 % (.ctex 37.9 -> 10.8 MB) and the FastLZ'd .scn to 90 %.  This rewrites the APK with
those entries deflated (level 9), everything else as it was (libs stay stored and 16 KB aligned, resources.arsc 4-byte aligned),
drops the old signature and signs it again with apksigner (upload key from the same env as export_android_small.sh).
Usage: repack_apk.py in.apk out.apk        env: GODOT_ANDROID_KEYSTORE_RELEASE_PATH/_USER/_PASSWORD (never printed)"""
import os, struct, subprocess, sys, zipfile, glob
src, dst = sys.argv[1], sys.argv[2]
DEFLATE = (".ctex", ".scn")
tmp = dst + ".unsigned"
zin = zipfile.ZipFile(src)
with open(tmp, "wb") as f, zipfile.ZipFile(f, "w", allowZip64=True) as zout:
    for i in zin.infolist():
        if i.filename.startswith("META-INF/") and i.filename.endswith((".SF", ".RSA", ".DSA", ".EC", ".MF")):
            continue  # re-signed below
        data = zin.read(i.filename)
        zi = zipfile.ZipInfo(i.filename, date_time=(2026, 1, 1, 0, 0, 0))
        zi.external_attr = i.external_attr
        if i.compress_type == zipfile.ZIP_STORED and not i.filename.endswith(DEFLATE):
            zi.compress_type = zipfile.ZIP_STORED
            align = 16384 if i.filename.endswith(".so") else 4
            hdr = 30 + len(i.filename.encode()) + 4
            pad = (-(f.tell() + hdr)) % align
            zi.extra = struct.pack("<HH", 0xD935, pad) + b"\0" * pad
        else:
            zi.compress_type = zipfile.ZIP_DEFLATED
        zout.writestr(zi, data, compresslevel=9)
apksigner = sorted(glob.glob(os.path.expanduser("~/Android/Sdk/build-tools/*/apksigner")))[-1]
env = dict(os.environ)
subprocess.check_call([apksigner, "sign", "--ks", env["GODOT_ANDROID_KEYSTORE_RELEASE_PATH"], "--ks-key-alias", env["GODOT_ANDROID_KEYSTORE_RELEASE_USER"],
                       "--ks-pass", "env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD", "--alignment-preserved", "true", "--out", dst, tmp])
os.remove(tmp)
subprocess.check_call([apksigner, "verify", "--verbose", dst])
print(dst, os.path.getsize(dst))
