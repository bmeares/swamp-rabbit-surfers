#!/usr/bin/env python3
"""Resource-aware copy/literal patches, reconstructing the exact signed PCK/ZIP.
No native delta library is needed by the client. Unchanged compressed resources
are copied from the installed pack; only the new bytes and a bounded recipe travel.
"""
from pathlib import Path
import argparse,hashlib,json,mmap,struct,zipfile
MAX_LITERAL=64*1024*1024

def sha(path):
 with Path(path).open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()

def spans(path):
 """Resource payload extents; headers/directories are literals in the new pack."""
 path=Path(path)
 if path.suffix=='.zip':
  with zipfile.ZipFile(path) as archive,path.open('rb') as f:
   out=[]
   for info in archive.infolist():
    f.seek(info.header_offset);header=f.read(30)
    assert header[:4]==b'PK\x03\x04'
    names,extra=struct.unpack_from('<HH',header,26)
    out.append((info.header_offset+30+names+extra,info.compress_size))
   return sorted(out)
 with path.open('rb') as f:
  assert f.read(4)==b'GDPC','Expected standalone Godot pack'
  version=struct.unpack('<I',f.read(4))[0];f.read(16)
  base=struct.unpack('<Q',f.read(8))[0]
  if version>=3:f.seek(struct.unpack('<Q',f.read(8))[0])
  else:f.read(64)
  out=[]
  for _ in range(struct.unpack('<I',f.read(4))[0]):
   n=struct.unpack('<I',f.read(4))[0];f.read(n)
   offset,size=struct.unpack('<QQ',f.read(16));f.read(20)
   if size:out.append((base+offset,size))
  return sorted(out)

def build(base,target,destination):
 base,target,destination=map(Path,(base,target,destination))
 with base.open('rb') as bf,target.open('rb') as tf,mmap.mmap(bf.fileno(),0,access=mmap.ACCESS_READ) as old,mmap.mmap(tf.fileno(),0,access=mmap.ACCESS_READ) as new:
  index={}
  for offset,size in spans(base):
   assert 0<=offset<=len(old)-size
   index[(size,hashlib.sha256(old[offset:offset+size]).digest())]=offset
  ops=[];literal=bytearray();cursor=0
  def data(a,b):
   if a==b:return
   if len(literal)+b-a>MAX_LITERAL:raise ValueError('Changed payload exceeds patch budget')
   offset=len(literal);literal.extend(new[a:b])
   if ops and ops[-1][0]==1 and ops[-1][1]+ops[-1][2]==offset:ops[-1][2]+=b-a
   else:ops.append([1,offset,b-a])
  for offset,size in spans(target):
   assert cursor<=offset<=len(new)-size
   data(cursor,offset)
   match=index.get((size,hashlib.sha256(new[offset:offset+size]).digest()))
   if match is None:data(offset,offset+size)
   elif ops and ops[-1][0]==0 and ops[-1][1]+ops[-1][2]==match:ops[-1][2]+=size
   else:ops.append([0,match,size])
   cursor=offset+size
  data(cursor,len(new))
  recipe={'format':1,'base_sha256':sha(base),'base_bytes':len(old),'target_sha256':sha(target),'target_bytes':len(new),'data_bytes':len(literal),'ops':ops}
  assert len(ops)<=100000
  # Independently reconstruct/hash before a patch can be published.
  result=hashlib.sha256();written=0
  for kind,offset,size in ops:
   source=old if kind==0 else literal
   for at in range(offset,offset+size,1048576):result.update(source[at:min(at+1048576,offset+size)])
   written+=size
  assert written==len(new) and result.hexdigest()==recipe['target_sha256']
  with zipfile.ZipFile(destination,'w',zipfile.ZIP_DEFLATED,compresslevel=9) as z:
   z.writestr('recipe.json',json.dumps(recipe,separators=(',',':')))
   z.writestr('data.bin',literal)
 return {'format':'srs-copy-v1','base_sha256':recipe['base_sha256'],'base_bytes':recipe['base_bytes'],'sha256':sha(destination),'bytes':destination.stat().st_size,'literal_bytes':len(literal),'operations':len(ops)}
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('base');p.add_argument('target');p.add_argument('output');a=p.parse_args()
 print(json.dumps(build(a.base,a.target,a.output),indent=2))
