"""Build Ty Houck and Calin Owens on the existing b40 character kit and Codex NPC rig.

CPU-only asset authoring; never rebuilds the shared library. Reference evidence and
invented-for-game choices are recorded in assets-src/npc/trail_people/README.md.
  blender -b --factory-startup -P blender/characters/build_trail_people.py -- --write [--out DIR]
"""
from pathlib import Path
import sys,json,math,hashlib,bpy,bmesh
from mathutils import Vector
HERE=Path(__file__).resolve().parent;ROOT=HERE.parent.parent
sys.path.insert(0,str(HERE))
import kit_parts as K
import kit_anims
from kit_geo import Paint,CH_NONE,disk,strip,box,hexcol
SOURCE=ROOT/'game/assets/v2/npc/average_male.glb'
OUT=ROOT/'game/assets/characters/npc'
if '--out' in sys.argv:OUT=Path(sys.argv[sys.argv.index('--out')+1])
PEOPLE={
 'ty_houck_male':{'person':'Ty Houck','hair':'curls','face':'oval','outfit':'casual','shirt':'#586080','pants':'#737368','shorts':True,'skin':'#E7B7A0','hair_colour':'#51483F','idle':'idle_tour'},
 'calin_owens_male':{'person':'Calin Owens','hair':'swept','face':'angular','outfit':'uniform','shirt':'#92A48C','pants':'#405672','shorts':False,'skin':'#E7BFA6','hair_colour':'#4B382B','idle':'idle_listen'},
}
def material():
 m=bpy.data.materials.new('kit');m.use_nodes=True
 nt=m.node_tree;bsdf=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
 vc=nt.nodes.new('ShaderNodeVertexColor');vc.layer_name='Col';nt.links.new(vc.outputs[0],bsdf.inputs['Base Color']);bsdf.inputs['Roughness'].default_value=.82
 return m

def object_for(part,arm,mat):
 mesh=bpy.data.meshes.new(part.name);part.bm.to_mesh(mesh);part.bm.free()
 if mesh.color_attributes.get('Col'):
  mesh.color_attributes.active_color=mesh.color_attributes['Col'];mesh.color_attributes.render_color_index=mesh.color_attributes.find('Col')
 ob=bpy.data.objects.new(part.name,mesh);bpy.context.scene.collection.objects.link(ob);mesh.materials.append(mat)
 for name in part.groups:ob.vertex_groups.new(name=name)
 ob.parent=arm;modifier=ob.modifiers.new('Armature','ARMATURE');modifier.object=arm
 return ob

def front_at(rig,z):
 rings=K.torso_rings(rig,.006)
 for a,b in zip(rings,rings[1:]):
  if a['p'].z<=z<=b['p'].z:
   t=(z-a['p'].z)/(b['p'].z-a['p'].z)
   return a['p'].y*(1-t)+b['p'].y*t+a['ry']*(1-t)+b['ry']*t+.006
 return .12

def crest(part,rig,lod):
 """Original green trail-rabbit shirt graphic, modeled rather than sampled from video."""
 sc=rig.scale;z=K.torso_rings(rig,.006)[4]['p'].z-.035*sc
 y=front_at(rig,z)+.004;center=Vector((0,y,z));normal=Vector((0,1,0));up=Vector((0,0,1));w={'spine':1.0};green=Paint('#42BA66')
 count=24 if lod==0 else 12;r=.092*sc;thickness=.006*sc
 for i in range(count):
  a=i*math.tau/count;b=(i+1)*math.tau/count
  vertices=[part.vert(center+Vector((math.sin(t)*rad,.001,math.cos(t)*rad)),w) for t,rad in [(a,r),(b,r),(b,r-thickness),(a,r-thickness)]]
  part.face(vertices,green,smooth=False)
 disk(part,center+Vector((0,.002,-.009*sc)),normal,up,.105*sc,.052*sc,12 if lod==0 else 6,green,w)
 disk(part,center+Vector((-.027*sc,.003,.023*sc)),normal,up,.037*sc,.041*sc,8 if lod==0 else 5,green,w)
 for x in [-.037,-.017]:disk(part,center+Vector((x*sc,.003,.056*sc)),normal,up,.015*sc,.052*sc,6 if lod==0 else 4,green,w)
 disk(part,center+Vector((.053*sc,.004,.006*sc)),normal,up,.026*sc,.026*sc,6,green,w)
 # Running fore/hind feet, kept entirely inside the crest.
 for points in [[(-.015,-.016),(-.057,-.046)],[(.025,-.023),(.056,-.045)]]:
  strip(part,[center+Vector((x*sc,.004,zoff*sc)) for x,zoff in points],[normal,normal],.012*sc,.002,green,w)

