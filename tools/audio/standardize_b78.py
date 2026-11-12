#!/usr/bin/env python3
"""Standardize runtime OGG assets without flattening the intentional soundscape mix.
Run: python tools/audio/standardize_b78.py --write [--workers 8]
All Vorbis/48 kHz, nominal 64 kbps per channel. Existing mono/stereo imaging is
preserved. Supplied Ben Lord and Steve Eager music recordings change loudness, using
one constant gain to -18 LUFS; no time stretch, dynamic compression, or EQ.
A source backup stays under build/, and a measured hash audit stays in docs/.
"""
import argparse,concurrent.futures,hashlib,json,math,os,re,shutil,subprocess,sys,tempfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import srs_write_gate
ROOT=Path(__file__).resolve().parents[2]
ASSETS=ROOT/'game/assets'
BACKUP=ROOT/'build/b78-audio-source'
AUDIT=ROOT/'docs/audio-b78-profile.json'
SOURCES={
 'game/assets/v3/audio/missions/gymnopedie.ogg':ROOT/'assets-src/audio/Gymnopede_Loop.mp3',
 'game/assets/v3/audio/missions/liebestraume.ogg':ROOT/'assets-src/audio/Liebestraume_Looped.wav',
 'game/assets/v3/audio/greenville.ogg':ROOT/'assets-src/audio/greenville.mp3'}

def run(args):
 return subprocess.run(args,capture_output=True,text=True,check=True)
def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def probe(path):
 data=json.loads(run(['ffprobe','-v','error','-select_streams','a:0','-show_entries','stream=codec_name,sample_rate,channels,bit_rate,duration:stream_tags:format=duration','-of','json',str(path)]).stdout)
 info=data['streams'][0]
 return dict(codec=info['codec_name'],sample_rate=int(info['sample_rate']),channels=int(info['channels']),nominal_bitrate=int(info.get('bit_rate',0)),duration=float(data['format']['duration']),profile=next((v for k,v in info.get('tags',{}).items() if k.lower()=='srs_audio_profile'),''))
def measure(path):
 info=run(['ffmpeg','-hide_banner','-nostats','-i',str(path),'-af','ebur128=peak=true','-f','null','-']).stderr
 lu=re.findall(r'I:\s+([-\d.]+) LUFS',info)[-1]
 tp=re.findall(r'Peak:\s+([-\d.]+) dBFS',info)[-1]
 return dict(lufs=float(lu),true_peak_dbfs=float(tp))
def one(path,prior):
 rel=path.relative_to(ROOT).as_posix();source=SOURCES.get(rel,path)
 old_probe=probe(path)
 # Idempotence matters: never repeatedly transcode a lossy asset.
 if old_probe['profile']=='b78' and rel not in SOURCES:
  before=prior.get(rel,{})
  after=measure(path)
  return rel,{**before,'sha256':digest(path),**old_probe,**after}
 saved=BACKUP/path.relative_to(ROOT)
 saved.parent.mkdir(parents=True,exist_ok=True)
 if not saved.exists():shutil.copy2(path,saved)
 if rel not in SOURCES:source=saved
 original=probe(source);levels=measure(source)
 channels=2 if rel in SOURCES else original['channels']
 assert channels in [1,2],(rel,channels)
 gain=-18-levels['lufs'] if rel in SOURCES else 0.0
 handle,name=tempfile.mkstemp(suffix='.ogg',dir=path.parent);os.close(handle);temp=Path(name)
 args=['ffmpeg','-v','error','-y','-i',str(source),'-map','0:a:0','-map_metadata','0','-ar','48000','-ac',str(channels),'-c:a','libvorbis','-b:a',str(channels*64000),'-metadata','SRS_AUDIO_PROFILE=b78']
 if gain:args+=['-af',f'volume={gain:.6f}dB']
 args+=[str(temp)]
 try:
  run(args)
  result_probe=probe(temp);result_levels=measure(temp)
  assert result_probe['sample_rate']==48000 and result_probe['codec']=='vorbis'
  assert result_probe['nominal_bitrate']==channels*64000,(rel,result_probe)
  assert abs(result_probe['duration']-original['duration'])<.04,(rel,result_probe,original)
  if rel in SOURCES:
   assert abs(result_levels['lufs']+18)<.3 and result_levels['true_peak_dbfs']<-2.5,(rel,result_levels)
  else:
   assert abs(result_levels['lufs']-levels['lufs'])<.6,(rel,levels,result_levels)
  temp.replace(path)
 finally:temp.unlink(missing_ok=True)
 entry={'source_sha256':digest(source),'source_sample_rate':original['sample_rate'],'source_nominal_bitrate':original['nominal_bitrate'],'source_lufs':levels['lufs'],'applied_gain_db':round(gain,6),'sha256':digest(path),**result_probe,**result_levels}
 if rel in SOURCES:entry['source']=source.relative_to(ROOT).as_posix()
 print('AUDIO_PROFILE',rel,result_probe['sample_rate'],channels,result_probe['nominal_bitrate'],'LUFS',result_levels['lufs'],flush=True)
 return rel,entry

def main():
 ap=argparse.ArgumentParser();ap.add_argument('--write',action='store_true');ap.add_argument('--workers',type=int,default=8);ap.add_argument('--check',action='store_true');args=ap.parse_args()
 files=sorted(ASSETS.rglob('*.ogg'))
 prior=json.loads(AUDIT.read_text()).get('files',{}) if AUDIT.exists() else {}
 if args.check:
  assert len(prior)==len(files),(len(prior),len(files))
  for path in files:
   rel=path.relative_to(ROOT).as_posix();info=probe(path)
   assert info['sample_rate']==48000 and info['codec']=='vorbis' and info['nominal_bitrate']==info['channels']*64000,(rel,info)
   assert prior[rel]['sha256']==digest(path),rel
  print('AUDIO_PROFILE_CHECK PASS',len(files),'files; 48 kHz Vorbis; 64 kbps mono / 128 kbps stereo; all hashes match')
  return
 srs_write_gate.require('all runtime OGG audio encoding, Ben music normalization and audit')
 with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
  entries=dict(pool.map(lambda path:one(path,prior),files))
 report={'profile':'b78','codec':'Vorbis','sample_rate':48000,'nominal_bitrate_per_channel':64000,'channels':'Preserve existing mono/stereo image; stereo for Ben recordings and new Party music','loudness':'Preserve existing ambience/SFX/music mix; Supplied Ben Lord and Steve Eager recordings normalized with a constant gain to -18 LUFS, no time stretch or dynamic compression','files':entries}
 AUDIT.write_text(json.dumps(report,indent=2,sort_keys=True)+'\n')
 mission_path=ASSETS/'v3/audio/missions/manifest.json';manifest=json.loads(mission_path.read_text())
 for name in ['gymnopedie','liebestraume']:
  entry=entries[f'game/assets/v3/audio/missions/{name}.ogg'];m=manifest[name]
  m.update(encoded_sha256=entry['sha256'],measured_integrated_lufs=entry['lufs'],measured_true_peak_dbfs=entry['true_peak_dbfs'],playback_trim_db=0.0,sample_rate=48000,codec='Vorbis',nominal_bitrate=128000,processing=f"48 kHz stereo Vorbis, nominal 128 kbps; constant {entry['applied_gain_db']:+.3f} dB gain from supplied source; original tempo and dynamics")
 mission_path.write_text(json.dumps(manifest,indent=2)+'\n')
 print('AUDIO_STANDARDIZED PASS',len(files),'files',flush=True)
if __name__=='__main__':main()
