extends SceneTree
# b93 Cup ride model, stepped headless without a scene (party/racing_kart.gd,
# racing_power.gd): step response, sprint meter, power stacks (speed/sprint/jump
# escalation, knock-loose), air control, downhill, wall ride, fence scrape,
# landing, start timing, presentation hint, and keyboard (digital)
# vs stick (analog) steering through the same corners.
#   tools/run_check.sh check_b93_cup_kart
const KART=preload("res://party/racing_kart.gd")
const HANDLING=preload("res://party/racing_handling.gd")
const RULES=preload("res://party/vehicle_rules.gd")
const POWER=preload("res://party/racing_power.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0

func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok)
 print("CUP_KART ","PASS " if ok else "FAIL ",label,"" if ok else " "+str(detail))

func stats(vehicle:="bike") -> Dictionary:return RULES.race_profile(vehicle)

func run_straight(kart: RefCounted,s: Dictionary,seconds: float,throttle:=1.0,yaw:=0.0,top:=-1.0) -> float:
 var t:=0.0
 while t<seconds:
  yaw+=kart.step(yaw,throttle,0.0,false,true,s.speed if top<0 else top,s.accel,s,Vector3.UP,s.mode,DT);t+=DT
 return yaw

func cruising(s: Dictionary,speed: float) -> RefCounted:
 var kart:=KART.new();kart.locked_before=false;kart.planar=Vector2(0,-speed);return kart

