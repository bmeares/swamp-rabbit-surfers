extends RefCounted
# Gunner: one pitching-machine turret per team. The host owns mounting, heat,
# fire cadence, projectile hits and pressure knockdowns. Turret balls are light
# pooled kinematic sweeps (never RigidBodies). Guests run the same pool in
# cosmetic mode from the replicated fire window so the stream is visible.
const RULES:=preload("res://party/fort_rules.gd")
const FIRE_RATE:=7.0            # balls per second while held
const HOLD_WINDOW:=.32          # a fire request keeps the trigger down this long
const MIN_REQUEST_GAP:=.04      # host rate limit for aim/fire refreshes per gunner
const SEND_INTERVAL:=.1         # guest refresh cadence while holding
const SPEED:=32.0
const GRAVITY:=3.0
const LIFE:=1.1
const SPREAD:=.032              # radians, uniform
const BALL_RADIUS:=.12
const YAW_LIMIT:=deg_to_rad(55.0)
const PITCH_MIN:=deg_to_rad(-9.0)
const PITCH_MAX:=deg_to_rad(22.0)
const PIVOT_HEIGHT:=.62         # above the stand top
const BARREL:=1.05
const SEAT_BACK:=.78
const HEAT_SECONDS:=3.5         # continuous fire to overheat
const COOL_SECONDS:=2.4         # idle time from full heat to cold
const LOCKOUT:=2.5
const PUSH:=3.2                 # per-ball shove on a rider
const PRESSURE_HITS:=4
const PRESSURE_WINDOW:=1.5
const PRESSURE_HOLD:=1.0
const PRESSURE_PUSH:=6.0
const BLOCK_IMPULSE:=.7        # a sustained burst can wobble a block, slowly
const POOL:=28
const MOUNT_GRACE:=.8           # host keeps a fresh mount while the guest's pin catches up
const LEAVE_SLACK:=.8           # beyond the prompt ring by this much = left the turret
const STEER_YAW_RATE:=1.6       # rad/s at full W/A/S/D (or that seat's left stick) while mounted
const STEER_PITCH_RATE:=.7      # rad/s; the whole pitch arc takes ~0.75 s

var game: RefCounted
var balls: Array=[]             # fixed pool of Dictionaries
var _pressure: Dictionary={}    # victim -> PackedFloat64Array of hit times (host)
var _request_at: Dictionary={}  # gunner -> last accepted refresh (host)
var _next_shot: Array=[0.0,0.0]
var _last_sent:=-99.0
var _rng:=RandomNumberGenerator.new()
var _bases: Array=[Vector3.ZERO,Vector3.ZERO]
var _base_round:=-99
var _covers: Array[AABB]=[]
var _floor_local_y:=0.0
var _targets: Array=[[],[]]       # per shooting team, rebuilt once per tick with live balls
var accepted_requests:=0         # host diagnostics: refreshes that passed validation

func _init(owner: RefCounted):
	game=owner
	for index in POOL:balls.append({"live":false,"team":0,"at":Vector3.ZERO,"prev":Vector3.ZERO,"vel":Vector3.ZERO,"life":0.0,"shooter":"","real":false})

func reset():
	_pressure.clear();_request_at.clear();_next_shot=[0.0,0.0];_last_sent=-99.0;_base_round=-99
	for ball: Dictionary in balls:ball.live=false

func new_rows() -> Dictionary:
	var rows: Dictionary={}
	for team in 2:rows[str(team)]={"team":team,"gunner":"","mount_at":-99.0,"yaw":0.0,"pitch":deg_to_rad(4.0),"heat":0.0,"locked_until":-99.0,"fire_until":-99.0,"shot_seq":0,"overheat_seq":0,"hit_seq":0,"mount_seq":0}
	return rows

func row(team: int) -> Dictionary:
	return game.party.state.get("longball",{}).get("turrets",{}).get(str(clampi(team,0,1)),{})

