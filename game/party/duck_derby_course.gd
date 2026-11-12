extends RefCounted
# Duck Derby river corridor: the real Reedy from RiverPlace, under Main Street,
# over Reedy River Falls and out to a finish banner below the plunge pool.
# Geometry comes from res://data/party_duck_derby.json, baked from the real world
# by tools/bake_duck_derby_course.gd (river centreline, ribbon/pool water level,
# bank widths, the authored cascade). Everything here is a pure function of the
# baked data and arc length s / lateral offset lat (+ = right looking downstream),
# so headless checks can step it with no World.
const DATA_PATH:="res://data/party_duck_derby.json"
const SCHEMA:=1
# ---- current field tuning (m/s) ------------------------------------------------
const FLOW_REACH:=3.6          # along-current on an ordinary reach (thread speed ~1.25x); b95: was 2.4 (owner: "make the ducks faster")
const FLOW_EDGE:=.6            # fraction of the thread speed in the slack shallows
const FLOW_THREAD_W:=.42        # thread half-width as a fraction of the half channel
const FLOW_APPROACH:=5.6        # b95: was 4.0; river speeding up over the last APPROACH metres to the lip
const APPROACH:=36.0
const FLOW_CASCADE:=7.4         # b95: was 6.2; along speed while tumbling down the cascade
const FLOW_POOL:=4.2            # plunge pool (b95: was 2.8)
const FLOW_RUNOUT:=3.8          # sprint to the banner (b95: was 2.5)
const BANK_SHELF:=1.4           # metres of shallows along each bank
const BANK_PUSH:=.55            # shallows nudge a beached duck back toward the flow
const RAPID_BOOST:=2.6         # b95: was 2.1
const ROCK_SPLIT:=1.6           # water parts around a rock, carrying ducks past it
const EDDY_SLOW:=.72            # fraction of along flow removed in a rock's lee
const EDDY_BACK:=.45            # gentle upstream recirculation in the lee
const SWIRL:=2.1                # whirlpool tangential speed
const SWIRL_PULL:=.45           # whirlpool inward drift
const LILY_SLOW:=.5
const LOG_DRIFT:=3.4             # b95: was 2.3 (keeps pace with the faster reach); logs ride the current, so only a paddling duck catches one
const CHUTE_FAST:=1.9           # extra along speed in the fast falls chute
const CHUTE_SAFE:=-.4          # the safe chute is a little slower
# ---- shapes --------------------------------------------------------------------
const DUCK_RADIUS:=.62
var ok:=false
var spacing:=2.0
var length:=0.0
var centre: PackedVector3Array=PackedVector3Array()   # x, water surface y, z
var half_left: PackedFloat32Array=PackedFloat32Array()
var half_right: PackedFloat32Array=PackedFloat32Array()
var forwards: PackedVector2Array=PackedVector2Array()
var start_s:=6.0
var bridge_s:=0.0
var lip_s:=0.0
var base_s:=0.0
var finish_s:=0.0
var end_s:=0.0
var core_in:=-1.0           # s range drawn by the authored Falls Park water (falls_core.glb)
var core_out:=-1.0
var bank: Array=[]          # toss line-up spots: {at: Vector3, facing: Vector3}
var bank_side:=1.0
var rocks: Array=[]         # {s, lat, r, h, chute}
var logs: Array=[]          # {s0, span, lat, amp, speed, len, phase}
var rapids: Array=[]        # {s0, s1, lat, w}
var whirlpools: Array=[]    # {s, lat, r}
var lilies: Array=[]        # {s, lat, r}
var crumbs: Array=[]        # {s, lat}  (each duck eats each crumb once)
var waves: Array=[]         # boost waves to land a hop on: {s, lat, r}
var chutes: Array=[]        # falls chutes: {name, lat0, lat1, kind}
static var _shared: RefCounted

static func shared() -> RefCounted:
	if _shared==null or not _shared.ok:
		_shared=load("res://party/duck_derby_course.gd").new()
		_shared.load_data()
	return _shared

