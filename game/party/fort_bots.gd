extends RefCounted
# CPU teammates pick complementary roles (gunner, slugger, charger) around what
# the humans on their team are already doing, and play each role on the host.
const RULES:=preload("res://party/fort_rules.gd")
const ROLE_ORDER:=["gunner","slugger","charger"]        # three or more per team
const PAIR_ORDER:=["slugger","charger","gunner"]        # two per team: the turret needs a charger to shoot at
const LONE_CYCLE:=27.0                                  # a lone 1v1 CPU slugs, then charges, every cycle
const LONE_SLUG:=15.0
const DASH_AFTER_COVER:=1.8
const RAID_DEPTH:=7.0
const REASSIGN_EVERY:=3.0
const TEE_RANGE:=5.0
# aim error (radians), swing gap (s), cover discipline 0..1, heat ceiling
# lob: slugger landing error (m)
# heat: where a burst usually stops (+-jitter, re-rolled per burst); >= 1.0 means the
# trigger is held into an overheat. Easy often overheats, normal sometimes, hard feathers.
const LEVELS:={"easy":{"aim":.045,"swing":1.15,"caution":.45,"heat":1.02,"jitter":.12,"lead":.5,"lob":1.8},"normal":{"aim":.025,"swing":.8,"caution":.75,"heat":.9,"jitter":.12,"lead":.85,"lob":1.2},"hard":{"aim":.012,"swing":.62,"caution":.95,"heat":.72,"jitter":.05,"lead":1.0,"lob":.8}}
const RESUME_HEAT:=.3

var game: RefCounted
var _next_assign:=-1.0
var _memory: Dictionary={}       # id -> per-bot scratch (host only, not replicated)
func _init(owner: RefCounted): game=owner
func reset(): _next_assign=-1.0;_memory.clear()

func level(rider: Node) -> Dictionary:
	var card: Variant=rider.get_meta("bot_card",{}) if is_instance_valid(rider) else {}
	var name: String=str(card.get("difficulty","normal")) if card is Dictionary else "normal"
	return LEVELS.get(name,LEVELS.normal)

func is_bot(id: String) -> bool: return bool(game.party.state.roster.get(id,{}).get("bot",false)) or str(id).begins_with("bot")

## What a rider is doing right now, judged from position and the turret seat.
func observed_role(id: String) -> String:
	if game.turret.gunner_team(id)>=0:return "gunner"
	var rider: Node3D=game.party._riders().get(id)
	if is_instance_valid(rider) and rider.global_position.distance_to(game.anchor(int(game.team_of(id))))<TEE_RANGE:return "slugger"
	return "charger"

func assign(now: float,force:=false):
	if not force and now<_next_assign:return
	_next_assign=now+REASSIGN_EVERY
	var roster: Dictionary=game.party.state.roster
	for team in 2:
		var taken: Dictionary={};var bots: Array=[]
		for id in roster:
			if int(game.team_of(id))!=team or roster[id].get("eliminated",false):continue
			if is_bot(id):bots.append(id)
			else:
				var role:=observed_role(id);roster[id].role=role;taken[role]=int(taken.get(role,0))+1
		bots.sort()
		# A bot already on the turret keeps it rather than shuffling every few seconds.
		var keep:=""
		for id in bots:
			if game.turret.gunner_team(id)>=0:keep=id;roster[id].role="gunner";taken.gunner=int(taken.get("gunner",0))+1
		var extra:=0
		# A lone CPU (1v1) slugs: the mortar alone can both break cover and tag.
		var members:=bots.size()
		for role_count in taken.values():members+=int(role_count)
		var order: Array=ROLE_ORDER if members>2 else PAIR_ORDER if members==2 else (["slugger"] if fposmod(now,LONE_CYCLE)<LONE_SLUG else ["charger"])
		# A pair under attack swaps its slugger onto the turret until the raid is over.
		if members==2 and _raided(team):order=["gunner","charger"]
		for id in bots:
			if id==keep:continue
			var role:=""
			for wanted in order:
				if int(taken.get(wanted,0))==0:role=wanted;break
			if role=="":
				role="charger" if extra%2==0 else "slugger";extra+=1
			taken[role]=int(taken.get(role,0))+1
			if role!="gunner" and game.turret.gunner_team(id)>=0:game.turret.dismount(id)
			roster[id].role=role

## An enemy rider is deep in our half (within RAID_DEPTH of our fort line).
func _raided(team: int) -> bool:
	for id in game.party.state.roster:
		if int(game.team_of(id))==team:continue
		var rider: Node3D=game.party._riders().get(id)
		if not is_instance_valid(rider):continue
		var local: Vector3=game.field.affine_inverse()*rider.global_position
		if local.x*RULES.side(team)>RULES.FORT_X-RAID_DEPTH:return true
	return false

