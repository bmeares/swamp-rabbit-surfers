extends RefCounted
# A grounded Unity Park match. The host owns the ball, goals and restarts;
# every event uses the Cup's persistent Blue/Gold assignments.
const CENTER:=Vector2(-1008,-800)
const HALF_LENGTH:=32.0
const HALF_WIDTH:=20.0
const GOAL_HALF_WIDTH:=5.5
const GOAL_HEIGHT:=3.6
const BALL_RADIUS:=1.05
const BALL_ID:="soccer_ball"
const KICK_REACH:=3.05
const SHOT_THRESHOLD:=.55
const KICK:=preload("res://party/soccer_kick.gd")
const BALL_NET_LAYER:=1024
const BOARD_HEIGHT:=1.15
const CAGE_HEIGHT:=7.5
const GOAL_DEPTH:=3.5
const PITCH_LIFT:=.12
const MAX_EVENT_COUNTER:=1000000000
const MAX_CHARGE:=.80
const TEAM_COLORS:=[Color("70baf0"),Color("e8c547")]
const PLAYS:=preload("res://party/soccer_plays.gd")
const GOAL_KICKOFF:=1.4 # s ball hold after a goal
const SCORER_WINDOW:=8.0 # s: the scoring team's last kicker still owns a deflected goal
var plays: RefCounted
var party: Node
var markers: Dictionary={}
var seen_round:=-1
var _previous_ball:=Vector3.ZERO
var _visual_elapsed:=-1.0
var _received:=0
func _init(owner: Node): party=owner;plays=PLAYS.new(self)
func center() -> Vector2: return CENTER
func half_length() -> float: return HALF_LENGTH
func half_width() -> float: return HALF_WIDTH
func floor_at(at: Vector2) -> Vector3: return party._ground(at)+Vector3.UP*(PITCH_LIFT-1.2)
func toys() -> Node: return party.toybox()
func soccer_body() -> RigidBody3D: return toys().body(BALL_ID)
func ball_start() -> Vector3: return floor_at(center())+Vector3.UP*(BALL_RADIUS+.08)
func team_of(id: String) -> int:
 if party.has_method("team_of"): return party.team_of(id)
 return int(party.state.roster.get(id,{}).get("team",0))
func _ensure():
 if seen_round==int(party.state.round): return
 seen_round=int(party.state.round); _visual_elapsed=-1; _received=Time.get_ticks_msec();plays.reset()
 if not party._authority(): return
 var index:=0
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  if not row.has("team"): row.team=index%2
  row.team=team_of(id); row.kicks=0; _ensure_kick_row(row); index+=1
 if not party.state.has("team_game"):
  var at:=ball_start()
  party.state.team_game={"scores":[0,0],"ball":[at.x,at.y,at.z],"ball_velocity":[0.0,0.0],"last_touch":"","reset":0.0,"notice":"Kickoff","kick_seq":0,"kick_strength":0.0,"kick_at_world":[at.x,at.y,at.z],"goal_seq":0,"goal_team":-1,"bounce_seq":0,"bounce_strength":0.0,"bounce_at":[at.x,at.y,at.z],"bounce_ready":0.0,"recoveries":0,"tackle_seq":0,"save_seq":0,"overtime":false,"overtime_seq":0}
func _position(raw: Array) -> Vector3: return Vector3(raw[0],raw[1],raw[2])
func spawn(id: String,_index: int) -> Vector3:
 _ensure()
 var team:=team_of(id)
 var teammates: Array=party.state.roster.keys().filter(func(other): return team_of(str(other))==team)
 var seat:=maxi(0,teammates.find(id)); var count:=teammates.size()
 var x: float=(-1 if team==0 else 1)*(HALF_LENGTH*.62)
 var z: float=(seat-(count-1)*.5)*5.5
 return floor_at(center()+Vector2(x,z))+Vector3.UP*.03
func _ensure_kick_row(row: Dictionary):
 if not row.has("kick_seq"):
  row.kick_seq=0; row.kick_at=-99.0; row.kick_pending=false; row.kick_hits=0; row.kick_aim=[0.0,0.0,-1.0]
 row.get_or_add("kick_charging_at",-1.0);row.get_or_add("kick_power",0.0);row.get_or_add("save_ready",0.0)
 for key in ["pass_hits","shot_hits","passes_completed","assists","tackles","tackled","saves","goals"]:row.get_or_add(key,0)
static func kick_profile(power: float) -> Dictionary:
 power=clampf(power,0,1)
 # A tap stays below a standing rider's waist even when the camera looks up.
 # The marked threshold releases a genuinely different, lofted power shot.
 if power<SHOT_THRESHOLD:return {"kind":"pass","speed":lerpf(12.0,15.0,power/SHOT_THRESHOLD),"lift":.55}
 var charge:=(power-SHOT_THRESHOLD)/(1.0-SHOT_THRESHOLD)
 return {"kind":"shot","speed":lerpf(20.0,25.0,charge),"lift":lerpf(2.5,3.8,charge)}
