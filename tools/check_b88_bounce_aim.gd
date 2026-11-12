extends "res://../tools/check_b81_party_ui.gd"
var game: RefCounted
var actor: Node3D
var rival: Node3D
var original_targets: Array=[]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("SHOOTOUT_AIM88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func aim(raw: Vector3,offset: Vector3) -> Dictionary:
 actor.cam.global_position=actor.position+Vector3.UP;actor.cam.global_basis=Basis.looking_at(raw)
 rival.position=actor.position+offset;rival.velocity=Vector3.ZERO
 return game.local_aim_solution(actor)
func fire_matches(solution: Dictionary,label: String):
 party.projectiles.clear();party.state.roster["1"].ready=0;party.rider_action(actor,"use")
 check(party.projectiles.size()==1 and (party.projectiles[0].vel as Vector3).normalized().is_equal_approx(solution.aim),label)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 check(party.start_round("shootout","unity",{"format":"practice","arena_camera":"split","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"actual local Foam Tag starts")
 freeze();party.state.phase="playing";party._clock=20;party.state.elapsed=10;party._prepare();freeze();game=party._game_module()
 actor=main.me();rival=main.players.get_node("local2");actor.position=game.floor_at(game.center())+Vector3.UP*8
 for rider in main.local_riders():
  rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam);party.state.roster[party._id(rider)].shield=0
 original_targets=game.targets;game.targets=[]
 party._arena_camera.sync()
 var solution: Dictionary=aim(Vector3.FORWARD,Vector3(1.4,0,-12))
 check(solution.target=="rider:local2" and solution.aim.angle_to(Vector3.FORWARD)<deg_to_rad(12),"individual camera selects only a nearby 3D aiming cone")
 var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false);var entries: Array=feedback.entries()
 check(entries[0].solution.target==solution.target and entries[0].solution.aim.is_equal_approx(solution.aim) and entries[0].bracket.is_finite(),"small bracket and firing input use the same selected target and direction")
 fire_matches(solution,"indicated target produces the actual local projectile direction")
 # The primary rider's real rendered split camera is a SubViewport mirror,
 # whose aspect ratio differs from the root camera. Project against that view.
 var old_rival_camera: Camera3D=rival.cam;var views: Array=[]
 for i in 2:
  var box_view:=Control.new();box_view.position=Vector2(i*641.5,0);box_view.size=Vector2(638.5,800);root.add_child(box_view)
  var viewport:=SubViewport.new();viewport.size=Vector2i(639,800);viewport.world_3d=main.get_world_3d();box_view.add_child(viewport)
  var mirror:=Camera3D.new();viewport.add_child(mirror);mirror.make_current()
  var subject: Node3D=actor if i==0 else rival;var target: Node3D=rival if i==0 else actor
  mirror.global_position=subject.position+Vector3.UP;mirror.look_at(target.position+Vector3.UP)
  views.append({"box":box_view,"vp":viewport,"cam":mirror})
 main.coop._p1=views[0];main.coop.members[0].view=views[1];rival.cam=views[1].cam
 actor.cam.global_basis=Basis.looking_at(Vector3.BACK);await frames(2)
 entries=feedback.entries();solution=game.local_aim_solution(actor)
 check(entries.size()==2 and entries[0].area==Rect2(0,0,638.5,800) and entries[1].area==Rect2(641.5,0,638.5,800),"aim overlay follows both actual split viewport rectangles")
 check(entries.all(func(entry):return entry.bracket.is_finite() and entry.area.has_point(entry.bracket)),"each target bracket projects into its own SubViewport")
 check(solution.target=="rider:local2" and solution.aim.z<-.9,"P1 selection follows the rendered mirror rather than a stale hidden root camera")
 fire_matches(solution,"mirrored split indication matches the actual firing direction")
 main.coop._p1={};main.coop.members[0].erase("view");rival.cam=old_rival_camera
 for view: Dictionary in views:view.box.free()
 solution=aim(Vector3.BACK,Vector3(1.4,0,-12));check(solution.target=="" and solution.aim==Vector3.BACK,"looking away clears selection and leaves the shot facing away")
 entries=feedback.entries();check(entries[0].reticle.is_finite() and entries[0].reticle.distance_to(entries[0].area.get_center())<1 and not entries[0].bracket.is_finite(),"camera-away keeps the open center crosshair while clearing only the assisted bracket")
 fire_matches(solution,"unselected camera-away shot cannot be retargeted by the host")
 solution=aim(Vector3.FORWARD,Vector3(0,12,-12));check(solution.target=="","level camera never catches a target45 degrees above it")
 var pitch:=Vector3(0,1,-1).normalized();solution=aim(pitch,Vector3(0,12,-12))
 check(solution.target=="rider:local2" and solution.aim.y>.65,"pitched camera explicitly selects the elevated target")
 entries=feedback.entries();check(entries[0].reticle.distance_to(entries[0].area.get_center())<1,"pitch keeps the crosshair on the actual 3D camera aim center")
 solution=aim(Vector3.FORWARD,Vector3(4.2,0,-12));check(solution.target=="","individual cone rejects a20 degree side snap")
 solution=aim(Vector3.FORWARD,Vector3(0,0,-48));check(solution.target=="","targets outside46m cannot be selected")
 solution=aim(Vector3.FORWARD,Vector3(0,0,-12));party.state.roster.local2.shield=1
 check(game.local_aim_solution(actor).target=="","protected rivals are never indicated")
 party.state.roster.local2.shield=0;party.state.roster.local2.eliminated=true
 check(game.local_aim_solution(actor).target=="","eliminated rivals are never indicated")
 party.state.roster.local2.eliminated=false;var team: int=party.state.roster.local2.team;party.state.roster.local2.team=party.state.roster["1"].team
 check(game.local_aim_solution(actor).target=="","teammates never attract assisted shots")
 party.state.roster.local2.team=team
 var wall:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(8,8,.5);shape.shape=box;wall.add_child(shape);wall.position=actor.position+Vector3(0,1,-6);main.add_child(wall)
 await physics_frame;await physics_frame
 check(game.local_aim_solution(actor).target=="","solid scenery suppresses the bracket and the assisted selection")
 wall.free();await physics_frame
 actor.rotation.y=0;party.set_camera_view("shared");rival.position=actor.position+Vector3(3,9,-12);party._arena_camera.sync();party._arena_camera.frame()
 solution=game.local_aim_solution(actor)
 check(party._arena_camera.enabled() and solution.shared and solution.target=="rider:local2","actual shared arena offers narrow facing assistance to an elevated rival")
 entries=feedback.entries();check(entries[0].facing.size()==3,"shared view shows one small facing chevron per local rider")
 check(entries[0].reticle.is_finite() and entries[0].area.grow(-12).has_point(entries[0].reticle),"shared view adds an always-visible open crosshair ahead of the rider")
 fire_matches(solution,"shared bracket uses exactly the same final launch vector")
 rival.position=actor.position+Vector3(5,0,-12)
 check(game.local_aim_solution(actor).target=="","shared facing excludes targets beyond18 degrees")
 rival.position=actor.position+Vector3(0,24,-12)
 check(game.local_aim_solution(actor).target=="","shared assist cannot redirect nearly vertically")
 party.set_camera_view("split");party._arena_camera.sync();tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(game.status("1").begins_with("Blue") and game.status("local2").begins_with("Gold"),"each rider's score names its team explicitly")
 check(tags.badges.size()==2 and tags.badges["1"].team==0 and tags.badges.local2.team==1,"actual riders wear distinct circle and triangle team badges")
 var costume: int=actor.visual.get_instance_id();var appearance: Dictionary=actor.appearance.duplicate(true)
 actor._build_visual();tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(actor.visual.get_instance_id()!=costume and actor.appearance==appearance and tags.badges["1"].is_inside_tree(),"changing a costume preserves it and rebinds the small badge")
 party.state.kind="manhunt";party.state.playground={"pursuit_mode":true};tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(tags.labels["1"].visible and tags.badges.is_empty(),"public Downtown Chase keeps names and removes Bounce badges")
 var coach: Control=party._hud.get_node("WarmupCoach")
 # b93 Downtown After Dark copy (warmup_tasks.gd GUIDES.manhunt): lanterns +1, refuge +2, Hunter tag +3, last heat x2.
 var chase_tip: String=coach.tip_text()
 check("+1" in chase_tip and "+2" in chase_tip and "+3" in chase_tip and "Hunter" in chase_tip and "x2" in chase_tip,"Chase warmup explains lantern, refuge and tag points and the double last heat",chase_tip)
 party.state.playground.pursuit_mode=false;tags.sync(party.state.roster,party._riders(),main.local_riders())
 check(not tags.labels["1"].visible and "+2" not in coach.tip_text(),"online hiding retains hidden names and appropriate cover instructions")
 party.state.kind="shootout";await clear()
 print("SHOOTOUT_AIM88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