func load_data(path:=DATA_PATH) -> bool:
	ok=false
	if not FileAccess.file_exists(path):return false
	var raw: Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(raw) if raw is Dictionary else false

func from_dict(raw: Dictionary) -> bool:
	ok=false
	if int(raw.get("schema",0))!=SCHEMA or not raw.get("points",null) is Array:return false
	var points: Array=raw.points
	if points.size()<40 or points.size()>4000:return false
	spacing=clampf(float(raw.get("spacing",2.0)),.5,8.0)
	centre.clear();half_left.clear();half_right.clear()
	for row: Variant in points:
		if not row is Array or row.size()<5:return false
		var at:=Vector3(float(row[0]),float(row[1]),float(row[2]))
		if not at.is_finite():return false
		centre.append(at);half_left.append(clampf(float(row[3]),2.5,40.0));half_right.append(clampf(float(row[4]),2.5,40.0))
	length=spacing*(centre.size()-1)
	forwards.resize(centre.size())
	for i in centre.size():
		var a:=centre[maxi(0,i-1)];var b:=centre[mini(centre.size()-1,i+1)]
		var f:=Vector2(b.x-a.x,b.z-a.z)
		forwards[i]=f.normalized() if f.length_squared()>.0001 else Vector2(0,1)
	var marks: Dictionary=raw.get("marks",{})
	start_s=clampf(float(marks.get("start",6.0)),2.0,length*.2)
	bridge_s=clampf(float(marks.get("bridge",length*.35)),0,length)
	lip_s=clampf(float(marks.get("lip",length*.65)),start_s+40,length-40)
	base_s=clampf(float(marks.get("base",lip_s+18)),lip_s+4,length-20)
	finish_s=clampf(float(marks.get("finish",length-26)),base_s+20,length-10)
	end_s=length-2.0
	core_in=float(marks.get("core_in",-1.0));core_out=float(marks.get("core_out",-1.0))
	bank_side=1.0 if float(raw.get("bank_side",1.0))>=0 else -1.0
	bank.clear()
	for spot: Variant in raw.get("bank",[]):
		if spot is Array and spot.size()>=6:
			var at:=Vector3(float(spot[0]),float(spot[1]),float(spot[2]));var facing:=Vector3(float(spot[3]),float(spot[4]),float(spot[5]))
			if at.is_finite() and facing.is_finite():bank.append({"at":at,"facing":facing.normalized()})
	if bank.size()<6:_synth_bank()
	_build_features()
	ok=true
	return true

# ---- sampling --------------------------------------------------------------------
func _index(s: float) -> int: return clampi(int(floor(s/spacing)),0,centre.size()-2)
func at(s: float) -> Vector3:
	var i:=_index(s);var t:=clampf((s-i*spacing)/spacing,0,1)
	return centre[i].lerp(centre[i+1],t)
func forward(s: float) -> Vector2:
	var i:=_index(s);var t:=clampf((s-i*spacing)/spacing,0,1)
	var f:=forwards[i].lerp(forwards[i+1],t)
	return f.normalized() if f.length_squared()>.0001 else forwards[i]
func right(s: float) -> Vector2:
	var f:=forward(s);return Vector2(-f.y,f.x)
func forward3(s: float) -> Vector3:
	var f:=forward(s);return Vector3(f.x,0,f.y)
func half(s: float,side: float) -> float:
	var i:=_index(s);var t:=clampf((s-i*spacing)/spacing,0,1)
	return lerpf(half_right[i],half_right[i+1],t) if side>=0 else lerpf(half_left[i],half_left[i+1],t)
func surface(s: float) -> float:
	return at(clampf(s,0,length)).y
func world(s: float,lat: float) -> Vector3:
	var c:=at(s);var r:=right(s)
	return Vector3(c.x+r.x*lat,c.y,c.z+r.y*lat)
