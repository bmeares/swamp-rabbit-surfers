"""Append shared-rig water/glide animations without changing any delivered mesh or rest data."""
from pathlib import Path
import sys,json,math,tempfile,copy,struct,hashlib,fcntl,bpy
from mathutils import Vector,Quaternion
sys.path.insert(0,str(Path(__file__).resolve().parent));import pipeline as P
from geometry import segment_pose,solve_joint
from validate_assets import read_glb
from neighborhood_export import write_glb
CLIPS={'glide':48,'swim':40,'tread':64,'climb_out':64,'dive':36}
def animate(rig,clips):
 rest=rig.data.bones;scale=rest['hips'].head_local.z/.98;h0=rest['hips'].head_local.copy();lengths={n:b.length for n,b in rest.items()}
 for clip in clips:
  old=bpy.data.actions.get(clip)
  if old:bpy.data.actions.remove(old)
  duration=CLIPS[clip];act=bpy.data.actions.new(clip);act.use_fake_user=True;rig.animation_data_create();rig.animation_data.action=act
  for frame in sorted(set(range(1,duration+2,2))|{duration+1}):
   u=(frame-1)/duration;t=u*math.tau;smooth=u*u*(3-2*u)
   for bone in rig.pose.bones:bone.matrix_basis.identity()
   if clip=='glide':hips=Vector((0,.02,.59))*scale;lean=-.10+.018*math.sin(t)
   elif clip=='swim':hips=Vector((0,0,-.16+.008*math.sin(2*t)))*scale;lean=math.pi/2
   elif clip=='tread':hips=Vector((0,0,-.55+.025*math.sin(t)))*scale;lean=.10
   elif clip=='climb_out':hips=Vector((0,.55*smooth,-.55+1.53*smooth))*scale;lean=.5*math.sin(math.pi*u)
   else:hips=Vector((0,.95*smooth,.98-1.30*smooth+.12*math.sin(math.pi*u)))*scale;lean=math.pi/2*smooth
   R=Quaternion((1,0,0),-lean);base=hips+R@Vector((0,0,lengths['hips']));top=base+R@Vector((0,0,lengths['spine']));neckend=top+R@Vector((0,0,lengths['neck']));headvec=Vector((0,.75,.66)).normalized()*lengths['head'] if clip=='swim' else R@Vector((0,0,lengths['head']));segment_pose(rig,'hips',hips,base);segment_pose(rig,'spine',base,top);segment_pose(rig,'neck',top,neckend);segment_pose(rig,'head',neckend,neckend+headvec)
   for side,sign in [('L',1),('R',-1)]:
    phase=t+(0 if sign==1 else math.pi);hip=hips+R@(rest['thigh.'+side].head_local-h0);shoulder=top+R@(rest['upper_arm.'+side].head_local-rest['spine'].tail_local)
    if clip=='glide':ankle=hip+Vector((0,.38,-.48))*scale;wrist=Vector((sign*.31,.03,1.30+.013*math.sin(phase)))*scale
    elif clip=='swim':ankle=hip+Vector((0,-.80,.075*math.sin(phase)))*scale;wrist=shoulder+Vector((sign*.045,.38*math.cos(phase),.30*math.sin(phase)))*scale
    elif clip=='tread':ankle=hip+Vector((sign*(.08+.08*math.sin(phase)),.13*math.cos(phase),-.67))*scale;wrist=shoulder+Vector((sign*(.25+.06*math.sin(phase)),.16*math.cos(phase),-.14))*scale
    elif clip=='climb_out':
     ankle=hip+Vector((0,.22*(1-smooth),-.63-.23*smooth))*scale;wrist=shoulder+Vector((sign*.06,.28*(1-smooth),-.25-.21*smooth))*scale
    else:
     ankle=hip+R@Vector((0,0,-.82*scale));wrist=shoulder+R@Vector((sign*.04,.08,.45*smooth-.47*(1-smooth)))*scale
    l1=lengths['thigh.'+side];l2=lengths['shin.'+side]
    if (ankle-hip).length>l1+l2-.0001:ankle=hip+(ankle-hip).normalized()*(l1+l2-.0001)
    knee=solve_joint(hip,ankle,l1,l2,(0,0,-1) if clip=='swim' else (0,1,0));segment_pose(rig,'thigh.'+side,hip,knee);segment_pose(rig,'shin.'+side,knee,ankle)
    footdir=Vector((0,-.95,-.30)) if clip=='swim' else R@Vector((0,.95,-.30));footend=ankle+footdir.normalized()*lengths['foot.'+side];segment_pose(rig,'foot.'+side,ankle,footend);segment_pose(rig,'toe.'+side,footend,footend+footdir.normalized()*lengths['toe.'+side])
    l1=lengths['upper_arm.'+side];l2=lengths['forearm.'+side]
    if (wrist-shoulder).length>l1+l2-.0001:wrist=shoulder+(wrist-shoulder).normalized()*(l1+l2-.0001)
    elbow=solve_joint(shoulder,wrist,l1,l2,(sign,0,.25) if clip=='swim' else (0,-1,0));segment_pose(rig,'upper_arm.'+side,shoulder,elbow);segment_pose(rig,'forearm.'+side,elbow,wrist);handend=wrist+(wrist-elbow).normalized()*lengths['hand.'+side];segment_pose(rig,'hand.'+side,wrist,handend)
   for bone in rig.pose.bones:bone.keyframe_insert('location',frame=frame,group=bone.name);bone.keyframe_insert('rotation_quaternion',frame=frame,group=bone.name)