func gunner_team(id: String) -> int:
	for team in 2:
		if str(row(team).get("gunner",""))==id and id!="":return team
	return -1

# --- Geometry -----------------------------------------------------------------
## Stand positions are fixed for the round: cached so balls and HUD never re-query the terrain.
func base(team: int) -> Vector3:
	if _base_round!=int(game.party.state.get("round",-1)):
		_base_round=int(game.party.state.get("round",-1));_bases=[game.ground(RULES.turret_local(0)),game.ground(RULES.turret_local(1))]
		_build_covers()
	return _bases[clampi(team,0,1)]
func stand_top(team: int) -> Vector3: return base(team)+Vector3.UP*RULES.STAND_SIZE.y
func pivot(team: int) -> Vector3: return stand_top(team)+Vector3.UP*PIVOT_HEIGHT
func direction(team: int,yaw: float,pitch: float) -> Vector3:
	var flat: Vector3=game.forward(team).rotated(Vector3.UP,clampf(yaw,-YAW_LIMIT,YAW_LIMIT))
	var p:=clampf(pitch,PITCH_MIN,PITCH_MAX)
	return (flat*cos(p)+Vector3.UP*sin(p)).normalized()
func muzzle(team: int,yaw: float,pitch: float) -> Vector3: return pivot(team)+direction(team,yaw,pitch)*BARREL
func seat(team: int,yaw: float) -> Vector3:
	var flat: Vector3=game.forward(team).rotated(Vector3.UP,clampf(yaw,-YAW_LIMIT,YAW_LIMIT))
	return stand_top(team)-flat*SEAT_BACK
func mount_point(team: int) -> Vector3: return base(team)-game.forward(team)*(RULES.STAND_SIZE.x*.5+.8)

## Converts a world aim into clamped [yaw, pitch] relative to the team's forward.
func solve(team: int,aim: Vector3) -> Array:
	if not aim.is_finite() or aim.length_squared()<.0001:return [0.0,deg_to_rad(4.0)]
	var axis: Vector3=game.forward(team);var across:=Vector3.UP.cross(axis)
	# forward.rotated(UP,yaw) == axis*cos(yaw)+across*sin(yaw)
	var yaw:=clampf(atan2(aim.dot(across),aim.dot(axis)),-YAW_LIMIT,YAW_LIMIT)
	var pitch:=clampf(atan2(aim.y,Vector2(aim.x,aim.z).length()),PITCH_MIN,PITCH_MAX)
	return [yaw,pitch]

func near_station(id: String,rider: Node3D=null) -> bool:
	if rider==null:rider=game.party._riders().get(id)
	if not is_instance_valid(rider):return false
	var team:=int(game.team_of(id));var delta:=rider.global_position-base(team);delta.y=0
	return delta.length()<=RULES.MOUNT_RANGE

# --- Mounting (host) ------------------------------------------------------------
func mount(id: String) -> bool:
	var party: Node=game.party
	if not game.allowed(id) or gunner_team(id)>=0 or not near_station(id):return false
	var rider: Node3D=party._riders().get(id)
	if not is_instance_valid(rider) or game.down(id):return false
	var team:=int(game.team_of(id));var turret:=row(team)
	if str(turret.gunner)!="" and party.state.roster.has(str(turret.gunner)):return false
	turret.gunner=id;turret.mount_seq+=1;turret.fire_until=-99.0;turret.mount_at=float(party.state.elapsed)
	party.state.roster[id].feedback="Hold Swing to fire"
	game._event("mount",pivot(team),team,id)
	_send_now()
	return true

## Mount/dismount reach a guest owner at once (reliable, ordered before any rescue effect).
func _send_now():
	if game.party.multiplayer.has_multiplayer_peer() and game.party._authority():game.party._publish()