## Lateral room for a duck at s (inside the banks, minus the duck's radius).
func lat_limits(s: float) -> Vector2:
	return Vector2(-half(s,-1)+DUCK_RADIUS+.15,half(s,1)-DUCK_RADIUS-.15)
## Nearest (s, lat) of a world xz, searching only near a hint so a parallel reach
## can never steal progress.
func project(xz: Vector2,hint: float,window:=24.0) -> Vector2:
	var i0:=_index(hint-window);var i1:=_index(hint+window)
	var best:=INF;var best_s:=hint;var best_lat:=0.0
	for i in range(i0,i1+1):
		var a:=Vector2(centre[i].x,centre[i].z);var b:=Vector2(centre[i+1].x,centre[i+1].z);var edge:=b-a
		var t:=clampf((xz-a).dot(edge)/maxf(.0001,edge.length_squared()),0,1)
		var p:=a+edge*t;var d:=xz.distance_squared_to(p)
		if d<best:
			best=d;best_s=(i+t)*spacing
			var f:=forward(best_s);best_lat=(xz-p).dot(Vector2(-f.y,f.x))
	return Vector2(best_s,best_lat)
func project_global(xz: Vector2) -> Vector2:
	return project(xz,length*.5,length*.5+spacing)

# ---- zones -------------------------------------------------------------------------
func in_cascade(s: float) -> bool: return s>=lip_s and s<=base_s
func zone(s: float) -> String:
	if s<lip_s-APPROACH:return "river"
	if s<lip_s:return "approach"
	if s<=base_s:return "falls"
	if s<finish_s:return "pool"
	return "finish"
## Fast-thread lateral offset (bread crumbs mark it). Meanders gently, then lines
## up with the fast chute above the lip.
func thread(s: float) -> float:
	var room:=minf(half(s,-1),half(s,1))
	var meander:=sin(s*.041+.6)*.34+sin(s*.017+2.1)*.16
	var lat:=meander*room
	if s>lip_s-APPROACH and s<base_s+6 and not chutes.is_empty():
		var fast: Dictionary=chutes[0]
		var w:=clampf((s-(lip_s-APPROACH))/(APPROACH*.6),0,1)
		lat=lerpf(lat,(float(fast.lat0)+float(fast.lat1))*.5,w)
	return lat
func chute_at(lat: float) -> Dictionary:
	if chutes.size()<3:return {}
	if lat<float(chutes[0].lat1):return chutes[0]
	if lat>float(chutes[2].lat0):return chutes[2]
	return chutes[1]