func charge_info(id: String) -> Dictionary:
 var row: Dictionary=party.state.get("roster",{}).get(id,{})
 var began:=float(row.get("kick_charging_at",-1))
 var charge:=clampf((visual_time()-began)/MAX_CHARGE,0,1) if began>=0 else 0.0
 return {"active":began>=0,"charge":charge,"label":"POWER SHOT" if charge>=SHOT_THRESHOLD else "LOW PASS"}
func cancel_charges(id: String=""):
 if not party._authority():return
 for key: String in party.state.get("roster",{}):
  if id=="" or key==id:party.state.roster[key].kick_charging_at=-1.0
func visual_time() -> float:
 var elapsed:=float(party.state.get("elapsed",0))
 if party._authority(): return elapsed
 var now:=Time.get_ticks_msec()
 if elapsed!=_visual_elapsed: _visual_elapsed=elapsed; _received=now
 if party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: _received=now; return elapsed
 return elapsed+clampf((now-_received)/1000.0,0,.25)
func prepare_rider(rider: Node,row: Dictionary):
 if rider.mode!="walk": rider.mode="walk"
 rider.allowed=["walk"]; rider.party_stats={"speed":plays.speed_for(row,6.6,visual_time()),"accel":23.0,"turn":250.0,"hops":1,"vehicles":false}; rider.air_hops_max=1
 if party._authority(): _ensure_kick_row(row)
 # Each owner turns its own actor into the strike during the brief windup.
 # Peers keep their normal movement authority; the toe cannot shoot backward
 # while the visible leg is swinging forward.
 var phase: float=visual_time()-float(row.get("kick_at",-99))
 if rider.is_multiplayer_authority() and phase>=0 and phase<=KICK.CONTACT+.04:
  var raw: Array=row.get("kick_aim",[])
  if raw.size()==3:
   var forward:=Vector2(float(raw[0]),float(raw[2]))
   if forward.is_finite() and forward.length_squared()>.01: rider.rotation.y=atan2(-forward.x,-forward.y)
 if not is_instance_valid(rider.get("rider_anim")) or not is_instance_valid(rider.get("rider_skel")): return
 var pose: Node=rider.get_node_or_null("PartyKickPose")
 if pose:
  var current: bool=not pose.skeletons.is_empty() and is_instance_valid(pose.skeletons[0]) and pose.skeletons[0]==rider.rider_skel
  for skeleton in pose.skeletons:
   if not is_instance_valid(skeleton): current=false
  if not current: pose.finish(); pose=null
 if pose==null:
  pose=KICK.new(); pose.name="PartyKickPose"; rider.add_child(pose); pose.setup(party,rider,party._id(rider))
 pose.sync(visual_time())
func _box(size: Vector3,at: Vector3,color: Color,parent: Node) -> MeshInstance3D:
 var box:=BoxMesh.new(); box.size=size; return party._mesh(box,at,color,parent)
func _post(at: Vector3,size: Vector3,color: Color):
 var body:=StaticBody3D.new(); body.position=at; party._world.add_child(body)
 var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=size; shape.shape=box; body.add_child(shape)
 var mesh:=_box(size,Vector3.ZERO,color,body)
 mesh.material_override=preload("res://party/arena_art.gd").mat("metal",color)
func _field_line(a: Vector2,b: Vector2,color:=Color("f5eacb")):
 var count:=maxi(1,ceili(a.distance_to(b)/.75))
 for i in count:
  var start:=floor_at(a.lerp(b,float(i)/count))+Vector3.UP*.04
  var finish:=floor_at(a.lerp(b,float(i+1)/count))+Vector3.UP*.04
  var delta:=finish-start
  var line:=_box(Vector3(.10,.035,delta.length()+.025),(start+finish)*.5,color,party._world)
  line.basis=Basis.looking_at(delta.normalized(),Vector3.UP)
func _lawn_patch(mesh: SurfaceTool,area: Rect2):
 var columns:=ceili(area.size.x); var rows:=ceili(area.size.y)
 var vertices:=PackedVector3Array()
 for z in rows+1:
  for x in columns+1:
   var point:=center()+area.position+Vector2(area.size.x*x/columns,area.size.y*z/rows)
   vertices.append(floor_at(point))
 for z in rows:
  for x in columns:
   var indices: Array=[z*(columns+1)+x,z*(columns+1)+x+1,(z+1)*(columns+1)+x,z*(columns+1)+x+1,(z+1)*(columns+1)+x+1,(z+1)*(columns+1)+x]
   var tint:=Color("b1c68b") if int(x/6)%2==0 else Color("a4bb7e")
   for index: int in indices:
    mesh.set_normal(Vector3.UP); mesh.set_color(tint); mesh.set_uv(Vector2(vertices[index].x,vertices[index].z)*.65); mesh.add_vertex(vertices[index])