func dismount(id: String,place:=true) -> bool:
	var team:=gunner_team(id)
	if team<0:return false
	var turret:=row(team);turret.gunner="";turret.fire_until=-99.0;turret.mount_seq+=1
	_request_at.erase(id)
	_send_now() # the owner stops pinning before the drop-off rescue below arrives
	if place and game.party.state.roster.has(id):game.party._effect(id,"rescue",mount_point(team)+Vector3.UP*.05,Vector2.ZERO)
	return true

## Aim/fire refresh from a host seat, a bot, or a validated guest RPC.
func request_fire(id: String,aim: Vector3,now: float) -> bool:
	var team:=gunner_team(id)
	if team<0 or not game.allowed(id) or game.down(id) or not aim.is_finite() or aim.length_squared()<.5:return false
	if now-float(_request_at.get(id,-99.0))<MIN_REQUEST_GAP:return false
	_request_at[id]=now;accepted_requests+=1
	var turret:=row(team);var angles:=solve(team,aim.normalized())
	turret.yaw=angles[0];turret.pitch=angles[1];turret.fire_until=now+HOLD_WINDOW
	return true

func overheated(team: int,now: float) -> bool: return now<float(row(team).get("locked_until",-99))

# --- Host simulation ------------------------------------------------------------
func tick(dt: float,now: float):
	for team in 2:
		_validate_gunner(team)
		_heat_and_fire(team,dt,now)
	_advance(dt,now,true)

func _validate_gunner(team: int):
	var turret:=row(team);var id:=str(turret.gunner)
	if id=="":return
	var rider: Node3D=game.party._riders().get(id)
	var lost: bool=not game.party.state.roster.has(id) or game.party.state.roster[id].get("eliminated",false) or not is_instance_valid(rider) or int(game.team_of(id))!=team
	# A guest owner pins itself only after the mount snapshot arrives: give it MOUNT_GRACE,
	# then require it to stay near the stand (horizontal, like the prompt ring).
	var flat:=rider.global_position-base(team) if is_instance_valid(rider) else Vector3.ZERO;flat.y=0
	if not lost and float(game.party.state.elapsed)-float(turret.get("mount_at",-99.0))>MOUNT_GRACE and flat.length()>RULES.MOUNT_RANGE+LEAVE_SLACK:lost=true
	if lost:dismount(id,false)

func _heat_and_fire(team: int,dt: float,now: float):
	var turret:=row(team)
	var firing: bool=str(turret.gunner)!="" and now<float(turret.fire_until) and not overheated(team,now)
	if firing:
		turret.heat=minf(1.0,float(turret.heat)+dt/HEAT_SECONDS)
		if float(turret.heat)>=1.0:
			turret.locked_until=now+LOCKOUT;turret.overheat_seq+=1;turret.fire_until=-99.0
			game._event("overheat",pivot(team)+Vector3.UP*.8,team,str(turret.gunner),"","OVERHEAT!")
			return
		if now>=float(_next_shot[team]):
			_next_shot[team]=maxf(now,float(_next_shot[team])+1.0/FIRE_RATE) if now-float(_next_shot[team])<.2 else now+1.0/FIRE_RATE
			_emit(team,float(turret.yaw),float(turret.pitch),str(turret.gunner),true)
			turret.shot_seq+=1
	else:
		turret.heat=maxf(0.0,float(turret.heat)-dt/COOL_SECONDS)

func _emit(team: int,yaw: float,pitch: float,shooter: String,real: bool):
	var slot: Dictionary={}
	for ball: Dictionary in balls:
		if not ball.live:slot=ball;break
	if slot.is_empty():return
	var dir:=direction(team,yaw+_rng.randf_range(-SPREAD,SPREAD),pitch+_rng.randf_range(-SPREAD,SPREAD)*.6)
	slot.live=true;slot.team=team;slot.at=muzzle(team,yaw,pitch);slot.prev=slot.at;slot.vel=dir*SPEED;slot.life=LIFE;slot.shooter=shooter;slot.real=real

