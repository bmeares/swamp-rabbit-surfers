extends SceneTree
# Bake the Duck Derby river corridor from the real world (writes game/data/party_duck_derby.json).
#   tools/run_check.sh --timeout=600 bake_duck_derby_course -- --write
# Sources: world.json's Reedy centreline (main.wj.river), the river ribbon's water level
# (Interact swim.still_water_at, i.e. world_builder.river_level + Y.river), and in Falls Park what is
# drawn there: the river's level and the stones (world/reedy_field.gd), and the falling water itself
# (mesh cascade_sheets of falls_core.glb). Without --write it only prints the summary; --out=PATH writes a copy to look at.
const OUT:="res://data/party_duck_derby.json"
const SPACING:=2.0
const ARC_FROM:=600.0      # world.json arc length of the Reedy line upstream of the RiverPlace steps
const START_WORLD:=Vector2(-90.5,-146.5) # the start boom: RiverPlace, below the river steps
const ARC_TO:=1040.0       # a little past Falls Park
const START_AT:=18.0       # course s of the start boom (behind it: the toss pen)
const FINISH_WORLD:=Vector2(30.0,147.9) # floating banner where the river leaves the park
# Falls Park, world x z. The deep stream drops through a gap of 2.7 m, too narrow for a race with three chutes. So the ducks take
# the wide rapids under the east bank: over the great flat stone before them (a film of high water covers it), 9 m down past the end of
# the old mill wall to the pool, across it, between the stepping stones and over the sill into the lower river.
const PARK_LINE:=[Vector2(25.6,32.5),Vector2(27.0,39.0),Vector2(27.7,44.0),Vector2(28.1,49.0),Vector2(28.6,55.0),Vector2(29.2,61.0),Vector2(28.9,67.0),
 Vector2(26.4,72.5),Vector2(22.4,77.0),Vector2(19.4,80.6),Vector2(16.8,84.2),Vector2(13.8,88.4),Vector2(10.4,92.8),Vector2(7.2,98.0),Vector2(4.9,105.0),Vector2(3.5,112.5),Vector2(3.0,120.5),Vector2(2.1,130.0)]
const FILM:=.05            # the race's water stays this far over the stones it runs across
const PARK_HALVES:=Vector2(4.7,6.6) # narrowest and widest half lane there: the fast line runs 3.9 m left of the middle from the approach to the last ledge
const RIVER_HALF:=6.4      # inside the 14 m ribbon (swim.RIVER_HALF 7)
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
## The highest thing a duck would touch at a place in the park: falling water, still water, stone or wall. NAN where nothing is.
var field: GDScript;var sheets: TriangleMesh;var walls: TriangleMesh;var falls: Transform3D
func local_of(xz: Vector2) -> Vector2:
 var l:=falls.affine_inverse()*Vector3(xz.x,0,xz.y);return Vector2(l.x,l.z)
func park_top(world: Node,xz: Vector2) -> float:
 var l:=local_of(xz);var y:=-INF
 for mesh: TriangleMesh in [sheets,walls]:
  var hit: Dictionary=mesh.intersect_ray(Vector3(l.x+.0013,40,l.y+.0017),Vector3.DOWN)
  if not hit.is_empty(): y=maxf(y,(hit.position as Vector3).y)
 for h: float in [field.water(l),field.top(l) if field.inside(l) else world.terrain.height(xz.x,xz.y)-falls.origin.y]:
  if is_finite(h): y=maxf(y,h)
 return y+falls.origin.y if y>-INF else NAN