func _mown_lawn():
 # The visible turf and its thin collision surface share the same triangles.
 # Using the native terrain alone buried shoes (and part of the ball) 12 cm
 # below the mowing treatment. Include the goal pockets so there is no lip at
 # the scoring line. Both surfaces belong to this round and leave together.
 var mesh:=SurfaceTool.new(); mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
 _lawn_patch(mesh,Rect2(Vector2(-HALF_LENGTH,-HALF_WIDTH),Vector2(HALF_LENGTH*2,HALF_WIDTH*2)))
 for side in [-1,1]:
  _lawn_patch(mesh,Rect2(Vector2(HALF_LENGTH if side>0 else -HALF_LENGTH-GOAL_DEPTH,-GOAL_HALF_WIDTH),Vector2(GOAL_DEPTH,GOAL_HALF_WIDTH*2)))
 var lawn:=MeshInstance3D.new(); lawn.name="SoccerMownLawn"; lawn.mesh=mesh.commit()
 var material:=StandardMaterial3D.new(); material.vertex_color_use_as_albedo=true; material.albedo_color=Color("628342"); material.roughness=1; material.cull_mode=BaseMaterial3D.CULL_BACK
 var image:=Image.create(64,64,false,Image.FORMAT_RGBA8)
 for y in 64:
  for x in 64:
   var shade:=.84+float(posmod(x*43+y*73+x*y*7,29))/29.0*.16
   image.set_pixel(x,y,Color(shade,shade,shade))
 image.generate_mipmaps(); material.albedo_texture=ImageTexture.create_from_image(image); material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
 lawn.material_override=material; party._world.add_child(lawn)
 var ground:=StaticBody3D.new();ground.name="SoccerPitchGround";ground.collision_mask=0
 var shape:=CollisionShape3D.new();shape.shape=lawn.mesh.create_trimesh_shape();ground.add_child(shape);party._world.add_child(ground)
func _collision_segment(body: StaticBody3D,a: Vector2,b: Vector2,bottom: float,height: float,thickness: float):
 var low: float=minf(floor_at(a).y,floor_at(b).y)
 var delta:=Vector3(b.x-a.x,0,b.y-a.y)
 var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(thickness,height,delta.length()+thickness)
 shape.shape=box; shape.position=Vector3((a.x+b.x)*.5,low+bottom+height*.5,(a.y+b.y)*.5); shape.basis=Basis.looking_at(delta.normalized(),Vector3.UP); body.add_child(shape)
func _board_segment(body: StaticBody3D,a: Vector2,b: Vector2,color: Color):
 _collision_segment(body,a,b,-.30,BOARD_HEIGHT+.30,.32)
 var low: float=minf(floor_at(a).y,floor_at(b).y); var delta:=Vector3(b.x-a.x,0,b.y-a.y)
 var at:=Vector3((a.x+b.x)*.5,low+BOARD_HEIGHT*.5,(a.y+b.y)*.5)
 var board:=_box(Vector3(.30,BOARD_HEIGHT,delta.length()+.30),at,Color("386657"),party._world)
 board.basis=Basis.looking_at(delta.normalized(),Vector3.UP); board.material_override=preload("res://party/arena_art.gd").mat("rubber",Color("386657"))
 var stripe:=_box(Vector3(.34,.15,delta.length()+.32),at+Vector3.UP*(BOARD_HEIGHT*.5-.07),color,party._world)
 stripe.basis=board.basis; stripe.material_override=preload("res://party/arena_art.gd").mat("rubber",color)
func _net_segment(body: StaticBody3D,a: Vector2,b: Vector2,bottom: float,top: float):
 _collision_segment(body,a,b,bottom,top-bottom,.18)
 var low: float=minf(floor_at(a).y,floor_at(b).y); var distance:=a.distance_to(b)
 var mesh:=ImmediateMesh.new(); mesh.surface_begin(Mesh.PRIMITIVE_LINES)
 for index in ceili(distance/2.0)+1:
  var xz:=a.lerp(b,minf(1,index*2.0/distance))
  mesh.surface_add_vertex(Vector3(xz.x,low+bottom,xz.y)); mesh.surface_add_vertex(Vector3(xz.x,low+top,xz.y))
 for y in range(ceili(bottom),floori(top)+1):
  mesh.surface_add_vertex(Vector3(a.x,low+y,a.y)); mesh.surface_add_vertex(Vector3(b.x,low+y,b.y))
 mesh.surface_end()
 var visual:=MeshInstance3D.new(); visual.name="SoccerContainmentNet"; visual.mesh=mesh
 var material:=StandardMaterial3D.new(); material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED; material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA; material.albedo_color=Color(.8,.9,.84,.18)
 visual.material_override=material; visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; party._world.add_child(visual)