func _advance(dt: float,now: float,authoritative: bool):
	var any:=false
	for ball: Dictionary in balls:
		if ball.live:any=true;break
	if not any:return
	_gather_targets()
	var inverse_field: Transform3D=game.field.affine_inverse()
	for ball: Dictionary in balls:
		if not ball.live:continue
		var before: Vector3=ball.at
		ball.vel+=Vector3.DOWN*GRAVITY*dt
		var after: Vector3=before+ball.vel*dt
		ball.prev=before;ball.life-=dt
		var hit:=_first_hit(int(ball.team),before,after,inverse_field)
		if hit.is_empty():
			ball.at=after
			if ball.life<=0 or (inverse_field*after).y<_floor_local_y-.2:ball.live=false
			continue
		ball.at=hit.at;ball.live=false
		if authoritative and ball.real:_resolve(ball,hit,now)

## Field-local cover boxes (ball radius included) and the floor height: once per round, no terrain queries per ball.
func _build_covers():
	_covers.clear()
	var inverse_field: Transform3D=game.field.affine_inverse()
	for index in RULES.COVERS.size():
		var centre:=RULES.cover_local(index)
		var half:=Vector3(RULES.COVER_DEPTH*.5,RULES.COVER_HEIGHT,float(RULES.COVERS[index][2])*.5)+Vector3.ONE*BALL_RADIUS
		var ground_y: float=(inverse_field*game.ground(centre)).y
		_covers.append(AABB(Vector3(centre.x,ground_y,centre.z)-Vector3(half.x,0,half.z),Vector3(half.x*2,half.y,half.z*2)))
	_floor_local_y=((inverse_field*_bases[0]).y+(inverse_field*_bases[1]).y)*.5

## Once per tick with live balls: enemy block transforms and rider handles per shooting team.
func _gather_targets():
	base(0) # refreshes the per-round caches
	var riders: Dictionary=game.party._riders()
	for team in 2:
		var list: Array=_targets[team];list.clear()
		var blocks: Dictionary=game.party.state.get("longball",{}).get("blocks",{})
		for id in blocks:
			var entry: Dictionary=blocks[id]
			if entry.scored or int(entry.team)==team:continue
			var block: RigidBody3D=game.toys().body(str(id))
			if is_instance_valid(block):list.append(["block",str(id),block.global_transform,block.global_transform.affine_inverse()])
		for id in game.party.state.roster:
			var rider: Node3D=riders.get(id)
			if int(game.team_of(id))!=team and is_instance_valid(rider):list.append(["rider",str(id),rider.global_position])

## Nearest obstacle along the segment: {"kind","id","at"} or {}.
func _first_hit(team: int,a: Vector3,b: Vector3,inverse_field: Transform3D) -> Dictionary:
	var best: Dictionary={};var best_t:=INF;var length:=maxf(.0001,a.distance_to(b))
	var la: Vector3=inverse_field*a;var lb_: Vector3=inverse_field*b
	for index in _covers.size():
		var hit: Variant=(_covers[index] as AABB).intersects_segment(la,lb_)
		if hit==null:continue
		var t:=la.distance_to(hit)/length
		if t<best_t:best_t=t;best={"kind":"cover","id":str(index),"at":game.field*Vector3(hit)}
	var extent: Vector3=RULES.BLOCK_SIZE*.5+Vector3.ONE*BALL_RADIUS;var box:=AABB(-extent,extent*2)
	for target: Array in _targets[team]:
		if target[0]=="block":
			var hit: Variant=box.intersects_segment(target[3]*a,target[3]*b)
			if hit==null:continue
			var world: Vector3=target[2]*Vector3(hit);var t:=a.distance_to(world)/length
			if t<best_t:best_t=t;best={"kind":"block","id":target[1],"at":world}
		else:
			var root: Vector3=target[2]
			var pair:=Geometry3D.get_closest_points_between_segments(a,b,root+Vector3.UP*RULES.RIDER_FEET,root+Vector3.UP*RULES.RIDER_HEAD)
			if pair[0].distance_to(pair[1])>RULES.RIDER_RADIUS+BALL_RADIUS:continue
			var t:=a.distance_to(pair[0])/length
			if t<best_t:best_t=t;best={"kind":"rider","id":target[1],"at":pair[0]}
	return best