func goal(id: String,rider: Node3D) -> Vector3:
	var row: Dictionary=game.party.state.roster[id]
	assign(float(game.party.state.elapsed))
	match str(row.get("role","slugger")):
		"gunner":return _gunner(id,rider)
		"charger":return _charger(id,rider)
	return _slugger(id,rider)

func _memo(id: String) -> Dictionary: return _memory.get_or_add(id,{"cooling":false,"next_swing":0.0,"cover_until":-1.0,"cover":Vector3.INF,"next_dive":0.0})

# --- Gunner ---------------------------------------------------------------------
func _gunner(id: String,rider: Node3D) -> Vector3:
	var team:=int(game.team_of(id));var turret: RefCounted=game.turret;var now:=float(game.party.state.elapsed)
	if turret.gunner_team(id)<0:
		var gunner:=str(turret.row(team).get("gunner",""))
		if gunner!="" and gunner!=id:return _slugger(id,rider)
		if turret.near_station(id):game.action(id,"interact")
		return turret.mount_point(team)
	var memo:=_memo(id);var skill:=level(rider);var heat:=float(turret.row(team).heat)
	if not memo.has("limit"):memo.limit=float(skill.heat)+randf_range(-float(skill.jitter),float(skill.jitter))
	if heat>=float(memo.limit) or turret.overheated(team,now):memo.cooling=true
	elif memo.cooling and heat<RESUME_HEAT:
		memo.cooling=false;memo.limit=float(skill.heat)+randf_range(-float(skill.jitter),float(skill.jitter))
	var target:=_gunner_target(team,id)
	var aim: Vector3
	var plink: bool=target.is_empty() and heat<.45 and not memo.cooling
	if target.is_empty():
		# Nothing to suppress: plink the enemy fort while the barrel is cool.
		aim=_fort_aim(team,turret.pivot(team)) if plink else game.forward(team)
	else:
		var victim: Node3D=target.rider;var from: Vector3=turret.pivot(team)
		var distance:=from.distance_to(victim.global_position)
		var lead: Vector3=victim.velocity*distance/turret.SPEED*float(skill.lead)
		var drop: float=.5*turret.GRAVITY*pow(distance/turret.SPEED,2)
		aim=(victim.global_position+Vector3.UP*(1.0+drop)+lead-from)
		aim=aim.rotated(Vector3.UP,sin(now*2.3+float(id.hash()%7))*float(skill.aim))
	rider.set_meta("bot_aim",aim.normalized())
	if (plink or not target.is_empty()) and not memo.cooling and not turret.overheated(team,now):turret.request_fire(id,aim.normalized(),now)
	elif target.is_empty():
		var angles:Array=turret.solve(team,aim.normalized());turret.row(team).yaw=lerpf(float(turret.row(team).yaw),angles[0],.1)
	return rider.global_position

func _fort_aim(team: int,from: Vector3) -> Vector3:
	var best: Vector3=game.anchor(1-team);var distance:=INF
	for blockid in game.party.state.longball.blocks:
		var entry: Dictionary=game.party.state.longball.blocks[blockid]
		if entry.scored or int(entry.team)==team:continue
		var block: RigidBody3D=game.toys().body(str(blockid))
		if not is_instance_valid(block):continue
		var angles: Array=game.turret.solve(team,(block.global_position-from).normalized())
		if absf(float(angles[0]))>=game.turret.YAW_LIMIT-.01:continue
		var d:=from.distance_to(block.global_position)
		if d<distance:distance=d;best=block.global_position+Vector3.UP*.5
	return best-from

func _gunner_target(team: int,self_id: String) -> Dictionary:
	var turret: RefCounted=game.turret;var from: Vector3=turret.pivot(team);var best: Dictionary={};var score:=INF
	for id in game.party.state.roster:
		if int(game.team_of(id))==team or id==self_id:continue
		var rider: Node3D=game.party._riders().get(id)
		if not is_instance_valid(rider) or float(rider.get("knock_t"))>0:continue
		if float(game.party.state.roster[id].get("tag_immune_until",0))>float(game.party.state.elapsed):continue
		var offset:=rider.global_position-from;var distance:=offset.length()
		if distance>30 or _covered(from,rider.global_position+Vector3.UP*1.1):continue
		var angles: Array=turret.solve(team,offset.normalized())
		if absf(game.forward(team).rotated(Vector3.UP,angles[0]).signed_angle_to(Vector3(offset.x,0,offset.z),Vector3.UP))>.12:continue
		# Chargers closing on our fort matter most; a far slugger is a poor target.
		var local: Vector3=game.field.affine_inverse()*rider.global_position
		var threat:=distance-(8.0 if local.x*RULES.side(team)>0 else 0.0)
		if threat<score:score=threat;best={"rider":rider,"id":id}
	return best