func _boundaries():
 var boards:=StaticBody3D.new(); boards.name="SoccerReboundBoards"; boards.collision_layer=1; boards.collision_mask=0; party._world.add_child(boards)
 var rubber:=PhysicsMaterial.new(); rubber.bounce=.35; rubber.friction=.25; boards.physics_material_override=rubber
 var net:=StaticBody3D.new(); net.name="SoccerBallContainment"; net.collision_layer=BALL_NET_LAYER; net.collision_mask=0; party._world.add_child(net)
 var soft:=PhysicsMaterial.new(); soft.bounce=.20; soft.friction=.15; net.physics_material_override=soft
 for side in [-1,1]:
  var a:=center()+Vector2(-HALF_LENGTH,side*HALF_WIDTH); var b:=center()+Vector2(HALF_LENGTH,side*HALF_WIDTH)
  _board_segment(boards,a,b,Color("ead9a8")); _net_segment(net,a,b,BOARD_HEIGHT,CAGE_HEIGHT)
 for side in [-1,1]:
  var x: float=side*HALF_LENGTH; var color: Color=TEAM_COLORS[0 if side<0 else 1]
  for edge in [-1,1]:
   var a:=center()+Vector2(x,edge*GOAL_HALF_WIDTH); var b:=center()+Vector2(x,edge*HALF_WIDTH)
   _board_segment(boards,a,b,color); _net_segment(net,a,b,BOARD_HEIGHT,CAGE_HEIGHT)
   a=center()+Vector2(x,edge*GOAL_HALF_WIDTH); b=center()+Vector2(x+side*GOAL_DEPTH,edge*GOAL_HALF_WIDTH)
   _board_segment(boards,a,b,color); _net_segment(net,a,b,BOARD_HEIGHT,CAGE_HEIGHT)
  var a:=center()+Vector2(x,-GOAL_HALF_WIDTH); var b:=center()+Vector2(x,GOAL_HALF_WIDTH)
  _net_segment(net,a,b,GOAL_HEIGHT,CAGE_HEIGHT)
  a=center()+Vector2(x+side*GOAL_DEPTH,-GOAL_HALF_WIDTH); b=center()+Vector2(x+side*GOAL_DEPTH,GOAL_HALF_WIDTH)
  _board_segment(boards,a,b,color); _net_segment(net,a,b,BOARD_HEIGHT,CAGE_HEIGHT)
 # Ball-only overhead containment catches an exceptional post deflection. It
 # never blocks player cameras, which query ordinary world collision layer 1.
 var roof:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3((HALF_LENGTH+GOAL_DEPTH)*2+.5,.25,HALF_WIDTH*2+.5); roof.shape=box
 roof.position=Vector3(center().x,floor_at(center()).y+CAGE_HEIGHT,center().y); net.add_child(roof)
func build_world():
 _ensure(); markers.clear()
 var charge_layer:=CanvasLayer.new();charge_layer.name="SoccerChargeLayer";charge_layer.layer=5;party._world.add_child(charge_layer)
 var charge:=preload("res://party/soccer_charge.gd").new();charge.name="SoccerCharge";charge.game=self;charge_layer.add_child(charge)
 var world: Node=party.main.get_node_or_null("World")
 if world:
  var lease:=preload("res://party/scenery_lease.gd").new(); lease.name="SoccerSceneryLease"; party._world.add_child(lease)
  lease.setup(world,Rect2(center()-Vector2(HALF_LENGTH+4,HALF_WIDTH+2),Vector2(HALF_LENGTH*2+8,HALF_WIDTH*2+4)),true)
 _mown_lawn(); _boundaries()
 for id in party.state.roster:
  var halo:=TorusMesh.new(); halo.inner_radius=.72; halo.outer_radius=.85; halo.rings=24; halo.ring_segments=6
  markers[id]=party._mesh(halo,Vector3.ZERO,TEAM_COLORS[team_of(id)],party._world)
 for z in [-HALF_WIDTH,HALF_WIDTH]: _field_line(center()+Vector2(-HALF_LENGTH,z),center()+Vector2(HALF_LENGTH,z))
 for x in [-HALF_LENGTH,0,HALF_LENGTH]: _field_line(center()+Vector2(x,-HALF_WIDTH),center()+Vector2(x,HALF_WIDTH))
 for i in 32:
  _field_line(center()+Vector2.from_angle(i*TAU/32)*5,center()+Vector2.from_angle((i+1)*TAU/32)*5)
 # Broken markings point out both open bank-pass lanes without adding cover
 # or subdividing the pitch. They end before the goal pockets.
 for side in [-1,1]:
  for x in [-21,-9,3,15]:
   _field_line(center()+Vector2(x,side*(HALF_WIDTH-2.2)),center()+Vector2(x+6,side*(HALF_WIDTH-2.2)),Color("92c9b5"))
  for x in [-15,15]:
   var sign: Node3D=Node3D.new();sign.name="SoccerBankLane_%d_%d"%[side,x];party._world.add_child(sign)
   var at:=floor_at(center()+Vector2(x,side*HALF_WIDTH))
   _box(Vector3(4.5,.24,.36),at+Vector3.UP*.72,Color("92c9b5"),sign)
 for side in [-1,1]:
  var goal:=floor_at(center()+Vector2(side*HALF_LENGTH,0)); var color: Color=TEAM_COLORS[0 if side<0 else 1]
  for z in [-GOAL_HALF_WIDTH,GOAL_HALF_WIDTH]:
   _post(goal+Vector3(0,GOAL_HEIGHT*.5,z),Vector3(.20,GOAL_HEIGHT,.20),color)
   _box(Vector3(2.1,.07,.07),goal+Vector3(side,GOAL_HEIGHT,z),Color("e6e3d5"),party._world)
  _post(goal+Vector3(0,GOAL_HEIGHT,0),Vector3(.20,.20,GOAL_HALF_WIDTH*2+.2),color)
  for z in range(-5,6): _box(Vector3(.035,GOAL_HEIGHT,.035),goal+Vector3(side*2,GOAL_HEIGHT*.5,z),Color("dfdfd3"),party._world)
  for y in [.5,1.2,1.9,2.6,3.3]: _box(Vector3(.035,.035,GOAL_HALF_WIDTH*2),goal+Vector3(side*2,y,0),Color("dfdfd3"),party._world)
  _field_line(center()+Vector2(side*(HALF_LENGTH-8),-11),center()+Vector2(side*(HALF_LENGTH-8),11),color)
  for z in [-11,11]: _field_line(center()+Vector2(side*HALF_LENGTH,z),center()+Vector2(side*(HALF_LENGTH-8),z),color)
 if party._authority():
  var ball: RigidBody3D=toys().spawn_prop(BALL_ID,"ball",ball_start(),{"radius":BALL_RADIUS,"mass":1.5,"bounce":.40,"color":Color("f5eacb"),"grabbable":false})
  ball.linear_damp=.12; ball.physics_material_override.friction=.42; ball.collision_mask|=BALL_NET_LAYER
 var fx:=preload("res://party/soccer_fx.gd").new();fx.name="SoccerFX";fx.game=self;party._world.add_child(fx)
 _previous_ball=ball_start(); sync_visuals()