func _init():
 var s:=stats()
 # 1. Pickup: each ride reaches 90% of its cruise in a sensible time.
 for vehicle in RULES.RACE_CHOICES:
  var r:=stats(vehicle);var kart:=KART.new();kart.locked_before=false;var t:=0.0;var yaw:=0.0
  while kart.planar.length()<float(r.speed)*.9 and t<8.0:
   yaw+=kart.step(yaw,1.0,0.0,false,true,r.speed,r.accel,r,Vector3.UP,r.mode,DT);t+=DT
  check(t>.6 and t<3.2,vehicle+" reaches 90% cruise in 0.6-3.2 s",t)
  print("CUP_KART_PICKUP ",vehicle," t90=",snappedf(t,.01))
 # 2. Grip step response: yaw rate settles to the handling rate, slip stays small.
 var kart:=cruising(s,18.0);var yaw:=0.0;var max_slip:=0.0;var rate:=0.0
 for i in 60:
  var turn: float=kart.step(yaw,1.0,1.0,false,true,s.speed,s.accel,s,Vector3.UP,s.mode,DT);yaw+=turn;rate=turn/DT;max_slip=maxf(max_slip,absf(kart.slip))
 var expected: float=HANDLING.turn_rate(s.turn,kart.planar.length(),1.0,true)
 check(absf(rate-expected)/expected<.08,"full grip steer settles at the handling yaw rate",[rate,expected])
 check(max_slip<deg_to_rad(9),"gripping corner keeps a small slip angle (weight, not a slide)",rad_to_deg(max_slip))
 check(kart.planar.length()>17.0,"gripping corner keeps speed",kart.planar.length())
 var ramp_kart:=cruising(s,18.0);ramp_kart.step(0.0,1.0,1.0,false,true,s.speed,s.accel,s,Vector3.UP,s.mode,DT)
 check(ramp_kart.steer>.05 and ramp_kart.steer<.2,"a single-frame key tap is a partial steer (ramped)",ramp_kart.steer)
 # 3. Sprint meter (Reedy Rides sprint): raises the ceiling, drains, refills.
 var runner:=cruising(s,float(s.speed));var sy:=0.0;var peak:=0.0;var t:=0.0
 var stats_p:=s.duplicate();POWER.apply(stats_p,POWER.empty())
 while t<3.0:
  sy+=runner.step(sy,1.0,0.0,true,true,stats_p.speed,stats_p.accel,stats_p,Vector3.UP,s.mode,DT);t+=DT;peak=maxf(peak,runner.planar.length())
 check(peak>float(s.speed)*1.15,"holding Sprint lifts the ride well past cruise",peak)
 check(runner.sprint_time>KART.SPRINT_SECONDS*.9 and runner.sprint_time<KART.SPRINT_SECONDS*1.1,"a tier-0 meter lasts ~%.1f s"%KART.SPRINT_SECONDS,runner.sprint_time)
 var refill_t:=0.0
 while runner.sprint<1.0 and refill_t<10.0:runner.step(sy,1.0,0.0,false,true,stats_p.speed,stats_p.accel,stats_p,Vector3.UP,s.mode,DT);refill_t+=DT
 check(refill_t>3.0 and refill_t<6.0,"the meter refills in a few seconds off the button",refill_t)
 var maxed:=s.duplicate();POWER.apply(maxed,{"speed":3,"sprint":3,"jump":3})
 var fast:=cruising(s,float(maxed.speed));var fy:=0.0;var top_speed:=0.0;t=0.0
 while t<6.0:fy+=fast.step(fy,1.0,0.0,true,true,maxed.speed,maxed.accel,maxed,Vector3.UP,s.mode,DT);t+=DT;top_speed=maxf(top_speed,fast.planar.length())
 print("CUP_KART_MAXED speed=",snappedf(float(maxed.speed),.1)," sprint_peak=",snappedf(top_speed,.1)," meter_s=",snappedf(fast.sprint_time,.1)," hops=",maxed.hops," reach_m=",snappedf(POWER.reach(maxed.hop_scale,maxed.hops),.1))
 check(top_speed>30.0 and top_speed<KART.SPEED_CAP,"maxed stacks sprint like a maxed Story rider (30+ m/s) under the cap",top_speed)
 check(fast.sprint_time>5.0,"Sprint tier 3 roughly triples the meter",fast.sprint_time)
 check(POWER.reach(maxed.hop_scale,maxed.hops)>9.0 and POWER.reach(s.hop_scale,s.hops)>4.0,"Jump stacks reach rooftop heights (base >4 m, maxed >9 m)",[POWER.reach(s.hop_scale,s.hops),POWER.reach(maxed.hop_scale,maxed.hops)])
 # Power stacks escalate per lap and a Popper knocks the highest loose.
 check(POWER.lap_cap(1,2)==5 and POWER.lap_cap(2,2)==9 and POWER.lap_cap(1,3)==3 and POWER.lap_cap(3,3)==9,"stack caps escalate lap by lap")
 var power:=POWER.empty();var got:=POWER.grant(power,"speed",9,1)
 check(got.size()==2 and power.speed==1 and POWER.total(power)==2,"a bonus grab raises a second stack",power)
 check(POWER.knock(power)!="" and POWER.total(power)==1,"a hit knocks one stack loose",power)
 # Air control: boards swing their line in the air more than an e-bike.
 var swings: Array=[]
 for vehicle in ["ebike","skates"]:
  var r:=stats(vehicle);var k:=cruising(r,18.0);k.grounded=false;var y:=0.0
  for i in 30:y+=k.step(y,1.0,1.0,false,false,r.speed,r.accel,r,Vector3.UP,r.mode,DT)
  swings.append(absf(atan2(-k.planar.x,-k.planar.y)))
 check(swings[1]>swings[0]*1.5,"skates steer their line in the air far better than an e-bike",swings)
 # Downhill: the soapbox gains on a slope.
 var slope:=Vector3(0,.97,-.24).normalized()
 var gains: Array=[]
 for vehicle in ["bike","cart"]:
  var r:=stats(vehicle);var k:=cruising(r,float(r.speed));var y:=0.0
  for i in 180:y+=k.step(y,1.0,0.0,false,true,r.speed,r.accel,r,slope,r.mode,DT)
  gains.append(k.planar.length()-float(r.speed))
 check(gains[1]>gains[0]+2.0,"the soapbox is a downhill rocket",gains)
 # 4. Slide recovery: countersteer realigns faster than letting go.
 var times: Array=[]
 for counter in [false,true]:
  var k:=cruising(s,16.0);k.planar=Vector2(9.0,-14.0);var yy:=0.0;var tt:=0.0
  while tt<3.0:
   yy+=k.step(yy,1.0,-1.0 if counter else 0.0,false,true,s.speed,s.accel,s,Vector3.UP,s.mode,DT);tt+=DT
   if absf(k.slip)<deg_to_rad(4):break
  times.append(tt)
 check(times[1]<times[0],"countersteer catches a slide sooner",times)
 # 5. Fence scrape: glancing keeps most speed, head-on deflects instead of stopping.
 var wall:=Vector2(1,0)
 var glance:=KART.new();glance.planar=Vector2(-20*sin(deg_to_rad(15)),-20*cos(deg_to_rad(15)))
 var nudge:=glance.scrape_wall(glance.planar,wall,atan2(-glance.planar.x,-glance.planar.y))
 check(glance.planar.length()>18.0 and glance.planar.dot(wall)>=0,"glancing fence contact keeps >90% and leaves the wall",glance.planar)
 var head:=KART.new();head.planar=Vector2(-20,0)
 nudge=head.scrape_wall(head.planar,wall,atan2(20.0,0.0))
 check(head.planar.length()>7.0 and absf(head.planar.y)>6.0,"head-on fence hit deflects along the fence, no dead stop",head.planar)
 var angled:=KART.new();angled.planar=Vector2(-20*sin(deg_to_rad(45)),-20*cos(deg_to_rad(45)))
 nudge=angled.scrape_wall(angled.planar,wall,atan2(-angled.planar.x,-angled.planar.y))
 check(angled.planar.length()<19.0 and angled.planar.length()>9.0 and absf(nudge)>.05,"a 45° hit costs speed and turns the nose along the wall",[angled.planar.length(),nudge])
 var grind:=KART.new();grind.planar=angled.planar;var plain:=KART.new()
 var before45:=Vector2(-20*sin(deg_to_rad(25)),-20*cos(deg_to_rad(25)))
 grind.scrape_wall(before45,wall,0.0,1.8);plain.scrape_wall(before45,wall,0.0,1.0)
 check(grind.planar.length()>plain.planar.length()+.5,"skates/longboard wall-ride keeps more speed along a wall",[grind.planar.length(),plain.planar.length()])
 # 6. Landing square keeps momentum; landing crossed loses some.
 for angle: float in [.3,1.3]:
  var k:=cruising(s,20.0);k.grounded=false;var heading:=angle
  k.step(heading,0.0,0.0,false,true,s.speed,s.accel,s,Vector3.UP,s.mode,DT)
  if angle<.6:check(k.planar.length()>19.5 and absf(k.slip)<.01,"landing within the window keeps all speed on the new heading",k.planar.length())
  else:check(absf(k.slip)>.3,"landing badly crossed is a slide, not a free redirect",k.slip)
 # 8. Start timing.
 var cases: Dictionary={"rocket":.3,"":.9,"stall":2.0}
 for expected_kind: String in cases:
  var k:=KART.new();var h:=0.0
  while h<float(cases[expected_kind]):k.hold_start(1.0,DT);h+=DT
  check(k.resolve_start(1.0)==expected_kind,"holding throttle %.1f s into GO -> %s"%[cases[expected_kind],expected_kind if expected_kind!="" else "plain start"])
 var late:=KART.new();late.hold_start(0.0,DT)
 check(late.resolve_start(1.0)=="pending" and late.late_start(1.0,DT) and late.turbo>0,"pressing right on GO earns the small start")
 var stalled:=KART.new();var hh:=0.0
 while hh<2.0:stalled.hold_start(1.0,DT);hh+=DT
 stalled.resolve_start(1.0);run_straight(stalled,s,.5)
 check(stalled.planar.length()<.5,"a stall holds the rider briefly",stalled.planar.length())
 # 9. Replicated hint keeps every `motion_hint.y > .5` reader correct.
 var ok:=true
 for code in range(0,KART.HINT_TURBO+1):
  for ground: float in [0.0,1.0]:
   var y_hint:=ground+code*KART.HINT_STEP
   ok=ok and ((y_hint>.5)==(ground>.5)) and KART.code_of(y_hint)==code
 check(ok,"drift hint round-trips without changing grounded")
 # 10. Digital keys vs analog stick through the same corners.
 for radius: float in [18.0,32.0,60.0]:
  var analog:=corner_run(s,radius,false);var digital:=corner_run(s,radius,true)
  print("CUP_KART_CORNER r=",radius," analog=",analog," digital=",digital)
  check(analog.done and digital.done,"both inputs complete a %d m bend"%radius,[analog,digital])
  check(digital.max_error<2.6 and analog.max_error<2.6,"both stay within 2.6 m of a %d m line"%radius,[analog.max_error,digital.max_error])
  check(absf(digital.time-analog.time)/analog.time<.06,"keyboard is within 6%% of the stick on a %d m bend"%radius,[analog.time,digital.time])
 print("CUP_KART_RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)

## Drive a 120° arc of `radius` joined by straights with a simple pursuit
## controller: analog proportional steer, or digital full presses (keys).
func corner_run(s: Dictionary,radius: float,digital: bool) -> Dictionary:
 var kart:=cruising(s,14.0);var yaw:=0.0;var at:=Vector2.ZERO
 var center:=Vector2(-radius,-20.0);var arc:=deg_to_rad(120.0)
 var t:=0.0;var max_error:=0.0;var done:=false
 var speed_cap:=sqrt(HANDLING.grip(s.turn)*.8*radius)
 while t<30.0:
  # Path: straight up -Z to (0,-20), arc left around `center`, straight out.
  var rel:=at-center;var angle:=atan2(-rel.y,rel.x)
  var target:=Vector2.ZERO;var error:=0.0
  if at.y>-20.0:error=absf(at.x);target=Vector2(0,at.y-8.0)
  elif angle>=-.001 and angle<=arc:
   error=absf(rel.length()-radius)
   var ahead:=angle+8.0/radius;target=center+Vector2(cos(ahead),-sin(ahead))*radius
  else:
   var exit:=center+Vector2(cos(arc),-sin(arc))*radius;var exit_dir:=Vector2(-sin(arc),-cos(arc))
   var along:=(at-exit).dot(exit_dir);var normal:=Vector2(exit_dir.y,-exit_dir.x)
   error=absf((at-exit).dot(normal));target=exit+exit_dir*(along+8.0)
   if along>25.0:done=true;break
  max_error=maxf(max_error,error)
  var desired:=atan2(-(target-at).x,-(target-at).y);var err:=wrapf(desired-yaw,-PI,PI)
  var steer:=clampf(err*2.2,-1,1)
  if digital:steer=0.0 if absf(err)<.03 else signf(err)
  var throttle:=1.0 if kart.planar.length()<speed_cap else 0.0
  yaw+=kart.step(yaw,throttle,steer,false,true,s.speed,s.accel,s,Vector3.UP,s.mode,DT)
  at+=kart.planar*DT;t+=DT
 return {"done":done,"time":snappedf(t,.01),"max_error":snappedf(max_error,.01)}
