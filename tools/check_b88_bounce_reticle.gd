extends "res://../tools/check_b81_party_ui.gd"
# Exercise the real overlay against every shipped split layout and camera
# projection, plus shared-arena edge cases. No controller hardware is required.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("SHOOTOUT_RETICLE88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 for count in range(1,7):
  await setup(count);var crew: Array=[]
  for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
  check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":crew}),str(count)+" local seat round starts")
  freeze();party.state.phase="playing";party._prepare();freeze()
  var game: RefCounted=party._game_module();game.targets=[]
  for row: Dictionary in party.state.roster.values():row.shield=2
  var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false)
  for screen: Vector2i in [Vector2i(1280,800),Vector2i(800,450),Vector2i(450,800),Vector2i(1920,1080)]:
   root.size=screen;await frames(1)
   var layout: Array=main.coop._rects(count,Vector2(screen));var views: Array=[]
   for i in count:
    var area: Rect2=layout[i];var control:=Control.new();control.position=area.position;control.size=area.size;root.add_child(control)
    var viewport:=SubViewport.new();viewport.size=Vector2i(area.size);viewport.world_3d=main.get_world_3d();control.add_child(viewport)
    var camera:=Camera3D.new();viewport.add_child(camera);camera.make_current()
    var rider: Node3D=main.local_riders()[i];rider.cam=camera
    camera.global_position=rider.global_position+Vector3(0,2,3);camera.global_basis=Basis.looking_at(Vector3(.1,.35,-1).normalized())
    var view: Dictionary={"box":control,"vp":viewport,"cam":camera};views.append(view)
    if i==0:main.coop._p1=view
    else:main.coop.members[i-1].view=view
   await frames(2);var entries: Array=feedback.entries();var valid: bool=entries.size()==count;var details: Array=[]
   for i in entries.size():
    var entry: Dictionary=entries[i];var area: Rect2=layout[i]
    var projected: Vector2=feedback.project(views[i].cam,views[i].cam.global_position-views[i].cam.global_basis.z*12,area)
    if not entry.area.is_equal_approx(area) or entry.reticle.distance_to(projected)>=1:details.append({"seat":i,"area":area,"actual":entry.area,"reticle":entry.reticle,"projected":projected})
    valid=valid and entry.area.is_equal_approx(area) and entry.reticle.is_finite() and entry.reticle.distance_to(projected)<1
    valid=valid and not entry.bracket.is_finite() and entry.area.grow(-12).has_point(entry.reticle) and float(entry.reticle_scale)>=.9
   check(valid,"%d views at %s retain unobstructed, camera-centered crosshairs without a target"%[count,screen],details)
   feedback._process(0)
   check(feedback.visible and feedback._entries.size()==count,"playing overlay stays active for every local seat")
   party.state.circuit_paused=true;feedback._process(0);check(not feedback.visible,"paused overlay hides without leaking into menus");party.state.circuit_paused=false
   main.coop._p1={}
   for member: Dictionary in main.coop.members:member.erase("view")
   for rider in main.local_riders():rider.cam=null
   for view: Dictionary in views:view.box.free()
  await clear()
 await setup(2)
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"shared arena round starts")
 freeze();party.state.phase="playing";party._prepare();freeze();party._arena_camera.sync();party._arena_camera.frame()
 var game: RefCounted=party._game_module();game.targets=[]
 for row: Dictionary in party.state.roster.values():row.shield=2
 var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false);var rider: Node3D=main.me()
 var camera: Camera3D=game.local_aim_camera(rider);var area:=Rect2(Vector2.ZERO,Vector2(root.size));var entries: Array=feedback.entries()
 check(entries.size()==2 and entries.all(func(entry):return entry.solution.shared and entry.reticle.is_finite() and not entry.bracket.is_finite()),"shared players retain facing crosshairs with no eligible target")
 var before: Vector2=entries[0].reticle;rider.rotation.y+=PI/2;entries=feedback.entries()
 check(before.distance_to(entries[0].reticle)>4,"shared crosshair turns with the rider rather than pointing at camera center")
 var behind: Vector3=camera.global_position+camera.global_basis.z*3
 var fallback: Vector2=feedback.shared_reticle(camera,behind,camera.global_basis.z,area)
 check(fallback.is_finite() and area.grow(-24).has_point(fallback),"behind-camera shared aim keeps a safe facing fallback")
 var offscreen: Vector3=camera.global_position-camera.global_basis.z*8+camera.global_basis.x*200
 fallback=feedback.shared_reticle(camera,offscreen,camera.global_basis.x,area)
 check(fallback.is_finite() and area.grow(-24).has_point(fallback),"offscreen shared aim clamps inside the view including its seat label")
 await clear();print("SHOOTOUT_RETICLE88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
