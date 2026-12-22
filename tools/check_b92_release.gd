extends SceneTree
class FlatMain extends Node:
 func ground(xz: Vector2) -> Vector3:return Vector3(xz.x,0,xz.y)
class ParkContent extends Node:
 var main: Node
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,text: String):
 checks+=1;failures+=int(not ok);print("B92 ","PASS " if ok else "FAIL ",text)
func frames(count:=3):
 for i in count:await process_frame
func run():
 var player=load("res://player/player.gd")
 var gear=load("res://player/gear_visuals.gd")
 var start: Dictionary=player.normalize({"build":"female","skin_tone":5,"hair":"bob","gear":{"costume":"party_costume_frog","head":"party_hat_frog"}})
 var story: Control=load("res://ui/wardrobe.gd").new(null,start,{"new_game":true});root.add_child(story);await frames()
 check(not story.party_mode and not story.rows.has("costume") and not story.rows.has("head") and not story.rows.has("trailkit"),"Story has only ordinary customization")
 check(story.rows.outfit.box.visible and story.outfit_cards.size()==player.wardrobe().outfits.size(),"outfit closet covers the full city wardrobe")
 story.outfit_cards["rainshell"].pressed.emit()
 check(story.look.outfit=="rainshell" and story.outfit_cards["rainshell"].button_pressed,"choose a specific outfit")
 story.select_tab(false)
 check(story.rows.build.box.visible and story.rows.hair.box.visible and story.rows.skin_tone.box.visible and not story.rows.outfit.box.visible,"personal styling page")
 check(gear.equipped(story.look,"costume")=="" and gear.equipped(story.look,"head")=="" and story.look.skin_tone==5,"old Party wear is removed while personal appearance survives")
 check(story.find_child("WardrobeTabs",true,false).visible,"city tabs available")
 for i in 30:
  story.randomise();check(gear.equipped(story.look,"costume")=="" and gear.equipped(story.look,"head")=="","Story randomizer stays in normal clothes")
 var saved: Dictionary=player.saved_look({"appearance":start})
 check(gear.equipped(saved,"costume")=="" and saved.build=="female" and saved.skin_tone==5,"loading an older Story save strips Party costumes")
 story.free()
 var party: Control=load("res://ui/wardrobe.gd").new(null,start,{"new_game":true,"party_mode":true});root.add_child(party);await frames()
 check(party.rows.has("costume") and party.rows.has("head") and gear.equipped(party.look,"costume")!="","Party keeps the costume closet")
 party.select_tab(false)
 check(party.rows.build.box.visible and party.rows.skin_tone.box.visible and party.rows.hair.box.visible,"Party also has body, skin and hair choices")
 party.free()
 var traffic=load("res://crowd/traffic.gd");var contact=load("res://player/vehicle_contact.gd");var crowd=load("res://crowd/crowd.gd")
 for model in traffic.CONTACT_BOUNDS:
  var bounds: Vector3=traffic.contact_bounds({"model":model})
  var node: Node3D=load("res://assets/v2/vehicles/"+model+".glb").instantiate()
  var visible:=AABB();var first:=true
  for mesh: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
   var transform:=mesh.transform;var parent:=mesh.get_parent()
   while parent!=node and parent is Node3D:transform=parent.transform*transform;parent=parent.get_parent()
   var aabb: AABB=transform*mesh.get_aabb();visible=aabb if first else visible.merge(aabb);first=false
  check(visible.position.x>=-bounds.x-.001 and visible.end.x<=bounds.x+.001 and visible.position.z>=-bounds.z-.001 and visible.end.z<=bounds.z+.001 and visible.end.y<=bounds.y+.001,"full visible "+model+" fits its collision bounds")
  for yaw in [0.0,.7,PI]:
   var half:=Vector2(bounds.x,bounds.z);var rear: Vector2=contact.to_world(Vector2(0,-bounds.z-.1),Vector2.ZERO,yaw)
   check(crowd._box_out(rear,.35,Vector2.ZERO,yaw,half).length()>.2,model+" rear contact at yaw "+str(yaw))
   check(contact.sweep_fraction(Vector2(0,-bounds.z-2),Vector2(0,bounds.z+2),half+Vector2.ONE*.35)<.4,model+" fast rear sweep cannot tunnel")
  node.free()
 check(contact.sweep_fraction(Vector2(5,-5),Vector2(5,5),Vector2(1,2))==1.0,"passing clear of a car remains free")
 var world: Node=load("res://world/world_builder.gd").new()
 var first:=PackedVector2Array([Vector2(-490,400),Vector2(-480,400),Vector2(-480,440),Vector2(-490,440)])
 var second:=PackedVector2Array([Vector2(-485,410),Vector2(-475,410),Vector2(-475,450),Vector2(-485,450)])
 world._peace_road_register(first,"roads_secondary",Vector3i(0,0,0),2)
 world._peace_road_register(second,"roads_secondary",Vector3i(1,0,0),2)
 var clips: Array=world._peace_cycleway_clips(world._surface_bounds(second),Vector3i(1,0,0),false,Vector2.ZERO,"roads_secondary")
 check(clips.size()==1,"Augusta's later carriageway yields overlapping surface to the first")
 var retained:=0.0
 for poly: PackedVector2Array in world._subtract_walk_quad(second,clips[0]):
  for intersection: PackedVector2Array in Geometry2D.intersect_polygons(poly,first):retained+=absf(world._area(intersection))
 check(retained<.001,"Augusta overlap is removed, without a raised second texture")
 check(world._peace_cycleway_clips(world._surface_bounds(first),Vector3i(0,0,0),false,Vector2.ZERO,"roads_secondary").is_empty(),"Augusta ownership is deterministic across emit order")
 world.free()
 var flat_content:=ParkContent.new();flat_content.main=FlatMain.new();flat_content.add_child(flat_content.main);root.add_child(flat_content)
 var park: Node3D=load("res://world/unity_destinations.gd").new();park.content=flat_content;flat_content.add_child(park)
 for i in 3:await physics_frame
 var ramps: Array=park.sites.pkl_park.get_children().filter(func(node):return node is MeshInstance3D and node.get_meta("court_ramp",false))
 check(ramps.size()==8,"each court has an approach ramp")
 for ramp: MeshInstance3D in ramps:
  var center: Vector3=ramp.global_transform*ramp.get_aabb().get_center()
  var query:=PhysicsRayQueryParameters3D.create(center+Vector3.UP,center-Vector3.UP)
  var hit: Dictionary=ramp.get_world_3d().direct_space_state.intersect_ray(query)
  check(not hit.is_empty() and hit.normal.y>.7,"court ramp has a physical upward contact")
 flat_content.free()
 var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main;main.menus.show_title();await frames()
 check(main.menus.title_ui.find_child("QuickParty",true,false)==null,"start menu has no Quick Party")
 main.begin_party();await frames();var cards: RefCounted=main.competitive_party().panel.get_meta("participant_cards")
 cards.edit(0);await frames()
 for name in ["BodyChoice","SkinChoice","HairChoice","HairColorChoice"]:
  var picker: OptionButton=cards.editor.find_child(name,true,false)
  check(picker!=null and picker.item_count>1,"Party editor exposes "+name)
  if picker:picker.select(1);picker.item_selected.emit(1)
 cards.close_editor()
 var seats: Node=cards.seat_controls
 seats.begin_edit(0)
 for key in ["build","skin_tone","hair","hair_colour"]:
  var before: Dictionary=cards.cards[0].appearance.duplicate(true)
  seats.fields[0]=seats.field_keys().find(key);seats.step(0,1)
  check(cards.cards[0].appearance.get(key)!=before.get(key),"private controller editor changes "+key)
 seats.finish_edit(0,false)
 for path in main.BOOT_SCRIPTS:
  while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
 main.free();await frames()
 print("B92 RESULT ",checks," checks ",failures," failures")
 quit(int(failures>0))
