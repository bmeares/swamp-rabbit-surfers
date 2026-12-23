extends SceneTree
var PL: Script
const GEAR=preload("res://player/gear_visuals.gd")
var failures:=0
func _initialize(): call_deferred("run")
func frames(n:=4):
 for i in n: await process_frame
func ok(value: bool,label: String):
 print("B78_WARDROBE ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 PL=load("res://player/player.gd")
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var costumes: Array=GEAR.PARTY_ITEMS.filter(func(entry): return entry.slot=="costume")
 ok(costumes.size()==14,"fourteen distinctive costumes available without unlocks")
 var bad: Dictionary=PL.normalize({"gear":{"costume":"party_hat_duck","head":"party_costume_robot","back":"not-real"}})
 ok(not bad.has("gear"),"wrong-slot and unknown cosmetics rejected by appearance normalization")
 for build in ["male","female"]:
  for costume: Dictionary in costumes:
   var look: Dictionary=PL.normalize({"build":build,"outfit":costume.outfit,"gear":{"head":costume.hat,"costume":costume.id}})
   ok(GEAR.equipped(look,"head")==costume.hat and GEAR.equipped(look,"costume")==costume.id,"network-safe appearance retains "+build+" "+costume.name)
   for lod in [false,true]:
    var rider: Node3D=PL.wardrobe_rider(look,lod,true)
    root.add_child(rider); await frames(2)
    var mounts: Array=rider.find_children("Gear_*","BoneAttachment3D",true,false)
    ok(mounts.any(func(mount): return mount.get_meta("srs_gear","")=="costume") and mounts.any(func(mount): return mount.get_meta("srs_gear","")=="head"),"animated head/torso mounts "+build+" "+costume.name+" lod"+str(int(lod)))
    ok(rider.find_children("helmet_riding","MeshInstance3D",true,false).all(func(mesh): return not mesh.visible),"party hat takes visual priority over riding helmet")
    var before:=mounts.size()
    PL.apply_look(rider,look,true); await frames(2)
    ok(rider.find_children("Gear_*","BoneAttachment3D",true,false).size()==before,"reapplying look replaces cosmetics without stacking")
    var bounds:=AABB(); var have:=false
    for mesh: MeshInstance3D in rider.find_children("*","MeshInstance3D",true,false):
     if mesh.mesh==null or not mesh.is_visible_in_tree(): continue
     var a: AABB=(rider.global_transform.affine_inverse()*mesh.global_transform)*mesh.get_aabb()
     bounds=bounds.merge(a) if have else a; have=true
    ok(bounds.size.x<2.6 and bounds.size.y<3.2 and bounds.size.z<2.6,"costume remains within camera-safe silhouette")
    rider.free()
 var screen: Control=load("res://ui/wardrobe.gd").new(null,{},{"new_game":true,"party_mode":true})
 root.add_child(screen); await frames()
 ok(screen.dress_up and screen.costume_grid.get_child_count()==15,"new chooser opens on fourteen costume cards and My clothes")
 screen.set_value("costume","party_costume_duck"); screen.set_value("head","party_hat_topper")
 ok(screen.look.outfit=="rainshell" and GEAR.equipped(screen.look,"head")=="party_hat_topper","preset dresses rider while hat remains independently editable")
 for config in [[Vector2i(1280,800),1.0],[Vector2i(1280,800),1.32],[Vector2i(390,844),1.15],[Vector2i(844,390),1.15],[Vector2i(640,360),1.0]]:
  root.size=config[0]; root.content_scale_factor=config[1]
  screen.free(); screen=load("res://ui/wardrobe.gd").new(null,{},{"new_game":true,"party_mode":true}); root.add_child(screen); await frames()
  for page in 3:
   var dress: bool=page==0
   screen.select_tab(page); await frames(8)
   var area:=Rect2(Vector2.ZERO,root.get_visible_rect().size).grow(1)
   ok(area.encloses(screen.panel.get_global_rect()),"panel fits "+str(config)+" page="+str(page))
   ok(area.encloses(screen.footer.get_global_rect()),"actions stay visible "+str(config)+" page="+str(page))
   ok(screen.rows.head.box.visible==dress and screen.rows.face.box.visible==(page==1) and screen.rows.glasses.box.visible==(page==2),"category switches keep only relevant choices visible")
 screen.free()
 print("B78_WARDROBE_RESULT failures=",failures)
 quit(0 if failures==0 else 1)