func _resolve(ball: Dictionary,hit: Dictionary,now: float):
	var shooter: String=ball.shooter;var team:=int(ball.team);var dir: Vector3=ball.vel.normalized()
	row(team).hit_seq+=1
	if hit.kind=="block":
		game._mark_block(str(hit.id),shooter,now,"block_turret",true)
		game.toys().impulse_prop(str(hit.id),dir*BLOCK_IMPULSE+Vector3.UP*.08,Vector3.UP*.5)
	elif hit.kind=="rider":
		_pelt(shooter,str(hit.id),dir,now)

func _pelt(shooter: String,victim: String,dir: Vector3,now: float):
	var party: Node=game.party;var row_v: Dictionary=party.state.roster.get(victim,{})
	var rider: Node3D=party._riders().get(victim)
	if row_v.is_empty() or not is_instance_valid(rider) or game.down(victim) or float(row_v.get("tag_immune_until",0))>now:return
	var push:=Vector2(dir.x,dir.z).normalized()
	var times: PackedFloat64Array=_pressure.get(victim,PackedFloat64Array())
	var kept:=PackedFloat64Array()
	for at in times:
		if now-at<=PRESSURE_WINDOW:kept.append(at)
	kept.append(now);_pressure[victim]=kept
	row_v.pressure=kept.size()
	if kept.size()>=PRESSURE_HITS:
		_pressure.erase(victim);row_v.pressure=0
		if game.knockdown(victim,shooter,push*PRESSURE_PUSH,PRESSURE_HOLD) and game.allowed(shooter):
			game.rules.award(shooter,game.rules.SCORE_TURRET_KO,"turret","Barrage +%d"%game.rules.SCORE_TURRET_KO)
			party.state.roster[shooter].turret_kos=int(party.state.roster[shooter].get("turret_kos",0))+1
			game._event("pow",rider.global_position+Vector3.UP*2.4,int(game.team_of(shooter)),shooter,victim,"POW!")
		return
	party._effect(victim,"stagger",rider.global_position,push*PUSH,str(RULES.STAGGER_HOLD))

# --- Every peer ------------------------------------------------------------------
## Cosmetic stream on guests from the replicated fire window; collisions only stop balls.
func cosmetic_tick(dt: float,now: float):
	for team in 2:
		var turret:=row(team)
		if turret.is_empty():continue
		var firing: bool=str(turret.get("gunner",""))!="" and now<float(turret.get("fire_until",-99)) and now>=float(turret.get("locked_until",-99))
		if firing and now>=float(_next_shot[team]):
			_next_shot[team]=now+1.0/FIRE_RATE
			var yaw:=float(turret.yaw);var pitch:=float(turret.pitch)
			var gunner: Node3D=game.party._riders().get(str(turret.gunner))
			if is_instance_valid(gunner):yaw=solve(team,-gunner.global_basis.z)[0]
			_emit(team,yaw,pitch,"",false)
	_advance(dt,now,false)

## Owner-side: hold-to-fire polling for local seats that are mounted.
func poll_local(now: float):
	var party: Node=game.party
	if not party.main or not party.main.has_method("local_riders"):return
	for rider in party.main.local_riders():
		if not is_instance_valid(rider) or rider.get_meta("party_bot",false):continue
		var id: String=party._id(rider)
		if gunner_team(id)<0 or not _held(rider) or float(rider.get("knock_t"))>0:continue
		var aim: Vector3=game.local_aim(rider)
		if party._authority():request_fire(id,aim,now)
		elif id==str(party.multiplayer.get_unique_id()) and now-_last_sent>=SEND_INTERVAL and party.multiplayer.has_multiplayer_peer():
			_last_sent=now
			party.batting_swing_up.rpc_id(1,int(party.state.round),now,aim.normalized())

