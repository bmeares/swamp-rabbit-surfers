#!/usr/bin/env python3
"""Verify b9 menu imports in a pack match the current staging import bytes."""
from pathlib import Path
import hashlib, re, sys, struct, zipfile
project=Path(sys.argv[1]);pack=Path(sys.argv[2])
expected={}
for name in ['falls','unity','liberty','main']:  # b40: the re-rendered stills
 sidecar=project/'ui/loading'/('b40_'+name+'.png.import')
 for resource in set(re.findall(r'res://(\.godot/imported/[^\"]+\.ctex)',sidecar.read_text())):
  expected[resource]=hashlib.md5((project/resource).read_bytes()).digest()
if pack.suffix=='.apk':
 with zipfile.ZipFile(pack) as archive:
  for resource,digest in expected.items():assert hashlib.md5(archive.read('assets/'+resource)).digest()==digest,resource
else:
 with pack.open('rb') as f:
  assert f.read(4)==b'GDPC'
  version=struct.unpack('<I',f.read(4))[0];f.read(24)
  if version>=3:f.seek(struct.unpack('<Q',f.read(8))[0])
  else:f.read(64)
  found=set()
  for _ in range(struct.unpack('<I',f.read(4))[0]):
   name=f.read(struct.unpack('<I',f.read(4))[0]).rstrip(b'\0').decode().removeprefix('res://')
   f.read(16);digest=f.read(16);f.read(4)
   if name in expected:assert expected[name]==digest,name;found.add(name)
  assert all(any(name.startswith('.godot/imported/b40_'+place+'.png-') for name in found) for place in ['falls','unity','liberty','main']),str(found)
print('B9_ART_PACK PASS current Falls/Unity/Liberty/Main St imports match',pack)
