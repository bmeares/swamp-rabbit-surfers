extends SceneTree
# Bake the Duck Derby river corridor from the real world (writes game/data/party_duck_derby.json).
#   tools/run_check.sh --timeout=600 bake_duck_derby_course -- --write
# Sources: world.json's Reedy centreline (main.wj.river), the river ribbon's water level
# (Interact swim.still_water_at, i.e. world_builder.river_level + Y.river), and inside Falls Park
# the authored falls_core.glb water strip (swim._pool_profile: local z, surface y, bank x range)
# under the live falls transform. Without --write it only prints the summary.
const OUT:="res://data/party_duck_derby.json"
const SPACING:=2.0
const ARC_FROM:=600.0      # world.json arc length of the Reedy line upstream of the RiverPlace steps
const START_WORLD:=Vector2(-90.5,-146.5) # the start boom: RiverPlace, below the river steps
const ARC_TO:=1040.0       # a little past the Liberty Bridge pool run-out
const START_AT:=18.0       # course s of the start boom (behind it: the toss pen)
const FINISH_WORLD:=Vector2(30.0,147.9) # floating banner a little way below the plunge pool
const RIVER_HALF:=6.4      # inside the 14 m ribbon (swim.RIVER_HALF 7)
const CORE_MARGIN:=.6
const MIN_HALF:=3.3        # never narrower than four ducks abreast
const GROUND_CLEAR:=.22    # derby water stays this far over the channel floor terrain
var main: Node
var lifted:=0
var worst_lift:=0.0
## The city river ribbon's drawn water level at xz (NAN where the ribbon is not drawn: a street's fill, Falls Park).
func drawn_level(world: Node,line: Array,xz: Vector2) -> float:
 if not world.has_method("river_water_y"): return NAN
 var best:=INF;var a:=Vector2.ZERO;var b:=Vector2.ZERO
 for i in line.size()-1:
  var p:=Vector2(line[i][0],line[i][1]);var q:=Vector2(line[i+1][0],line[i+1][1])
  var d:=xz.distance_to(Geometry2D.get_closest_point_to_segment(xz,p,q))
  if d<best: best=d;a=p;b=q
 if best>6.0 or a.distance_to(b)<.05: return NAN
 if world._in_falls(xz) or world._falls_upstream_bank((a+b)*.5) or world._in_falls((a+b)*.5) or world.river_piece_cut(a,b,xz,2.0): return NAN
 return world.river_water_y(a,b,xz)
func _initialize(): call_deferred("run")
func catmull(points: Array,t: float) -> Vector2:
 var n:=points.size();var i:=clampi(int(floor(t)),0,n-2);var u:=t-i
 var p0: Vector2=points[maxi(0,i-1)];var p1: Vector2=points[i];var p2: Vector2=points[i+1];var p3: Vector2=points[mini(n-1,i+2)]
 return .5*((2*p1)+(-p0+p2)*u+(2*p0-5*p1+4*p2-p3)*u*u+(-p0+3*p1-3*p2+p3)*u*u*u)