## Owner-side, every tick: W/A/S/D (a couch seat: its own prefixed move actions, i.e. its left stick) steer a
## mounted seat's own look, which is its aim. The mouse / right stick / touch look keep working through the
## same look, and guests still send that aim only through batting_swing_up. Bots aim with bot_aim instead.
func steer_local(dt: float):
	var party: Node=game.party
	if not party.main or not party.main.has_method("local_riders"):return
	for rider in party.main.local_riders():
		if not is_instance_valid(rider) or rider.get_meta("party_bot",false) or rider.has_meta("bot_aim") or not rider.has_method("_iax"):continue
		if not rider.is_multiplayer_authority() or float(rider.get("knock_t"))>0 or rider.get("cam_yaw")==null:continue
		var team:=gunner_team(party._id(rider))
		if team<0:continue
		var stick:=Vector2(rider._iax("move_right","move_left"),rider._iax("move_back","move_forward")) # +x = left (yaw+), +y = up
		if stick.x!=0.0:
			var home:=_home(team)
			var yaw:=clampf(wrapf(float(rider.rotation.y)+float(rider.cam_yaw)-home,-PI,PI),-YAW_LIMIT,YAW_LIMIT)
			yaw=clampf(yaw+stick.x*STEER_YAW_RATE*dt,-YAW_LIMIT,YAW_LIMIT)
			rider.rotation.y=wrapf(home+yaw,-PI,PI);rider.cam_yaw=0.0
		if stick.y!=0.0:
			# The look's pitch is -cam_pitch (follow and first-person views alike): clamp it to the barrel's arc.
			rider.cam_pitch=clampf(float(rider.cam_pitch)-stick.y*STEER_PITCH_RATE*dt,-PITCH_MAX,-PITCH_MIN)

## rotation.y that faces the team's forward (the turret's yaw 0).
func _home(team: int) -> float:
	var f: Vector3=game.forward(team)
	return atan2(-f.x,-f.z)

## A human seat's turret yaw from its look heading (rider facing + camera offset), clamped to the arc. The rider
## turns to the clamped heading and the camera keeps the remainder, so the heading never feeds back into itself
## (b95: before, any look offset in the follow view slewed the gun on to its stop).
func _seat_yaw(rider: Node3D,team: int) -> float:
	if rider.get("cam_yaw")==null:return solve(team,game.local_aim(rider))[0]
	var heading:=float(rider.rotation.y)+float(rider.cam_yaw);var home:=_home(team)
	var yaw:=clampf(wrapf(heading-home,-PI,PI),-YAW_LIMIT,YAW_LIMIT)
	rider.cam_yaw=wrapf(heading-home-yaw,-PI,PI)
	return yaw

static func _held(rider: Node) -> bool:
	if rider.has_method("_ip") and rider._ip("gear"):return true
	return int(rider.get("coop_index"))==0 and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not rider.get_tree().paused

## Owner-side: keep a mounted rider seated behind the gun, facing along the barrel.
func pin(rider: Node3D,id: String):
	var team:=gunner_team(id)
	if team<0 or not rider.is_multiplayer_authority() or float(rider.get("knock_t"))>0:return
	var yaw:=float(row(team).yaw)
	if not rider.get_meta("party_bot",false) and not rider.has_meta("bot_aim"):yaw=_seat_yaw(rider,team)
	var at:=seat(team,yaw)
	rider.global_position=at;rider.velocity=Vector3.ZERO
	var facing: Vector3=game.forward(team).rotated(Vector3.UP,yaw)
	rider.rotation.y=atan2(-facing.x,-facing.z)
