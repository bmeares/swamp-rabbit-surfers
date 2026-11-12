extends "res://../tools/render_b93_cup_city.gd"
# b93 root-cause probe: what the race lease does with the city's tree batches beside a rooftop run.
# Lists every MultiMesh batch within 70 m of the first roof run's middle with the lease's own decision inputs.
#   python3 tools/render_b93_cup_ui.py tools/probe_b93_lease_trees.gd <out> --display=:250 -- --course=downtown
func run():
 if DisplayServer.get_name()=="headless":quit(64);return
 var course:="downtown"
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):shots=arg.trim_prefix("--out=")
  if arg.begins_with("--course="):course=arg.trim_prefix("--course=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames();host.begin_party()
 check(await host.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"boot")
 if host.menus.title_ui:host.menus.hide_title()
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 party=host.competitive_party()
 if not await stage(course,1):quit(1);return
 party.state.phase="playing";party.state.elapsed=30.0;party._prepare();freeze()
 var game: RefCounted=party._game_module();var world: Node=host.get_node("World")
 var run: Dictionary=game.skill_cuts[0]
 var middle: Vector3=game.at_distance(float(run.start)+float(run.span)*.45);var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<12000:
  world.terrain.stream(Vector2(middle.x,middle.z));world.stream([Vector2(middle.x,middle.z)],2);await frames(3)
  if Time.get_ticks_msec()-began>1500 and world.ring_progress(Vector2(middle.x,middle.z),100,true)>.999:break
 await frames(20)
 var lease: Node=game._venue.lease;var track: Node3D=game._venue.track
 print("PROBE lease stats ",lease.stats," visuals=",lease.visuals.size()," world=",lease.world.get_path()," track.bounds=",track.bounds," hrange=",lease._height_range," middle=",middle)
 var rows:=0
 for node in root.find_children("*","MultiMeshInstance3D",true,false):
  var mm: MultiMesh=node.multimesh
  if mm==null or mm.mesh==null:continue
  var c: Variant=node.get_meta("center",null)
  var box: AABB=node.global_transform*mm.get_aabb()
  var near:=box.grow(70).has_point(middle) if not c is Vector3 else Vector2(c.x-middle.x,c.z-middle.z).length()<160
  if not near:continue
  var path:=str(node.get_meta("path",""))
  rows+=1
  var stride:=12+(4 if mm.use_colors else 0)+(4 if mm.use_custom_data else 0)
  var buffer:=mm.buffer;var hits:=0;var close:=0
  var bounds:=mm.mesh.get_aabb()
  for i in mm.instance_count:
   if buffer.size()<(i+1)*stride:break
   var o:=i*stride;var p: Vector3=node.global_transform*Vector3(buffer[o+3],buffer[o+7],buffer[o+11])
   var hit: Dictionary=track.nearest(Vector2(p.x,p.z))
   if not hit.is_empty() and float(hit.distance)<16.0:close+=1
  hits=int(lease.filtered_buffer(buffer,mm.instance_count,stride,bounds,node.global_transform).hidden)
  print("PROBE mm ",node.get_path()," under_world=",lease.world.is_ancestor_of(node)," vis=",node.visible," tree_vis=",node.is_visible_in_tree()," n=",mm.instance_count," buf=",buffer.size()," stride=",stride,
   " aabb=",mm.get_aabb()," custom=",mm.custom_aabb," mesh_aabb=",bounds," coarse=",lease._coarse_candidate(box)," leased=",node.has_meta(lease.VISUAL_KEY)," in_visuals=",lease.visuals.has(node.get_instance_id()),
   " within16m=",close," filter_would_hide=",hits," range=",[node.visibility_range_begin,node.visibility_range_end]," path=",path)
 for node in root.find_children("*","MeshInstance3D",true,false):
  if node.mesh==null:continue
  var mb: AABB=node.global_transform*node.mesh.get_aabb()
  if not mb.grow(40).has_point(middle):continue
  var nm:=str(node.get_path()).to_lower()
  if mb.size.y>6.0 or "tree" in nm or "nature" in nm or "canopy" in nm or "forest" in nm:
   print("PROBE mesh ",node.get_path()," vis=",node.is_visible_in_tree()," box=",mb," leased=",node.get_meta(lease.VISUAL_KEY,{}).get("kind","")," surfaces=",node.mesh.get_surface_count()," src=",node.get_meta("src",""))
 print("PROBE rows=",rows)
 quit(0)
