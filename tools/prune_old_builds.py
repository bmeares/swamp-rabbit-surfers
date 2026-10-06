#!/usr/bin/env python3
"""After successful checks, retain the newest two local generations per artifact family.
QA/source assets are preserved. Failed native releases can be excluded from rollback.
"""
from pathlib import Path
import re,shutil,argparse
root=Path(__file__).resolve().parents[1]/'build'
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--keep',type=int,default=2)
parser.add_argument('--failed-release',type=int,action='append',default=[])
args=parser.parse_args()
if args.keep<1:parser.error('keep must be at least 1')
folders=[]
for p in root.iterdir():
 match=re.fullmatch(r'b(\d+)-(release|web-godot)',p.name)
 if match:folders.append((int(match[1]),match[2],p))
retained={}
for family in ['release','web-godot']:
 versions=sorted({n for n,kind,p in folders if kind==family and not (family=='release' and n in args.failed_release)},reverse=True)
 retained[family]=set(versions[:args.keep])
for version,family,p in folders:
 if version in retained[family]:continue
 print('Remove obsolete or failed local build:',p)
 if p.is_symlink():p.unlink()
 elif p.is_dir():shutil.rmtree(p)
print('Retained:',{family:sorted(versions) for family,versions in retained.items()})