func _allowed(id: String) -> bool:
 return party._authority() and party.state.get("phase","")=="playing" and not party.state.get("circuit_paused",false) and not party.get_tree().paused and party.state.roster.has(id) and not party.state.roster[id].get("eliminated",false)
func action(id: String,which: String) -> bool:
 _ensure()
 if not _allowed(id): return true
 var rider: Node3D=party._riders().get(id); var row: Dictionary=party.state.roster[id]
 if not is_instance_valid(rider): return true
 if which=="rescue":
  if party._clock>=float(row.ready): row.kick_charging_at=-1.0;row.ready=party._clock+2; party._effect(id,"rescue",spawn(id,0),Vector2.ZERO)
  return true
 if which=="use_release":
  _release_kick(id,rider)
  return true
 if which!="use" or party._clock<float(row.ready) or float(party.state.team_game.reset)>0 or rider.get("party_locked")==true or float(rider.get("knock_t"))>0 or float(rider.get("_dive_t"))>0: return true
 var facing: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.global_basis.z))
 if not facing.is_finite() or facing.length_squared()<.1: return true
 _ensure_kick_row(row)
 if float(row.kick_charging_at)>=0 or row.kick_pending:return true
 row.kick_charging_at=float(party.state.elapsed);row.kick_aim=[facing.x,facing.y,facing.z]
 # CPUs choose an honest hold duration; human release edges use the same path.
 row.kick_auto_at=float(party.state.elapsed)+(MAX_CHARGE if not rider.get_meta("party_bot",false) else .42)
 return true
func _release_kick(id: String,rider: Node3D):
 var row: Dictionary=party.state.roster[id];var began:=float(row.get("kick_charging_at",-1))
 if began<0:return
 row.kick_charging_at=-1.0
 if not is_instance_valid(rider) or not _allowed(id) or float(party.state.team_game.reset)>0 or float(rider.get("knock_t"))>0 or float(rider.get("_dive_t"))>0:return
 var facing: Vector3=rider.get_meta("party_shot_aim",rider.get_meta("bot_aim",-rider.global_basis.z))
 if facing.is_finite() and facing.length_squared()>.1:row.kick_aim=[facing.x,facing.y,facing.z]
 row.kick_power=clampf((float(party.state.elapsed)-began)/MAX_CHARGE,0,1)
 row.kick_at=float(party.state.elapsed);row.kick_pending=true
 row.kick_seq=mini(MAX_EVENT_COUNTER,int(row.kick_seq)+1);row.kicks+=1;row.ready=party._clock+KICK.LENGTH+.04
 prepare_rider(rider,row)