func run():
 load("res://world/env.gd").save_quality("Basic")
 main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main; await process_frame; main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 var world: Node=main.get_node("World")
 var ix: Node=root.get_node("Interact");ix._bind()
 var swim: Node=ix.swim
 var falls: Transform3D=world.falls
 var line: Array=[]
 for l in main.wj.river:
  if l.size()>line.size(): line=l
 # 1. the raw line between ARC_FROM and ARC_TO, densified by Catmull-Rom.
 var raw: Array=[];var arc:=0.0;var prev:=Vector2.INF
 for p in line:
  var at:=Vector2(p[0],p[1])
  if prev.is_finite(): arc+=at.distance_to(prev)
  prev=at
  if arc>=ARC_FROM-60 and arc<=ARC_TO+60: raw.append(at)
 var dense: Array=[]
 for i in raw.size()-1:
  for k in 8: dense.append(catmull(raw,i+k/8.0))
 dense.append(raw[-1])
 # 2. resample at SPACING, from the point nearest ARC_FROM.
 var acc: Array=[0.0]
 for i in range(1,dense.size()): acc.append(float(acc[-1])+dense[i].distance_to(dense[i-1]))
 var origin:=0.0;var nearest:=INF
 for i in dense.size():
  if (dense[i] as Vector2).distance_to(START_WORLD)<nearest: nearest=(dense[i] as Vector2).distance_to(START_WORLD);origin=float(acc[i])-START_AT
 var samples: Array=[]
 var s:=origin
 var j:=0
 while s<=float(acc[-1])-50.0 and samples.size()<2000:
  while j<acc.size()-2 and float(acc[j+1])<s: j+=1
  var t:=(s-float(acc[j]))/maxf(.0001,float(acc[j+1])-float(acc[j]))
  samples.append(dense[j].lerp(dense[j+1],t));s+=SPACING
 # 3. inside the Falls Park core follow the authored water strip.
 var points: Array=[]
 var core_blend:=func(local: Vector3) -> float: return clampf((40.0-absf(local.z))/6.0,0,1)
 for i in samples.size():
  var xz: Vector2=samples[i]
  var local: Vector3=falls.affine_inverse()*Vector3(xz.x,falls.origin.y,xz.y)
  var y:=NAN;var hl:=RIVER_HALF;var hr:=RIVER_HALF;var centre:=xz
  if absf(local.x)<62 and absf(local.z)<40 and swim._pool_profile.size()>2:
   var row:=Vector4.ZERO
   var lo:=0;var hi: int=swim._pool_profile.size()-1
   while hi-lo>1:
    var mid: int=(lo+hi)/2
    if swim._pool_profile[mid].x<=local.z: lo=mid
    else: hi=mid
   var a: Vector4=swim._pool_profile[lo];var b: Vector4=swim._pool_profile[hi]
   row=a.lerp(b,(local.z-a.x)/maxf(.0001,b.x-a.x))
   var w: float=core_blend.call(local)
   var mid_world: Vector3=falls*Vector3((row.z+row.w)*.5,row.y,local.z)
   centre=xz.lerp(Vector2(mid_world.x,mid_world.z),w)
   y=lerpf(float(swim.still_water_at(xz).surface) if is_finite(float(swim.still_water_at(xz).surface)) else mid_world.y,mid_world.y,w)
   var half_strip:=maxf(2.6,(row.w-row.z)*.5-CORE_MARGIN)
   hl=lerpf(RIVER_HALF,half_strip,w);hr=hl
  else:
   var q: Dictionary=swim.still_water_at(xz)
   y=float(q.surface) if is_finite(float(q.surface)) else NAN
   # b93: ONE river. Where the city draws its river ribbon the derby surface IS that ribbon's water
   # level at this point (world_builder.river_water_y, what the mesh is built from); swim's value is a
   # lerp between a segment's two ends. The terrain now carries the channel through the Main Street
   # arch (terrain._carve_river_spans), so nothing is lifted over a hump there any more.
   var drawn:=drawn_level(world,line,xz)
   if is_finite(drawn): y=drawn  # (NAN inside Falls Park / the authored approach: those keep swim's level)
   # As before: the whole corridor floats clear of the channel floor (no duck in the ground). Through the arch this
   # is now the carved bed + GROUND_CLEAR, within a few cm of the city's ribbon; it used to be a 1.2 m hump.
   var f2: Vector2=(samples[mini(i+1,samples.size()-1)]-samples[maxi(i-1,0)]).normalized()
   var n2:=Vector2(-f2.y,f2.x);var top:=-INF
   for off in [-5.5,-4.0,-2.5,-1.0,0.0,1.0,2.5,4.0,5.5]:
    var g: float=world.terrain.height(xz.x+n2.x*off,xz.y+n2.y*off)
    if is_finite(g): top=maxf(top,g)
   if is_finite(top) and is_finite(y) and top+GROUND_CLEAR>y:
    lifted+=1;worst_lift=maxf(worst_lift,top+GROUND_CLEAR-y)
    if top+GROUND_CLEAR-y>.3:print("DUCK_BAKE lift ",snappedf(top+GROUND_CLEAR-y,.01)," at ",xz," city water=",snappedf(y,.01)," floor=",snappedf(top,.01))
    y=top+GROUND_CLEAR
   # Narrow the corridor where the drawn banks rise out of the water (no duck on the grass).
   if is_finite(y):
    for side in [-1.0,1.0]:
     var reach:=RIVER_HALF
     var off:=2.0
     while off<=RIVER_HALF:
      var g: float=world.terrain.height(xz.x+n2.x*off*side,xz.y+n2.y*off*side)
      if is_finite(g) and g>y-.04: reach=off-.6;break
      off+=.5
     if side<0: hl=clampf(reach,MIN_HALF,RIVER_HALF)
     else: hr=clampf(reach,MIN_HALF,RIVER_HALF)
  points.append([centre,y,hl,hr])
 # fill any NaN surface by neighbours
 for i in points.size():
  if not is_finite(float(points[i][1])):
   for d in range(1,20):
    if i-d>=0 and is_finite(float(points[i-d][1])): points[i][1]=points[i-d][1];break
    if i+d<points.size() and is_finite(float(points[i+d][1])): points[i][1]=points[i+d][1];break
 # Smooth the lifted levels: a running max over +-8 m, outside the authored core and never across a real drop.
 var raw_y: Array=points.map(func(p): return float(p[1]))
 for i in points.size():
  var local: Vector3=falls.affine_inverse()*Vector3((points[i][0] as Vector2).x,falls.origin.y,(points[i][0] as Vector2).y)
  if absf(local.x)<62 and absf(local.z)<40: continue
  var top:=-INF
  for k in range(maxi(0,i-4),mini(points.size(),i+5)): top=maxf(top,float(raw_y[k]))
  if top-float(raw_y[i])<1.2: points[i][1]=top
 # 4. re-measure arc length after the core override and resample once more.
 var cs: Array=[0.0]
 for i in range(1,points.size()): cs.append(float(cs[-1])+(points[i][0] as Vector2).distance_to(points[i-1][0]))
 var out: Array=[];s=0.0;j=0
 while s<=float(cs[-1]):
  while j<cs.size()-2 and float(cs[j+1])<s: j+=1
  var t:=clampf((s-float(cs[j]))/maxf(.0001,float(cs[j+1])-float(cs[j])),0,1)
  var c: Vector2=(points[j][0] as Vector2).lerp(points[j+1][0],t)
  out.append([snappedf(c.x,.01),snappedf(lerpf(points[j][1],points[j+1][1],t),.01),snappedf(c.y,.01),snappedf(lerpf(points[j][2],points[j+1][2],t),.01),snappedf(lerpf(points[j][3],points[j+1][3],t),.01)]);s+=SPACING
 # 5. marks: lip (first sample whose surface falls > .9 m over the next 6 m), base (pool level reached), finish.
 var lip:=-1.0;var base:=-1.0;var finish:=-1.0;var best:=INF
 for i in out.size()-3:
  var drop: float=float(out[i][1])-float(out[i+3][1])
  if lip<0 and i*SPACING>START_AT+120 and drop>.9: lip=i*SPACING
 var pool_y:=INF
 for i in out.size():
  var local: Vector3=falls.affine_inverse()*Vector3(float(out[i][0]),0,float(out[i][2]))
  if local.z< -2 and absf(local.z)<40: pool_y=minf(pool_y,float(out[i][1])+.25)
 for i in out.size():
  if lip>=0 and i*SPACING>lip and base<0 and float(out[i][1])<=pool_y: base=i*SPACING
  var d:=Vector2(float(out[i][0]),float(out[i][2])).distance_to(FINISH_WORLD)
  if d<best: best=d;finish=i*SPACING
 # Falls Park core: the authored falls_core.glb water strip (the derby draws its own ribbon elsewhere).
 var core_in:=-1.0;var core_out:=-1.0
 for i in out.size():
  var local: Vector3=falls.affine_inverse()*Vector3(float(out[i][0]),falls.origin.y,float(out[i][2]))
  if absf(local.x)<62 and absf(local.z)<38:
   if core_in<0: core_in=i*SPACING
   core_out=i*SPACING
 # 6. toss line-up: the walkable bank next to the start, on whichever side has ground.
 var bank: Array=[];var side_score:={-1.0:0,1.0:0};var side_spots:={-1.0:[],1.0:[]}
 for side in [-1.0,1.0]:
  for k in 6:
   var ss:=START_AT-2.0+k*2.4;var i:=clampi(int(ss/SPACING),1,out.size()-2)
   var c:=Vector2(float(out[i][0]),float(out[i][2]));var f:=(Vector2(float(out[i+1][0]),float(out[i+1][2]))-Vector2(float(out[i-1][0]),float(out[i-1][2]))).normalized()
   var r:=Vector2(-f.y,f.x);var water_y:=float(out[i][1])
   for dist in [8.0,9.0,10.0,11.5,13.0,15.0,17.0,19.0,21.0,23.0]:
    var spot: Vector2=c+r*side*dist
    var g: Vector3=main.ground(spot)
    var wet: Dictionary=swim.still_water_at(spot)
    if wet.kind in ["river","reach","pool"] and float(wet.depth)>.3: continue
    if g.y<water_y+.3 or g.y>water_y+7.5: continue
    side_score[side]+=1;side_spots[side].append([g.x,g.y,g.z,-r.x*side,0,-r.y*side]);break
 var bank_side:=1.0 if int(side_score[1.0])>=int(side_score[-1.0]) else -1.0
 bank=side_spots[bank_side]
 var report:={"schema":1,"spacing":SPACING,"source":"tools/bake_duck_derby_course.gd from world.json river + ribbon level + falls_core water strip","falls_xf":[falls.origin.x,falls.origin.y,falls.origin.z],"marks":{"start":START_AT,"lip":lip,"base":base,"finish":finish,"core_in":core_in,"core_out":core_out},"bank_side":bank_side,"bank":bank,"points":out}
 print("DUCK_BAKE lifted_over_floor=",lifted," worst_lift=",snappedf(worst_lift,.01))
 print("DUCK_BAKE points=",out.size()," length=",(out.size()-1)*SPACING," lip=",lip," base=",base," finish=",finish," bank_side=",bank_side," bank=",bank.size()," sides=",side_score)
 for i in range(0,out.size(),10): print(" s=",i*SPACING," ",out[i])
 print("DUCK_BAKE profile ",out.map(func(p): return p[1]))
 if "--write" in OS.get_cmdline_user_args():
  var file:=FileAccess.open(OUT,FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
  print("DUCK_BAKE wrote ",OUT)
 quit(0)
