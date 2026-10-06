# Static ground geometry and Ultra tree placements for offline menu renders.
extends SceneTree
func _initialize():call_deferred("run")
func run():
 var w: Node3D=load("res://world/world_builder.gd").new()
 w.force_quality="Ultra"
 root.add_child(w)
 await process_frame
 load("res://../tools/bake_native_scenery.gd").bake(w)
 var trees:=[]
 for species in w.nature:
  if not (species.ends_with("mature") or species.ends_with("medium") or species.ends_with("young")):continue
  for xf: Transform3D in w.nature[species]:
   trees.append({"species":species,"p":[xf.origin.x,xf.origin.y,xf.origin.z],"scale":xf.basis.get_scale().x,"yaw":xf.basis.get_euler().y})
 FileAccess.open("res://../build/b7-qa/render_trees.json",FileAccess.WRITE).store_string(JSON.stringify(trees))
 for pose in [{"name":"falls","at":Vector2(-30,55)},{"name":"unity","at":Vector2(-1060,-710)},{"name":"mchan","at":Vector2(-292,911)}]:
  w.stream([pose.at],-1)
  var scenery:=Node3D.new()
  root.add_child(scenery)
  for key in w.tiles:
   if (Vector2(key)*256+Vector2.ONE*128).distance_to(pose.at)>420:continue
   for source in w.tiles[key].find_children("*","MeshInstance3D",true,false):
    if not ("street" in str(source.name) or "trail" in str(source.name) or "river" in str(source.name)):continue
    var mesh:=ArrayMesh.new()
    for si in source.mesh.get_surface_count():
     var arrays: Array=source.mesh.surface_get_arrays(si)
     var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
     var colors:=PackedColorArray()
     var old_colors=arrays[Mesh.ARRAY_COLOR]
     for i in vertices.size():
      var color:=Color("707174")
      if "street" in str(source.name) and old_colors!=null:
       var mode:=roundi(old_colors[i].r*255)
       if mode==3:color=Color("c2bfb1")
       elif mode==5:color=Color("9e9e96")
       elif mode in [2,6]:color=Color("994f36")
       elif mode==1:color=Color("e0dece")
       else:color=Color("606363")
      elif "river" in str(source.name):color=Color("487e78")
      elif "trail" in str(source.name):
       var p: Vector3=source.global_transform*vertices[i]
       color=Color("b5b7ad") if p.distance_to(Vector3(0,0,95))<240 else Color("626566")
      colors.append(color)
     arrays[Mesh.ARRAY_COLOR]=colors
     mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
     var material:=StandardMaterial3D.new();material.vertex_color_use_as_albedo=true;material.roughness=.93
     mesh.surface_set_material(si,material)
    var item:=MeshInstance3D.new();item.name=source.name;item.mesh=mesh;item.transform=source.global_transform;scenery.add_child(item)
  var doc:=GLTFDocument.new();var state:=GLTFState.new()
  var err:=doc.append_from_scene(scenery,state)
  if err==OK:err=doc.write_to_filesystem(state,"res://../build/b7-qa/%s_ground.glb" % pose.name)
  print("B7_RENDER_SCENE ",pose.name," error=",err)
  scenery.free()
 quit()