# ---- the current: a pure function of (s, lat) and the log clock -------------------
## Returns Vector2(along, across) water velocity in m/s (across + = right).
func current(s: float,lat: float) -> Vector2:
	var limits:=lat_limits(s)
	var room:=maxf(1.0,(limits.y-limits.x)*.5)
	var base:=FLOW_REACH
	if s>=lip_s-APPROACH and s<lip_s:base=lerpf(FLOW_REACH,FLOW_APPROACH,pow((s-(lip_s-APPROACH))/APPROACH,1.5))
	elif s>=lip_s and s<=base_s:base=FLOW_CASCADE
	elif s>base_s and s<base_s+14:base=lerpf(FLOW_CASCADE*.6,FLOW_POOL,(s-base_s)/14.0)
	elif s>=base_s+14:base=lerpf(FLOW_POOL,FLOW_RUNOUT,clampf((s-base_s-14)/20.0,0,1))
	if s>=finish_s+4:base*=clampf(1.0-(s-finish_s-4)/14.0,.15,1)
	var off:=(lat-thread(s))/(room*FLOW_THREAD_W*2.0)
	var along:=base*(FLOW_EDGE+(1.25-FLOW_EDGE)*exp(-off*off*2.2))
	var across:=0.0
	# Shallows: slack, and a gentle push back toward the flow.
	var to_left:=lat-limits.x;var to_right:=limits.y-lat
	if s>lip_s-APPROACH and s<base_s:to_left=BANK_SHELF;to_right=BANK_SHELF # the whole channel pours toward the lip
	if to_left<BANK_SHELF:along*=lerpf(.55,1,to_left/BANK_SHELF);across+=BANK_PUSH*(1.0-to_left/BANK_SHELF)
	if to_right<BANK_SHELF:along*=lerpf(.55,1,to_right/BANK_SHELF);across-=BANK_PUSH*(1.0-to_right/BANK_SHELF)
	if s>=lip_s-APPROACH*.5 and s<=base_s:
		var chute:=chute_at(lat)
		if not chute.is_empty():along+=CHUTE_FAST if chute.kind=="fast" else CHUTE_SAFE if chute.kind=="safe" else 0.0
	for rapid: Dictionary in rapids:
		if s>=float(rapid.s0) and s<=float(rapid.s1) and absf(lat-float(rapid.lat))<float(rapid.w):
			along+=RAPID_BOOST*sin(PI*(s-float(rapid.s0))/maxf(1,float(rapid.s1)-float(rapid.s0)))
	for rock: Dictionary in rocks:
		var behind:=s-float(rock.s);var r:=float(rock.r)
		var off_rock:=lat-float(rock.lat)
		if behind<0 and behind>-r*3.0 and absf(off_rock)<r+DUCK_RADIUS+.6:
			var side:=signf(off_rock) if absf(off_rock)>.05 else (1.0 if fposmod(float(rock.s),2.0)<1.0 else -1.0)
			across+=side*ROCK_SPLIT*(1.0+behind/(r*3.0))
		if behind>0 and behind<r*4.0 and absf(lat-float(rock.lat))<r*1.3:
			var k:=(1.0-behind/(r*4.0))*(1.0-absf(lat-float(rock.lat))/(r*1.3))
			along-=(along*EDDY_SLOW+EDDY_BACK)*k
	for pool: Dictionary in whirlpools:
		var d:=Vector2(s-float(pool.s),lat-float(pool.lat));var r:=float(pool.r)
		var dl:=d.length()
		if dl<r and dl>.05:
			var k:=1.0-dl/r
			var tangent:=Vector2(-d.y,d.x)/dl
			along=along*(1.0-.75*k)+tangent.x*SWIRL*k-d.x/dl*SWIRL_PULL*k
			across+=tangent.y*SWIRL*k-d.y/dl*SWIRL_PULL*k
	for pad: Dictionary in lilies:
		if Vector2(s-float(pad.s),lat-float(pad.lat)).length()<float(pad.r):along*=LILY_SLOW
	return Vector2(along,across)
## World-space (xz) water velocity.
func current_world(s: float,lat: float) -> Vector2:
	var c:=current(s,lat);var f:=forward(s)
	return f*c.x+Vector2(-f.y,f.x)*c.y
## Drifting logs move with a shared clock (state.elapsed); returns world capsule ends.
## Cheap station of a drifting log (no allocation): range-test before log_pose().
func log_s(index: int,clock: float) -> float:
	var row: Dictionary=logs[index]
	return float(row.s0)+fposmod(float(row.phase)+clock*float(row.speed),float(row.span))
func log_pose(index: int,clock: float) -> Dictionary:
	var row: Dictionary=logs[index]
	var span:=float(row.span);var travel:=fposmod(float(row.phase)+clock*float(row.speed),span)
	var s:=float(row.s0)+travel
	var lat:=float(row.lat)+sin(clock*.5+float(row.phase))*float(row.amp)
	var f:=forward(s);var angle:=.35*sin(clock*.3+float(row.phase))
	var axis:=f.rotated(PI*.5+angle)
	var mid:=world(s,lat)
	var half_len:=float(row.len)*.5
	return {"s":s,"lat":lat,"mid":mid,"a":mid+Vector3(axis.x,0,axis.y)*half_len,"b":mid-Vector3(axis.x,0,axis.y)*half_len}