# --- Charger --------------------------------------------------------------------
func _charger(id: String,rider: Node3D) -> Vector3:
	var team:=int(game.team_of(id));var now:=float(game.party.state.elapsed);var memo:=_memo(id);var skill:=level(rider)
	var row: Dictionary=game.party.state.roster[id]
	var danger:=_under_fire(team,rider,now)
	if danger and now>float(memo.cover_until) and now>=float(memo.get("brave_until",-1.0)):
		# Decide once per burst: duck behind the nearest sandbags, or brave the barrage.
		if randf()<float(skill.caution):
			memo.cover=_cover_spot(team,rider.global_position);memo.cover_until=now+1.2+randf()*.8
			memo.brave_until=float(memo.cover_until)+DASH_AFTER_COVER # then leapfrog forward
		else:memo.brave_until=now+1.6
	if int(row.get("pressure",0))>=2 and now>=float(memo.next_dive):
		memo.next_dive=now+2.5;game.action(id,"dive")
	if now<float(memo.cover_until) and memo.cover is Vector3 and (memo.cover as Vector3).is_finite():
		if not _turret_live(1-team,now):memo.cover_until=now
		return memo.cover
	var target:=_melee_target(team,id,rider)
	if target.is_empty():return game.anchor(1-team)
	var at: Vector3=target.at;var offset:=at-rider.global_position;offset.y=0
	if offset.length()<float(target.reach):
		rider.rotation.y=atan2(-offset.x,-offset.z)
		if now>=float(memo.next_swing):
			var before:=int(row.get("swing_seq",0));game.action(id,"use")
			if int(row.get("swing_seq",0))>before:memo.next_swing=now+float(skill.swing)
		return rider.global_position
	return target.stand

func _turret_live(team: int,now: float) -> bool:
	var turret: Dictionary=game.turret.row(team)
	return str(turret.get("gunner",""))!="" and not game.turret.overheated(team,now)

func _under_fire(team: int,rider: Node3D,now: float) -> bool:
	var enemy:=1-team;var turret: Dictionary=game.turret.row(enemy)
	if not _turret_live(enemy,now) or now>float(turret.fire_until)+.4:return false
	var to_me: Vector3=rider.global_position-game.turret.pivot(enemy);to_me.y=0
	var barrel: Vector3=game.forward(enemy).rotated(Vector3.UP,float(turret.yaw))
	return absf(barrel.signed_angle_to(to_me,Vector3.UP))<.28 and to_me.length()<30

func _cover_spot(team: int,from: Vector3) -> Vector3:
	var enemy_gun: Vector3=game.turret.pivot(1-team);var best:=Vector3.INF;var distance:=INF
	for index in RULES.COVERS.size():
		var centre: Vector3=game.ground(RULES.cover_local(index))+Vector3.UP*1.2
		var away:=centre-enemy_gun;away.y=0
		var spot:=centre+away.normalized()*(RULES.COVER_DEPTH*.5+.7)
		var d:=from.distance_to(spot)
		if d<distance:distance=d;best=spot
	return best

## True when a sandbag wall blocks the line from the gun to the target's chest.
func _covered(from: Vector3,to: Vector3) -> bool:
	var inverse: Transform3D=game.field.affine_inverse();var a: Vector3=inverse*from;var b: Vector3=inverse*to
	for index in RULES.COVERS.size():
		var centre:=RULES.cover_local(index);var half:=Vector3(RULES.COVER_DEPTH*.5,RULES.COVER_HEIGHT,float(RULES.COVERS[index][2])*.5)
		var floor_y: float=(inverse*game.ground(centre)).y
		if AABB(Vector3(centre.x-half.x,floor_y,centre.z-half.z),Vector3(half.x*2,half.y,half.z*2)).intersects_segment(a,b)!=null:return true
	return false