func _kick_tick(id: String,rider: Node3D):
 var row: Dictionary=party.state.roster[id]
 if float(row.get("kick_charging_at",-1))>=0:
  if float(rider.get("knock_t"))>0 or float(rider.get("_dive_t"))>0:row.kick_charging_at=-1.0
  elif float(party.state.elapsed)>=float(row.get("kick_auto_at",INF)):_release_kick(id,rider)
 if not row.get("kick_pending",false) or float(party.state.elapsed)<float(row.kick_at)+KICK.CONTACT: return
 row.kick_pending=false
 var body:=soccer_body()
 if not is_instance_valid(body) or not body.position.is_finite() or not is_instance_valid(rider) or float(rider.get("knock_t"))>0 or float(rider.get("_dive_t"))>0 or float(party.state.team_game.reset)>0: return
 var pose: Node=rider.get_node_or_null("PartyKickPose")
 var foot: Vector3=pose.strike_point() if pose else rider.global_transform*Vector3(-.13,.45,-.90)
 if not foot.is_finite() or foot.distance_to(body.global_position)>BALL_RADIUS+.55 or rider.global_position.distance_to(body.global_position)>KICK_REACH: return
 var raw: Array=row.kick_aim; var facing:=Vector3(raw[0],raw[1],raw[2]); var horizontal:=Vector2(facing.x,facing.z)
 if not facing.is_finite() or horizontal.length_squared()<.01: return
 var goal:=Vector2(center().x+(HALF_LENGTH if team_of(id)==0 else -HALF_LENGTH),center().y)
 var assist: Vector2=(goal-Vector2(body.position.x,body.position.z)).normalized()
 var power:=clampf(float(row.get("kick_power",0)),0,1)
 var planar: Vector2=(horizontal.normalized()*.94+assist*.06).normalized()
 var profile:=kick_profile(power);var pace:=float(profile.speed)
 var lift: float=profile.lift+(clampf(facing.y,0,.7)*4.0 if profile.kind=="shot" else 0.0)
 var velocity:=Vector3(planar.x*pace,lift,planar.y*pace)
 if not toys().impulse_prop(BALL_ID,(velocity-body.linear_velocity)*body.mass): return
 var game: Dictionary=party.state.team_game
 _record_kick(id,str(profile.kind))
 game.ball_velocity=[velocity.x,velocity.z]; game.last_touch=id; game.kick_seq=mini(MAX_EVENT_COUNTER,int(game.get("kick_seq",0))+1)
 game.kick_at_world=[body.position.x,body.position.y,body.position.z]; game.kick_strength=clampf(velocity.length()/24,.25,1); row.kick_hits=int(row.get("kick_hits",0))+1
func _record_kick(id: String,kind: String):
 var game: Dictionary=party.state.team_game;var row: Dictionary=party.state.roster[id];var now:=float(party.state.elapsed)
 var prior:=str(game.get("last_kicker",""))
 if prior!="" and prior!=id and party.state.roster.has(prior) and team_of(prior)==team_of(id) and game.get("last_kick_kind","")=="pass" and now-float(game.get("last_kick_time",-99))<=5.0:
  var passer: Dictionary=party.state.roster[prior];passer.passes_completed=int(passer.get("passes_completed",0))+1
  game.assist_by=prior;game.assist_until=now+8.0;game.assist_team=team_of(id)
 elif prior!="" and party.state.roster.has(prior) and team_of(prior)!=team_of(id):game.assist_by=""
 row[kind+"_hits"]=int(row.get(kind+"_hits",0))+1
 game.last_kicker=id;game.last_kick_kind=kind;game.last_kick_time=now
 game["kicker_%d"%team_of(id)]=[id,now]
func ball_impact(at: Vector3,speed: float,other: Object):
 if not party._authority() or party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused or not at.is_finite() or not is_finite(speed): return
 if not is_instance_valid(other) or other is CharacterBody3D or speed<2.5: return
 var game: Dictionary=party.state.get("team_game",{}); var now:=float(party.state.get("elapsed",0))
 if game.is_empty() or float(game.get("reset",0))>0 or now<float(game.get("bounce_ready",0)): return
 game.bounce_seq=mini(MAX_EVENT_COUNTER,int(game.get("bounce_seq",0))+1); game.bounce_strength=clampf((speed-2.0)/20.0,.12,1.0); game.bounce_at=[at.x,at.y,at.z]; game.bounce_ready=now+.16
func _restart(delay: float,notice: String):
 var game: Dictionary=party.state.team_game; var at:=ball_start()
 toys().reset_prop(BALL_ID,at); game.ball=[at.x,at.y,at.z]; game.ball_velocity=[0.0,0.0]; game.reset=delay; game.notice=notice; _previous_ball=at
 game.last_touch="";game.last_kicker="";game.assist_by=""
 game.erase("kicker_0");game.erase("kicker_1") # credit never survives a kickoff
func _score(team: int):
 var game: Dictionary=party.state.team_game; game.scores[team]+=1; game.goal_seq=mini(MAX_EVENT_COUNTER,int(game.get("goal_seq",0))+1); game.goal_team=team
 game.goal_endpoint={}
 for id in party.state.roster: party.state.roster[id].points=int(game.scores[team_of(id)])
 var scorer:=_scorer(team)
 if scorer!="":
  var ball:=soccer_body()
  if is_instance_valid(ball) and ball.global_transform.is_finite():
   # One scored endpoint, never a recorded clip or remote rider animation.
   game.goal_endpoint={"round":int(party.state.round),"seq":int(game.goal_seq),"scorer":scorer,"ball_transform":ball.global_transform}
  party.state.roster[scorer].goals=int(party.state.roster[scorer].get("goals",0))+1
  if party.has_method("record_fun"):party.record_fun(scorer,"goal",1)
 var assist:=str(game.get("assist_by",""))
 if assist!="" and assist!=scorer and party.state.roster.has(assist) and int(game.get("assist_team",-1))==team and float(game.get("assist_until",0))>=float(party.state.elapsed):
  party.state.roster[assist].assists=int(party.state.roster[assist].get("assists",0))+1
 _restart(GOAL_KICKOFF,"Blue goal" if team==0 else "Gold goal")
 plays.kickoff_rush(1-team,GOAL_KICKOFF)
