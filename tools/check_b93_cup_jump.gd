extends "res://../tools/check_b81_party_ui.gd"
# b93 Cup "Story building-hop" feel: with Jump stacks at 3, every ride can leave
# the street beside a rooftop run at speed and land on its 6.4 m roof with a hop
# and air hops (no ramp, no awning). Real Player capsule + ride model per vehicle.
#   tools/run_check.sh --timeout=600 check_b93_cup_jump
const RULES=preload("res://party/vehicle_rules.gd")
const ROUTES=preload("res://party/racing_routes.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not value)
 print("CUP93_JUMP ","PASS " if value else "FAIL ",label,"" if value else " "+str(detail))

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(1);party.name="Party"
 for course in ["unity","downtown","falls"]:
  for vehicle in RULES.RACE_CHOICES:await mount(course,vehicle)
 await clear();print("CUP93_JUMP_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)

func mount(course: String,vehicle: String):
 party.start_round("greenville_race",course,{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","vehicle":vehicle,"difficulty":"hard"}],"items":false})
 freeze();party._prepare();freeze()
 var count:=0
 while party.state.phase=="countdown" and count<400:
  party._physics_process(1.0/60);count+=1
 var game: RefCounted=party._game_module();var track: Node=game._venue.track
 main.me().position+=Vector3(40,0,40);party.state.roster["1"].eliminated=true
 var cpu: Node3D=party._bots.actors.values()[0];var id:=str(cpu.name);var row: Dictionary=party.state.roster[id]
 row.race.power={"speed":0,"sprint":0,"jump":3};party._prepare()
 # The first 6.4 m block of a run with a ramp: approach it on the street beside.
 var target: Dictionary={}
 for element: Dictionary in track.roofs:
  if element.kind=="block" and absf(float(element.h1)-6.4)<.05 and int(element.get("gate",0))==0:target=element;break
 var side:=float(target.side);var start:=float(target.start)+2.0
 var street:=-side*1.5;var roof_lane:=side*(ROUTES.ROOF_INNER+ROUTES.ROOF_OUTER)*.5
 var forward: Vector3=game.forward_at(start-10.0)
 var at: Vector3=game.at_distance(start-10.0)+Vector3.UP.cross(forward)*street
 cpu.global_position=at+Vector3.UP*.3;cpu.rotation=Vector3(0,atan2(-forward.x,-forward.z),0);cpu.velocity=forward*24.0;cpu.speed=24.0
 if cpu.race_kart!=null:cpu.race_kart.planar=Vector2(forward.x,forward.z)*24.0;cpu.race_kart.expect=Vector2.INF;cpu.race_kart.locked_before=false
 var hold:=0.0;var landed_high:=false;var best:=0.0;var clear_at:=-1.0;var from_along:=-1.0
 # move_and_slide uses the engine's physics delta: step from inside a physics frame.
 await physics_frame
 for frame in 260:
  var hit: Dictionary=track.nearest(Vector2(cpu.global_position.x,cpu.global_position.z))
  var cursor:=float(hit.along);var base: Vector3=hit.at
  var road: float=track._road_y(Vector2(cpu.global_position.x,cpu.global_position.z))
  var above:=cpu.global_position.y-(road if is_finite(road) else base.y);best=maxf(best,above)
  if from_along<0.0:from_along=cursor
  if clear_at<0.0 and above>=6.4+.6:clear_at=cursor-from_along
  # Follow the run's roof side (a run may leap across the street).
  var here_side: float=track.roof_side(cursor+6.0)
  var want:=(here_side if here_side!=0.0 else side)*absf(roof_lane) if above>5.6 else street
  var goal: Vector3=game.at_distance(cursor+10.0)+Vector3.UP.cross(game.forward_at(cursor+10.0))*want
  var aim:=goal-cpu.global_position;var error:=wrapf(atan2(-aim.x,-aim.z)-cpu.rotation.y,-PI,PI)
  cpu._previous_controls=cpu.controls.duplicate();cpu.controls={"move_forward":1.0,"move_left":maxf(0,clampf(error*2,-1,1)),"move_right":maxf(0,-clampf(error*2,-1,1))}
  # Hop at once, then air-hop each time the climb fades, holding each press.
  if hold>0.0:cpu.controls.jump=1.0;hold-=1.0/60
  elif float(cpu._previous_controls.get("jump",0))<.5 and above<7.4 and (cpu.grounded() or cpu.velocity.y<1.5) and int(cpu.air_hops_used)<int(cpu.air_hops_max):
   cpu.controls.jump=1.0;hold=.3
  cpu._physics_process_body(1.0/60);party._physics_process(1.0/60)
  if OS.get_cmdline_user_args().has("--debug") and vehicle=="ebike" and course=="unity" and frame<8:
   var hits: Array=[]
   for c in cpu.get_slide_collision_count():hits.append([str(cpu.get_slide_collision(c).get_collider().name),cpu.get_slide_collision(c).get_normal()])
   print("JDBG2 f=",frame," pos=",cpu.global_position," vel=",cpu.velocity," hits=",hits," step=",cpu._step_smooth," carry=",cpu.contact.over_top if cpu.get("contact") else null)
  if OS.get_cmdline_user_args().has("--debug") and course=="downtown" and vehicle=="bike" and frame%6==0:print("JDBG f=",frame," off=",snappedf(float(hit.offset),.1)," along=",snappedf(cursor,.1)," roofh=",game.roof_height(cursor,float(hit.offset))," above=",snappedf(above,.01)," vy=",snappedf(cpu.velocity.y,.1)," gr=",cpu.grounded()," hops=",cpu.air_hops_used,"/",cpu.air_hops_max," jump=",cpu.controls.get("jump",0)," v=",snappedf(Vector2(cpu.velocity.x,cpu.velocity.z).length(),.1)," locked=",cpu.party_locked," knock=",cpu.knock_t)
  # Landing on any roof tier of the run counts (it may climb past the first block).
  if frame>20 and cpu.grounded() and above>5.9 and float(game.roof_height(cursor,float(hit.offset)))>5.9:landed_high=true;break
 print("CUP93_JUMP_ROW ",course," ",vehicle," hops=",cpu.air_hops_max," peak=",snappedf(best,.01)," clears_7m_after=",snappedf(clear_at,.1)," landed_scripted=",landed_high)
 # Clearing the 6.4 m roof edge (+0.6 m) within 45 m of street riding means a
 # Jump-3 rider can hop up almost anywhere along a 60-120 m run.
 check(clear_at>0.0 and clear_at<=45.0,"%s %s with Jump 3 hops from the street above the 6.4 m roof line within 45 m"%[course,vehicle],{"peak":best,"after_m":clear_at})
 party.stop_round();await frames(2)