## One cross-section of the lane in the park: [the race's water, room on the left, on the right, room to a wall or a high stone on the left, on the
## right]. The water covers every stone within 3 m of the middle (on the rapids nine tenths of the white water, whose crests stand out), so nothing
## drawn buries a duck; the lane ends where a stone stands out of it, or where the real water lies far below.
func park_row(world: Node,xz: Vector2,f: Vector2) -> Array:
 var r:=Vector2(-f.y,f.x);var tops:={}
 for k in range(-18,19): tops[k]=park_top(world,xz+r*k*.5)
 var near: Array=range(-6,7).map(func(k): return tops[k]).filter(is_finite)
 near.sort()
 var falling:=not sheets.intersect_ray(Vector3(local_of(xz).x,40,local_of(xz).y),Vector3.DOWN).is_empty()
 var y: float=near[int((near.size()-1)*(.9 if falling else 1.0))]+FILM;var row:=[y]
 for side in [-1,1]:
  var k:=0
  while k<18 and is_finite(tops[(k+1)*side]) and tops[(k+1)*side]<y+.3 and tops[(k+1)*side]>y-.75: k+=1
  row.append(clampf(k*.5,PARK_HALVES.x,PARK_HALVES.y))
 for side in [-1,1]:
  var k:=0
  while k<18 and not tops[(k+1)*side]>y+.6: k+=1
  row.append(k*.5)
 return row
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
 falls=world.falls
 field=load("res://world/reedy_field.gd");field.ready()
 var model: Node=load("res://assets/v3/falls_core.glb").instantiate()
 sheets=(model.find_child("cascade_sheets") as MeshInstance3D).mesh.generate_triangle_mesh()
 walls=(model.find_child("falls_built") as MeshInstance3D).mesh.generate_triangle_mesh();model.free()
 var line: Array=[]
 for l in main.wj.river:
  if l.size()>line.size(): line=l
 # 1. the raw line between ARC_FROM and ARC_TO, densified by Catmull-Rom.
 var raw: Array=[];var arc:=0.0;var prev:=Vector2.INF
 for p in line:
  var at:=Vector2(p[0],p[1])
  if prev.is_finite(): arc+=at.distance_to(prev)
  prev=at
  if arc<ARC_FROM-60 or arc>ARC_TO+60: continue
  if not field.inside(local_of(at)): raw.append(at)
  elif PARK_LINE[0] not in raw: raw.append_array(PARK_LINE)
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
 # 3. in Falls Park the drawn park says how high and how wide the water is; elsewhere the river's ribbon and the land beside it.
 var points: Array=[];var parks: Array=[];var walled:={}
 for i in samples.size():
  var xz: Vector2=samples[i]
  var y:=NAN;var hl:=RIVER_HALF;var hr:=RIVER_HALF;var centre:=xz
  parks.append(is_finite(field.water(local_of(xz))) or field.inside(local_of(xz)))
  if parks[-1]:
   var row:=park_row(world,xz,(samples[mini(i+1,samples.size()-1)]-samples[maxi(i-1,0)]).normalized())
   y=row[0];hl=row[1];hr=row[2];walled[i]=[row[3],row[4]]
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
 # One low stone does not pinch the lane: every half width in the park is the middle one of the five around it. A wall does.
 var widths: Array=points.map(func(q): return [q[2],q[3]])
 for i in points.size():
  if not parks[i]: continue
  for side in 2:
   var five: Array=widths.slice(maxi(0,i-2),i+3).map(func(q): return q[side]);five.sort()
   points[i][2+side]=minf(five[five.size()/2],minf(walled[i][side],minf(walled.get(i-1,walled[i])[side],walled.get(i+1,walled[i])[side])))
 # fill any NaN surface by neighbours
 for i in points.size():
  if not is_finite(float(points[i][1])):
   for d in range(1,20):
    if i-d>=0 and is_finite(float(points[i-d][1])): points[i][1]=points[i-d][1];break
    if i+d<points.size() and is_finite(float(points[i+d][1])): points[i][1]=points[i+d][1];break
 # Smooth the lifted levels: a running max over +-8 m, outside the park and never across a real drop.
 var raw_y: Array=points.map(func(p): return float(p[1]))
 for i in points.size():
  if parks[i]: continue
  var top:=-INF
  for k in range(maxi(0,i-4),mini(points.size(),i+5)): top=maxf(top,float(raw_y[k]))
  if top-float(raw_y[i])<1.2: points[i][1]=top
 var out: Array=points.map(func(q): return [snappedf(q[0].x,.01),snappedf(q[1],.01),snappedf(q[0].y,.01),snappedf(q[2],.01),snappedf(q[3],.01)])
 # 4. marks. The lip is the last sample before the water drops away, the base the first one below the last ledge (the pool lies between
 # them), core_in and core_out where the park's own water begins and ends (the derby draws its ribbon elsewhere).
 var lip:=-1.0;var base:=-1.0;var finish:=-1.0;var best:=INF;var core_in:=-1.0;var core_out:=-1.0
 for i in out.size()-1:
  var drop: float=out[i][1]-out[i+1][1]
  if parks[i]:
   if core_in<0: core_in=i*SPACING
   core_out=i*SPACING
   if lip<0 and drop>.8: lip=i*SPACING
   if lip>=0 and drop>.6: base=(i+1)*SPACING
  var d:=Vector2(out[i][0],out[i][2]).distance_to(FINISH_WORLD)
  if d<best: best=d;finish=i*SPACING
 # 5. toss line-up: the walkable bank next to the start, on whichever side has ground.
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
 var report:={"schema":1,"spacing":SPACING,"source":"tools/bake_duck_derby_course.gd from world.json river + ribbon level + Falls Park as drawn","falls_xf":[falls.origin.x,falls.origin.y,falls.origin.z],"marks":{"start":START_AT,"lip":lip,"base":base,"finish":finish,"core_in":core_in,"core_out":core_out},"bank_side":bank_side,"bank":bank,"points":out}
 print("DUCK_BAKE lifted_over_floor=",lifted," worst_lift=",snappedf(worst_lift,.01))
 print("DUCK_BAKE points=",out.size()," length=",(out.size()-1)*SPACING," lip=",lip," base=",base," finish=",finish," bank_side=",bank_side," bank=",bank.size()," sides=",side_score)
 for i in out.size():
  if i%10==0 or (parks[i] and i*SPACING>lip-30 and i*SPACING<base+20): print(" s=",i*SPACING," ",out[i])
 print("DUCK_BAKE profile ",out.map(func(p): return p[1]))
 var to: Array=Array(OS.get_cmdline_user_args()).filter(func(a): return a.begins_with("--out=")).map(func(a): return a.trim_prefix("--out="))
 if "--write" in OS.get_cmdline_user_args(): to.append(ProjectSettings.globalize_path(OUT))
 for path: String in to:
  # A new file moved over the old one: older builds keep theirs through hard links.
  var file:=FileAccess.open(path+".new",FileAccess.WRITE);file.store_string(JSON.stringify(report));file.close()
  DirAccess.rename_absolute(path+".new",path);print("DUCK_BAKE wrote ",path)
 quit(0)