# ---- authored features (positions relative to the real course marks) --------------
func _build_features():
	rocks.clear();logs.clear();rapids.clear();whirlpools.clear();lilies.clear();crumbs.clear();waves.clear();chutes.clear()
	var lw:=lat_limits(lip_s)
	var w:=lw.y-lw.x
	# Three chutes over the lip: fast (rocky), middle, safe (slow, clear).
	var a:=lw.x+w*.36;var b:=lw.x+w*.66
	chutes.append({"name":"Rocky Run","kind":"fast","lat0":lw.x,"lat1":a})
	chutes.append({"name":"Middle Spout","kind":"mid","lat0":a,"lat1":b})
	chutes.append({"name":"Lazy Ledge","kind":"safe","lat0":b,"lat1":lw.y})
	# Divider boulders run from the approach down over the lip.
	for k in 4:
		var s:=lip_s-14+k*4.5
		rocks.append({"s":s,"lat":a,"r":.8,"h":.9,"chute":"divider"})
		rocks.append({"s":s+1.5,"lat":b,"r":.8,"h":.9,"chute":"divider"})
	# The fast chute is rocky: dodge or hop.
	for k in 3:rocks.append({"s":lip_s-9+k*6.0,"lat":lerpf(lw.x,a,[.3,.72,.3][k]),"r":.5,"h":.55,"chute":"fast"})
	var run:=lip_s-start_s
	# Upper reach: rocks with eddies, a rapids chute, a whirlpool, lily pads, logs.
	# Rocks sit beside the fast thread (one squarely on it): the line narrows, choices appear.
	for f: Array in [[.12,-2.2,.75],[.2,2.4,.9],[.31,0.0,.7],[.47,2.1,.8],[.58,-2.3,.75],[.72,1.9,.85],[.83,-2.0,.7]]:
		var s:=start_s+run*float(f[0]);var lim:=lat_limits(s)
		rocks.append({"s":s,"lat":clampf(thread(s)+float(f[1]),lim.x+1.0,lim.y-1.0),"r":float(f[2]),"h":.5,"chute":""})
	for f: Array in [[.24,.3],[.62,.38]]:
		var s0:=start_s+run*float(f[0])
		rapids.append({"s0":s0,"s1":s0+run*.08,"lat":thread(s0+run*.04),"w":2.6})
		waves.append({"s":s0+run*.05,"lat":thread(s0+run*.05),"r":1.4})
	whirlpools.append({"s":start_s+run*.40,"lat":-.45*minf(half(start_s+run*.4,-1),half(start_s+run*.4,1)),"r":3.2})
	whirlpools.append({"s":base_s+9,"lat":.4*minf(half(base_s+9,-1),half(base_s+9,1)),"r":3.4})
	for f: Array in [[.16,.62],[.53,-.62],[.77,.6],[1.06,-.55]]:
		var s:=start_s+run*float(f[0]);var room:=minf(half(s,-1),half(s,1))
		lilies.append({"s":s,"lat":float(f[1])*room,"r":2.0})
	for k in 3:logs.append({"s0":start_s+run*(.08+k*.3),"span":run*.22,"lat":[-.2,.25,0.0][k]*4.0,"amp":1.6,"speed":LOG_DRIFT,"len":3.2,"phase":k*7.3})
	# Bread crumbs every 3.5 m along the fast thread (gaps around rocks).
	var s2:=start_s+14.0
	while s2<finish_s-4:
		if not (s2>lip_s-4 and s2<base_s+4):
			var lat2:=thread(s2)
			if rocks.all(func(rock): return Vector2(float(rock.s)-s2,float(rock.lat)-lat2).length()>float(rock.r)+1.4):
				crumbs.append({"s":s2,"lat":lat2})
		s2+=3.5 if fposmod(s2,60.0)<36 else 9.0

func _synth_bank():
	bank.clear()
	for k in 6:
		var s:=start_s-1.5+k*2.3
		var side:=bank_side;var lat:=(half(s,side)+2.2)*side
		var spot:=world(s,lat);spot.y+=1.0
		var facing:=world(s,0)-spot;facing.y=0
		bank.append({"at":spot,"facing":facing.normalized()})