# The last toucher if they attack this goal; otherwise the scoring team's
# latest kicker, so a defender's brush near the line cannot erase the goal.
func _scorer(team: int) -> String:
 var game: Dictionary=party.state.team_game;var touch:=str(game.last_touch)
 if party.state.roster.has(touch) and team_of(touch)==team: return touch
 var kick: Variant=game.get("kicker_%d"%team,[])
 if kick is Array and kick.size()==2 and party.state.roster.has(str(kick[0])) and float(party.state.elapsed)-float(kick[1])<=SCORER_WINDOW: return str(kick[0])
 return ""
func tick(_dt: float,riders: Dictionary):
 _ensure()
 if not party._authority(): sync_visuals(); return
 if party.state.get("phase","")!="playing" or party.state.get("circuit_paused",false) or party.get_tree().paused: cancel_charges();sync_visuals(); return
 var game: Dictionary=party.state.team_game; game.reset=maxf(0,float(game.reset)-_dt)
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider):party.state.roster[id].kick_charging_at=-1.0;continue
  _kick_tick(id,rider)
  var offset:=Vector2(rider.position.x,rider.position.z)-center()
  if not rider.global_position.is_finite() or absf(offset.x)>HALF_LENGTH+9 or absf(offset.y)>HALF_WIDTH+9 or rider.position.y<floor_at(center()).y-6:
   party._effect(id,"rescue",spawn(id,0),Vector2.ZERO)
 if float(game.reset)>0:
  toys().reset_prop(BALL_ID,ball_start()); _previous_ball=ball_start()
 else: plays.tackle_tick(riders);_ball_tick(_dt,riders)
 sync_visuals()
func _ball_tick(_dt: float,riders: Dictionary):
 var body:=soccer_body()
 if not is_instance_valid(body): return
 var game: Dictionary=party.state.team_game; var at:=body.global_position; var previous:=_previous_ball
 if _dive_save(body,previous,at,riders):at=body.global_position
 for side in [-1,1]:
  var edge: float=center().x+side*HALF_LENGTH
  if (previous.x-edge)*side<=0 and (at.x-edge)*side>0:
   var crossing:=previous.lerp(at,clampf((edge-previous.x)/(at.x-previous.x),0,1))
   var floor: float=floor_at(Vector2(edge,center().y)).y
   if absf(crossing.z-center().y)<GOAL_HALF_WIDTH-BALL_RADIUS-.10 and crossing.y>floor+BALL_RADIUS*.5 and crossing.y<floor+GOAL_HEIGHT-BALL_RADIUS-.10:
    _score(1 if side<0 else 0); return
 var nearest:=2.3; var toucher:=""
 for id in party.state.roster:
  var rider: Node3D=riders.get(id)
  if not is_instance_valid(rider): continue
  var distance:=rider.position.distance_to(at)
  if distance<nearest and rider.velocity.length()>1: nearest=distance; toucher=id
 if toucher!="":
  game.last_touch=toucher
  var kicker:=str(game.get("last_kicker",""))
  if kicker!="" and party.state.roster.has(kicker) and team_of(toucher)!=team_of(kicker):game.last_kicker="";game.assist_by=""
 if not at.is_finite() or absf(at.x-center().x)>HALF_LENGTH+40 or absf(at.z-center().y)>HALF_WIDTH+40 or at.y<floor_at(center()).y-5:
  game.recoveries=int(game.get("recoveries",0))+1; _restart(.5,"Ball recovered"); return
 game.ball=[at.x,at.y,at.z]; game.ball_velocity=[body.linear_velocity.x,body.linear_velocity.z]; _previous_ball=at
func sync_visuals(_dt:=0.0):
 for id in markers:
  var rider: Node3D=party._riders().get(id)
  if is_instance_valid(markers[id]) and is_instance_valid(rider):
   markers[id].position=floor_at(Vector2(rider.position.x,rider.position.z))+Vector3.UP*.08
   var charge:=charge_info(id);markers[id].scale=Vector3.ONE*(1.0+float(charge.charge)*.30)

