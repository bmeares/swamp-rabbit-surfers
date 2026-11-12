extends RefCounted
# Charger melee (host authority): every swing's swept bat shaft is tested against
# enemy fort blocks and enemy riders, once per target per swing. Bonks knock the
# victim down (and off a turret); blocks take a strong impulse along the swing.
const RULES:=preload("res://party/fort_rules.gd")
const PHASE_START:=.10        # seconds into the swing clip when the bat becomes live
const PHASE_END:=.52
const BAT_RADIUS:=.12
const BLOCK_IMPULSE:=7.0      # along the swing; one or two good hits topple a column
const BLOCK_LIFT:=1.4
const BLOCK_LEVER:=.52        # impulse applied this far above the block centre
const BONK_PUSH:=8.5
const BONK_HOLD:=1.3          # ragdoll knockdown seconds
const CLASH_DISTANCE:=.24
const CLASH_PUSH:=4.0
const BONK_WORDS:=["BONK!","POW!","BOP!"]
const SMASH_WORDS:=["WHAM!","CRACK!"]
const SAMPLES:=[0.0,.35,.7,1.0]
const MAX_BLOCKS_PER_SWING:=2
const VICTIM_RANGE:=3.0       # horizontal cap from the host-known attacker (guest shafts included)
const GUNNER_REACH_DOWN:=.9
const HEAD_POP:=2.4           # bonk word floats this far above the victim's feet

var game: RefCounted
var _hits: Dictionary={}       # attacker -> {"seq":swing_seq,"targets":{id:true}}
var _word_index:=0
func _init(owner: RefCounted): game=owner
func reset(): _hits.clear()

func live(phase: float) -> bool: return phase>=PHASE_START and phase<=PHASE_END

func _already(attacker: String,seq: int,target: String) -> bool:
	var entry: Dictionary=_hits.get(attacker,{})
	if int(entry.get("seq",-1))!=seq:
		entry={"seq":seq,"targets":{}};_hits[attacker]=entry
	if entry.targets.has(target):return true
	entry.targets[target]=true
	return false

static func swing_direction(shaft: Array,old: Array,fallback: Vector3) -> Vector3:
	var motion: Vector3=shaft[1]-old[1];motion.y=0
	if motion.length_squared()<.0004:motion=Vector3(fallback.x,0,fallback.z)
	return motion.normalized() if motion.length_squared()>.0001 else Vector3.FORWARD

## Sweeps one bat interval. `roots` maps rider id -> lag-compensated root (may be empty).
func sweep(attacker: String,shaft: Array,old: Array,phase: float,at: float,roots: Dictionary={}):
	if not live(phase) or shaft.size()!=2 or old.size()!=2:return
	var party: Node=game.party
	if not game.allowed(attacker):return
	var seq:=int(party.state.roster[attacker].get("swing_seq",0))
	var team:=int(game.team_of(attacker))
	var actor: Node3D=party._riders().get(attacker)
	if not is_instance_valid(actor):return
	var forward:Vector3=-actor.global_basis.z
	var direction:=swing_direction(shaft,old,forward)
	_sweep_riders(attacker,team,seq,shaft,old,direction,at,roots,actor.global_position)
	_sweep_blocks(attacker,team,seq,shaft,old,direction,actor.global_position,at)

func _sweep_riders(attacker: String,team: int,seq: int,shaft: Array,old: Array,direction: Vector3,at: float,roots: Dictionary,origin: Vector3):
	var party: Node=game.party;var riders: Dictionary=party._riders()
	for id in party.state.roster:
		if id==attacker or int(game.team_of(id))==team:continue
		var rider: Node3D=riders.get(id)
		if not is_instance_valid(rider):continue
		var root: Vector3=roots.get(id,rider.global_position)
		if Vector2(root.x-origin.x,root.z-origin.z).length()>VICTIM_RANGE:continue
		var bottom:=root+Vector3.UP*RULES.RIDER_FEET;var top:=root+Vector3.UP*RULES.RIDER_HEAD
		# A gunner's legs hang over the stand edge: a ground-level bat reaches them.
		if game.turret.gunner_team(id)>=0:bottom=root-Vector3.UP*GUNNER_REACH_DOWN
		if _distance_to_capsule(shaft,old,bottom,top)>RULES.RIDER_RADIUS+BAT_RADIUS:continue
		if _already(attacker,seq,id):continue
		bonk(attacker,id,direction,at)

func _distance_to_capsule(shaft: Array,old: Array,bottom: Vector3,top: Vector3) -> float:
	var best:=INF
	for t: float in SAMPLES:
		var a: Vector3=old[0].lerp(old[1],t);var b: Vector3=shaft[0].lerp(shaft[1],t)
		var pair:=Geometry3D.get_closest_points_between_segments(a,b,bottom,top)
		best=minf(best,pair[0].distance_to(pair[1]))
	var along:=Geometry3D.get_closest_points_between_segments(shaft[0],shaft[1],bottom,top)
	return minf(best,along[0].distance_to(along[1]))