## Prefer a reachable enemy gunner, then a nearby enemy rider, then the nearest standing block.
func _melee_target(team: int,self_id: String,rider: Node3D) -> Dictionary:
	var from: Vector3=rider.global_position;var now:=float(game.party.state.elapsed)
	var gunner:=str(game.turret.row(1-team).get("gunner",""))
	var gun_rider: Node3D=game.party._riders().get(gunner)
	if gunner!="" and is_instance_valid(gun_rider) and from.distance_to(gun_rider.global_position)<9:
		# Approach from behind the stand, where the gunner's back (and legs) hang in reach.
		var behind: Vector3=game.turret.mount_point(1-team);behind.y=from.y
		return {"at":gun_rider.global_position,"stand":behind,"reach":2.1}
	var best: Dictionary={};var distance:=INF
	for id in game.party.state.roster:
		if int(game.team_of(id))==team or id==self_id:continue
		var other: Node3D=game.party._riders().get(id)
		if not is_instance_valid(other) or float(other.get("knock_t"))>0 or float(game.party.state.roster[id].get("tag_immune_until",0))>now:continue
		var d:=from.distance_to(other.global_position)
		if d<5.5 and d<distance:distance=d;best={"at":other.global_position,"stand":other.global_position,"reach":1.6}
	if not best.is_empty():return best
	for blockid in game.party.state.longball.blocks:
		var entry: Dictionary=game.party.state.longball.blocks[blockid]
		if entry.scored or int(entry.team)==team:continue
		var block: RigidBody3D=game.toys().body(str(blockid))
		if not is_instance_valid(block):continue
		var stand: Vector3=block.global_position-game.forward(team)*1.35;stand.y=from.y
		var d:=from.distance_to(stand)
		if d<distance:distance=d;best={"at":block.global_position,"stand":stand,"reach":1.75}
	return best

# --- Slugger (the original tee behaviour, plus lobbing at the enemy gunner) -------
func _slugger(id: String,rider: Node3D) -> Vector3:
	var row: Dictionary=game.party.state.roster[id];var team:=int(game.team_of(id));var target: Dictionary=game._team_row(team);var elapsed:=float(game.party.state.elapsed)
	var goal: Vector3=game.spawn(id,0)
	var incoming: RigidBody3D=game.toys().body(game.bag_id(1-team))
	if is_instance_valid(incoming) and game._team_row(1-team).phase=="flight":
		var projected: Vector3=incoming.global_position+incoming.linear_velocity*.25
		if game._segment_distance(rider.global_position+Vector3.UP,incoming.global_position,projected)<2.0:
			return rider.global_position+game.field.basis.z*(3.5 if int(row.batting_seat)%2==0 else -3.5)
	if target.phase!="ready":return goal+game.field.basis.z*sin(elapsed*1.5+float(row.batting_seat)*2)*2.0
	var delta: Vector3=game.anchor(team)-rider.global_position
	if Vector2(delta.x,delta.z).length()>2.05:return goal
	var skill: Dictionary=level(rider)
	var aim_at:=_slugger_target(team,int(target.shot))
	# Leading a rider is harder than hitting a block: riders get a wider miss.
	var miss:=float(skill.lob)*(1.4 if int(target.shot)%6==3 or int(target.shot)%8==1 else 1.0);aim_at+=Vector3(sin(elapsed*3.1+float(row.batting_seat))*miss,0,cos(elapsed*2.3)*miss)
	rider.set_meta("bot_aim",game._bot_aim(team,aim_at))
	rider.rotation.y=atan2(-delta.x,-delta.z)
	if elapsed>=float(row.get("cpu_next_swing",.3+int(row.batting_seat)*.2)) and elapsed-float(target.last_contact)>.60:
		var before:=int(row.swing_seq);game.action(id,"use")
		if int(row.swing_seq)>before:row.cpu_next_swing=elapsed+.86*float(skill.swing)/.8
	return goal

func _slugger_target(team: int,shot: int) -> Vector3:
	var enemy_gun:=str(game.turret.row(1-team).get("gunner",""))
	var gun_rider: Node3D=game.party._riders().get(enemy_gun)
	if enemy_gun!="" and is_instance_valid(gun_rider) and shot%8==1:return gun_rider.global_position+Vector3.UP*.4
	var candidates: Array=[]
	for blockid in game.party.state.longball.blocks:
		var blockrow: Dictionary=game.party.state.longball.blocks[blockid]
		if int(blockrow.team)!=team and not blockrow.scored and is_instance_valid(game.toys().body(str(blockid))):candidates.append(game.toys().body(str(blockid)).global_position)
	if not candidates.is_empty() and shot%6!=3:return candidates[posmod(shot+team,candidates.size())]
	for other in game.party.state.roster:
		if int(game.team_of(other))!=team and is_instance_valid(game.party._riders().get(other)):
			var victim: Node3D=game.party._riders()[other];return victim.global_position+Vector3.UP*1.0+victim.velocity*.35
	return game.anchor(1-team)