func _dive_save(body: RigidBody3D,previous: Vector3,at: Vector3,riders: Dictionary) -> bool:
 for id: String in party.state.roster:
  var rider: Node3D=riders.get(id);var row: Dictionary=party.state.roster[id]
  if not is_instance_valid(rider) or float(rider.get("_dive_t"))<=0 or float(row.get("save_ready",0))>float(party.state.elapsed) or not plays.in_save_zone(id,rider.global_position):continue
  var keeper:=rider.global_position+Vector3.UP*.55
  var pair:=Geometry3D.get_closest_points_between_segments(previous,at,keeper,keeper+rider.velocity.normalized()*.65)
  if pair.size()!=2 or pair[0].distance_to(pair[1])>BALL_RADIUS+.42:continue
  var attack:=1.0 if team_of(id)==0 else -1.0
  var away:=Vector2(attack,clampf((at.z-rider.global_position.z)*.5,-.65,.65)).normalized()
  var pace:=clampf(body.linear_velocity.length()*.8,11,19)
  var velocity:=Vector3(away.x*pace,4.1,away.y*pace)
  if not toys().impulse_prop(BALL_ID,(velocity-body.linear_velocity)*body.mass):continue
  body.global_position=pair[0]+Vector3(away.x,0,away.y)*.16
  row.save_ready=float(party.state.elapsed)+.9;row.saves=int(row.get("saves",0))+1
  var game: Dictionary=party.state.team_game;game.last_touch=id;game.kick_seq=mini(MAX_EVENT_COUNTER,int(game.get("kick_seq",0))+1)
  game.save_seq=mini(MAX_EVENT_COUNTER,int(game.get("save_seq",0))+1);game.save_at=[pair[0].x,pair[0].y+.6,pair[0].z];game.save_team=team_of(id)
  game.last_kicker="";game.assist_by=""
  game.kick_at_world=[at.x,at.y,at.z];game.kick_strength=.75
  game.notice="Diving save!";game.notice_until=float(party.state.elapsed)+1.0
  return true
 return false
func finished() -> bool: return plays.decided()
func team_score(team: int) -> float: return float(party.state.get("team_game",{}).get("scores",[0,0])[clampi(team,0,1)])
func ahead(a: String,b: String) -> bool: return team_score(team_of(a))>team_score(team_of(b))
func bot_goal(id: String,rider: Node3D) -> Vector3:
 _ensure()
 var ball: Vector3=_position(party.state.team_game.ball); var team:=team_of(id)
 var sign_x:=1 if team==0 else -1
 # Aim for the far post from the nearest opponent on the ball, so two CPUs
 # meeting at the ball do not kick it into each other forever (1v1 deadlock).
 var post:=0.0;var riders: Dictionary=party._riders()
 for other: String in party.state.roster:
  var rival: Node3D=riders.get(other) if team_of(other)!=team else null
  if is_instance_valid(rival) and rival.global_position.distance_to(ball)<3.0:post=-signf(rival.global_position.z-ball.z+.01)*GOAL_HALF_WIDTH*.65;break
 var aim: Vector3=(floor_at(center()+Vector2(sign_x*HALF_LENGTH,post))+Vector3.UP-ball).normalized(); rider.set_meta("bot_aim",aim)
 var direction:=Vector3(aim.x,0,aim.z).normalized()
 var approach:=ball-direction*1.65
 if Vector2(rider.position.x-approach.x,rider.position.z-approach.z).length()<.80 and rider.position.distance_to(ball)<KICK_REACH-.2: action(id,"use")
 var mates: Array=party.state.roster.keys().filter(func(other): return team_of(str(other))==team)
 mates.sort_custom(func(a,b):
  var aa: Node3D=party._riders().get(a); var bb: Node3D=party._riders().get(b)
  return aa.position.distance_squared_to(ball)<bb.position.distance_squared_to(ball) if aa and bb else str(a)<str(b))
 # The closest two attack; the farthest of three keeps goal. Anyone near an
 # opposing carrier may commit to a slide tackle.
 var defence: Vector3=plays.bot_defend(id,rider,ball,mates)
 if defence.is_finite(): return defence
 return approach
func guidance_target(_id: String) -> Dictionary: return {"at":_position(party.state.team_game.ball),"label":"BALL","color":Color("f5eacb")}
static func launch_xz(_kind: String,_course: String,_round: int) -> Vector2: return CENTER
func overtime() -> float: return plays.overtime() if party._authority() else 0.0
## Shared line under the team score: the goal / kickoff notice while the ball is held.
func hud_notice() -> String:
 var game: Dictionary=party.state.get("team_game",{})
 return "GOAL · "+str(game.get("notice","Kickoff")) if float(game.get("reset",0))>0 else ""
## Per-seat HUD line (the hub prefers this over status(), which is the shared scoreboard line).
func rider_status(id: String) -> String:
 var team:=team_of(id)
 return ("Blue" if team==0 else "Gold")+" · %d goals" % int(party.state.get("team_game",{}).get("scores",[0,0])[team])
func status(_id: String) -> String:
 var score: Array=party.state.team_game.scores
 return "Blue %d · Gold %d%s" % [int(score[0]),int(score[1])," · GOLDEN GOAL" if party.state.team_game.get("overtime",false) else ""]
func camera_points() -> Array:
 return [party._ground(center()+Vector2(-HALF_LENGTH,-HALF_WIDTH)),party._ground(center()+Vector2(HALF_LENGTH,HALF_WIDTH))+Vector3.UP*4]