func bonk(attacker: String,victim: String,direction: Vector3,_at: float) -> bool:
	var push:=Vector2(direction.x,direction.z).normalized()*BONK_PUSH
	if not game.knockdown(victim,attacker,push,BONK_HOLD):return false
	var party: Node=game.party;var lb: Dictionary=party.state.longball
	var rider: Node3D=party._riders().get(victim)
	var word:=_next_word(str(lb.get("bonk_word","")))
	game.rules.award(attacker,game.rules.SCORE_BONK,"bonk","%s +%d"%[word.trim_suffix("!"),game.rules.SCORE_BONK])
	party.state.roster[attacker].bonks=int(party.state.roster[attacker].get("bonks",0))+1
	var where: Vector3=rider.global_position+Vector3.UP*HEAD_POP
	lb.bonk_seq+=1;lb.bonk_at=game._array(where);lb.bonk_word=word
	game._event("bonk",where,int(game.team_of(attacker)),attacker,victim,word)
	return true

func _next_word(previous: String) -> String:
	_word_index=(_word_index+1+randi()%(BONK_WORDS.size()-1))%BONK_WORDS.size()
	var word: String=BONK_WORDS[_word_index]
	if word==previous:word=BONK_WORDS[(_word_index+1)%BONK_WORDS.size()]
	return word

func _sweep_blocks(attacker: String,team: int,seq: int,shaft: Array,old: Array,direction: Vector3,origin: Vector3,at: float):
	var party: Node=game.party;var toys: Node=game.toys()
	var extent: Vector3=game.rules.BLOCK_SIZE*.5+Vector3.ONE*BAT_RADIUS
	var box:=AABB(-extent,extent*2)
	for id in party.state.longball.blocks:
		var entry: Dictionary=party.state.longball.blocks[id]
		if entry.scored or int(entry.team)==team:continue
		var block: RigidBody3D=toys.body(str(id))
		if not is_instance_valid(block) or block.global_position.distance_to(origin)>4.0:continue
		if not _hits_box(block.global_transform.affine_inverse(),box,shaft,old):continue
		var entry_hits: Dictionary=_hits.get(attacker,{})
		if int(entry_hits.get("seq",-1))==seq and int(entry_hits.get("blocks",0))>=MAX_BLOCKS_PER_SWING:return
		if _already(attacker,seq,str(id)):continue
		_hits[attacker].blocks=int(_hits[attacker].get("blocks",0))+1
		smash(attacker,str(id),block,direction,at)

static func _hits_box(inverse: Transform3D,box: AABB,shaft: Array,old: Array) -> bool:
	if box.intersects_segment(inverse*shaft[0],inverse*shaft[1])!=null:return true
	for t: float in SAMPLES:
		if box.intersects_segment(inverse*old[0].lerp(old[1],t),inverse*shaft[0].lerp(shaft[1],t))!=null:return true
	return false

func smash(attacker: String,blockid: String,block: RigidBody3D,direction: Vector3,at: float):
	var party: Node=game.party;var lb: Dictionary=party.state.longball
	game._mark_block(blockid,attacker,at,"block_melee")
	game.toys().impulse_prop(blockid,direction*BLOCK_IMPULSE+Vector3.UP*BLOCK_LIFT,Vector3.UP*BLOCK_LEVER)
	var where: Vector3=block.global_position+Vector3.UP*1.0
	var word: String=SMASH_WORDS[int(lb.smash_seq)%SMASH_WORDS.size()]
	lb.smash_seq+=1;lb.smash_at=game._array(where);lb.smash_word=word
	game._event("smash",where,int(game.team_of(attacker)),attacker,"",word)

## Two enemy bats meeting mid-swing: both riders stagger. Host tick, after shafts update.
func clash_tick(phases: Dictionary,at: float):
	var party: Node=game.party;var ids: Array=phases.keys()
	for a in ids.size():
		for b in range(a+1,ids.size()):
			var left: String=ids[a];var right: String=ids[b]
			if int(game.team_of(left))==int(game.team_of(right)):continue
			var one: Array=game.shafts.get(left,[]);var two: Array=game.shafts.get(right,[])
			if one.size()!=2 or two.size()!=2:continue
			var pair:=Geometry3D.get_closest_points_between_segments(one[0],one[1],two[0],two[1])
			if pair[0].distance_to(pair[1])>CLASH_DISTANCE:continue
			# A guest can disconnect between its shaft RPC and this tick.
			if not party.state.roster.has(left) or not party.state.roster.has(right):continue
			var seq_l:=int(party.state.roster[left].swing_seq);var seq_r:=int(party.state.roster[right].swing_seq)
			if _already(left,seq_l,"clash") or _already(right,seq_r,"clash"):continue
			var mid: Vector3=(pair[0]+pair[1])*.5
			for id in [left,right]:
				var rider: Node3D=party._riders().get(id)
				if not is_instance_valid(rider):continue
				var away:=rider.global_position-mid;away.y=0
				party._effect(id,"stagger",rider.global_position,Vector2(away.x,away.z).normalized()*CLASH_PUSH,str(RULES.CLASH_HOLD))
			var lb: Dictionary=party.state.longball
			lb.clang_seq+=1;lb.clang_at=game._array(mid)
			game._event("clang",mid,-1,left,right,"CLANG!")