def button_shirt(part,rig,lod):
 sc=rig.scale;neck=rig.neck0.z;bottom=rig.hips.z+.14*sc;top=neck-.045*sc;w={'spine':1.0}
 points=[Vector((0,front_at(rig,bottom+(top-bottom)*i/8)+.002,bottom+(top-bottom)*i/8)) for i in range(9)]
 strip(part,points,[Vector((0,1,0))]*len(points),.014*sc,.002,Paint('#78917B'),w)
 if lod==0:
  for i in range(5):
   z=bottom+.035*sc+i*.050*sc
   if z<top:disk(part,Vector((0,front_at(rig,z)+.004,z)),Vector((0,1,0)),Vector((0,0,1)),.009*sc,.009*sc,6,Paint('#3B463D'),w)
  # A simple stitched chest pocket, matching the collared field shirt in the reference.
  z=neck-.125*sc;y=front_at(rig,z)+.003
  corners=[Vector((x*sc,y,z+dz*sc)) for x,dz in [(.053,.02),(.112,.02),(.112,-.045),(.053,-.045),(.053,.02)]]
  strip(part,corners,[Vector((0,1,0))]*len(corners),.0025*sc,.001,Paint('#6B836F'),w)

def hair_for(rig,spec,lod):
 part=K.hair(rig,spec['hair'],lod)
 if spec['person']=='Ty Houck':
  threshold=rig.hc.z+rig.hr*.5
  for v in part.bm.verts:
   if v.co.z>threshold:v.co.z=threshold+(v.co.z-threshold)*.65
  # Salt-and-pepper temples are authored swatches, not a global gray tint.
  for i,face in enumerate(part.bm.faces):
   p=face.calc_center_median()
   if (abs(p.x)>rig.hr*.72 and p.z<rig.hc.z+rig.hr*.5) or (i%19==0 and p.z>rig.hc.z+rig.hr*.65):
    for loop in face.loops:
     loop[part.col]=hexcol('#8E8881');loop[part.uv].uv.x=.01
 return part

def outfit_for(rig,spec,lod):
 name=spec['outfit'];saved=K.OUTFITS[name]
 replacement=saved.copy();replacement.update(top='O:'+spec['shirt'],bottom=spec['pants'])
 if spec['shorts']:replacement['legs']='shorts'
 K.OUTFITS[name]=replacement
 try:part=K.outfit(rig,name,lod)
 finally:K.OUTFITS[name]=saved
 if spec['person']=='Ty Houck':crest(part,rig,lod)
 else:button_shirt(part,rig,lod)
 return part

def build(name,spec,lod):
 bpy.ops.wm.read_factory_settings(use_empty=True)
 bpy.ops.import_scene.gltf(filepath=str(SOURCE))
 arm=next(o for o in bpy.data.objects if o.type=='ARMATURE')
 for ob in list(bpy.data.objects):
  if ob!=arm:bpy.data.objects.remove(ob,do_unlink=True)
 for mesh in list(bpy.data.meshes):bpy.data.meshes.remove(mesh)
 rig=K.Rig(arm,'adult','male','average');kit_anims.add(arm,rig,'adult')
 for bone in arm.pose.bones:bone.location=(0,0,0);bone.rotation_quaternion=(1,0,0,0)
 mat=material();parts=[K.body(rig,lod),K.head(rig,spec['face'],lod),hair_for(rig,spec,lod),outfit_for(rig,spec,lod)]
 triangles={p.name:p.tris() for p in parts}
 for part in parts:object_for(part,arm,mat)
 OUT.mkdir(parents=True,exist_ok=True);path=OUT/(name+('_lod1' if lod else '')+'.glb')
 bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_animations=True,export_animation_mode='ACTIONS',export_skins=True,export_morph=False,export_apply=False,export_yup=True,export_texcoords=True,export_normals=True,export_extras=False,export_force_sampling=True,export_optimize_animation_size=True,export_materials='EXPORT',export_image_format='NONE')
 return rig,triangles

def main():
 if '--write' not in sys.argv:
  print('TRAIL_PEOPLE_PLAN',json.dumps({'write':False,'out':str(OUT),'people':list(PEOPLE),'note':'Pass --write to author the fourGLBs and twoJSON sidecars.'}))
  return
 for name,spec in PEOPLE.items():
  info={}
  for lod in [0,1]:rig,info[lod]=build(name,spec,lod)
  side={'kit':'b40-char','summary':'Named trail professional, original b40 procedural geometry and18-bone Codex NPC rig; same sharedkit.gdshader/tint/merge/portrait contracts.','person':spec['person'],'source_recipe':'blender/characters/build_trail_people.py','reference_notes':'assets-src/npc/trail_people/README.md','source_rig_sha256':hashlib.sha256(SOURCE.read_bytes()).hexdigest(),'face_variants':['face_'+spec['face']],'hair_variants':['hair_'+spec['hair']],'outfit_variants':['outfit_'+spec['outfit']],'prop_variants':[],'outfit_defaults':{spec['outfit']:spec['shirt']},'component_triangles':info[0],'component_triangles_lod1':info[1],'height_m':round(rig.hc.z+rig.hr*1.1,3),'head_centre_godot':[0,round(rig.hc.z,4),round(-rig.hc.y,4)],'head_radius':round(rig.hr,4),'skin_palette_srgb':[spec['skin']],'hair_palette_srgb':[spec['hair_colour']]}
  (OUT/(name+'.json')).write_text(json.dumps(side,indent=1)+'\n')
  print('TRAIL_PERSON_BUILT',name,'lod0',sum(info[0].values()),'lod1',sum(info[1].values()))

if __name__=="__main__":main()