def main(spec):
 category,name=spec.split('/');path=P.OUT/category/(name+'.glb');source=P.SOURCE/category/(name+'.blend');original,oldbin=read_glb(path);oldsha=hashlib.sha256(path.read_bytes()).hexdigest();bpy.ops.wm.open_mainfile(filepath=str(source));bpy.context.preferences.filepaths.save_version=0;bpy.context.scene.render.fps=24;rig=next(o for o in bpy.context.scene.objects if o.type=='ARMATURE');clips=list(CLIPS) if category=='rider' else list(CLIPS)[1:];animate(rig,clips)
 rig.animation_data.action=None
 for bone in rig.pose.bones:bone.matrix_basis.identity()
 bpy.context.scene.frame_set(1);bpy.ops.wm.save_as_mainfile(filepath=str(source));bpy.ops.object.select_all(action='SELECT')
 with tempfile.TemporaryDirectory(prefix='water-clip-',dir=P.SOURCE) as temp:
  tmp=Path(temp);bpy.ops.export_scene.gltf(filepath=str(tmp/'clips.gltf'),export_format='GLTF_SEPARATE',use_selection=True,export_yup=True,export_apply=True,export_animations=True,export_animation_mode='ACTIONS',export_force_sampling=True,export_frame_range=False,export_anim_single_armature=True,export_skins=True,export_leaf_bone=False,export_keep_originals=True,export_extras=True);new=json.loads((tmp/'clips.gltf').read_text());nb=(tmp/new['buffers'][0]['uri']).read_bytes()
 d=copy.deepcopy(original);viewoff=len(d['bufferViews']);aoff=len(d['accessors']);offset=(len(oldbin)+3)//4*4;blob=oldbin+b'\0'*(offset-len(oldbin))+nb
 for v in new['bufferViews']:v=copy.deepcopy(v);v['byteOffset']=v.get('byteOffset',0)+offset;v['buffer']=0;d['bufferViews'].append(v)
 for a in new['accessors']:a=copy.deepcopy(a);a['bufferView']+=viewoff;d['accessors'].append(a)
 nodebyname={n.get('name'):i for i,n in enumerate(d['nodes'])};d['animations']=[a for a in d.get('animations',[]) if a['name'] not in clips]
 for animation in new['animations']:
  if animation['name'] not in clips:continue
  a=copy.deepcopy(animation)
  for s in a['samplers']:s['input']+=aoff;s['output']+=aoff
  for c in a['channels']:c['target']['node']=nodebyname[new['nodes'][c['target']['node']]['name']]
  d['animations'].append(a)
 assert set(clips)<={a['name'] for a in d['animations']};assert d['nodes']==original['nodes'] and d['meshes']==original['meshes'] and d['skins']==original['skins'];d.setdefault('extras',{})['life_animation_extensions']={c:{'loop':c not in ['climb_out','dive'],'fps':24,'root_motion':c in ['climb_out','dive']} for c in clips};write_glb(path,d,blob)
 with (P.SOURCE/'asset_manifest.json').open('r+') as f:
  fcntl.flock(f,fcntl.LOCK_EX);m=json.load(f);r=m[spec];r.update(sha256=hashlib.sha256(path.read_bytes()).hexdigest(),bytes=path.stat().st_size);r['metadata']['animations']=sorted({a['name'] for a in d['animations']});r['metadata']['life_animation_extensions']=d['extras']['life_animation_extensions'];r['metadata']['geometry_preserved_from_sha256']=oldsha;m[spec]=r;f.seek(0);json.dump(m,f,indent=2,sort_keys=True);f.write('\n');f.truncate()
 (P.EVIDENCE/f'codex-{name}.json').write_text(json.dumps(r,indent=2)+'\n');sidecar=P.OUT/category/(name+'.json')
 if sidecar.exists():info=json.loads(sidecar.read_text());info['animations']=r['metadata']['animations'];info['life_animation_extensions']=d['extras']['life_animation_extensions'];sidecar.write_text(json.dumps(info,indent=2)+'\n')
 report={'asset':spec,'old_sha256':oldsha,'new_sha256':r['sha256'],'preserved':['old BIN prefix','nodes/rest transforms','meshes','skins/inverse binds','materials','textures','existing clips'],'new_clips':clips,'old_bin_bytes':len(oldbin),'status':'PASS'};(P.EVIDENCE/f'codex-water-clips-{name}.json').write_text(json.dumps(report,indent=2)+'\n');print('WATER_CLIPS_APPENDED',spec,flush=True)
if __name__=='__main__':
 for spec in sys.argv[sys.argv.index('--')+1:]:main(spec)
