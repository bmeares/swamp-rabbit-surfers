extends RefCounted
# Slugger mortar (host authority): a team baseball explodes where it lands, on a
# block, the ground or a rider. Enemy blocks in range take a radial impulse with
# falloff; enemy riders in range are knocked down. Friendly fire is off.
const BLOCK_RADIUS:=2.6
const RIDER_RADIUS:=2.2
const BLOCK_IMPULSE:=2.8      # at the centre, linear falloff to zero at BLOCK_RADIUS
const BLOCK_LIFT:=2.2
const SPLASH_HOLD:=.9
const SPLASH_PUSH:=6.5
const DIRECT_HOLD:=1.1
const BIG_WORD:="KA-BOOM!"
const SMALL_WORD:="BOOM!"

var game: RefCounted
func _init(owner: RefCounted): game=owner

## `direct_victim` already took the direct hit and its score; `direct_block` likewise.
func explode(team: int,at: Vector3,launcher: String,direct_victim:="",direct_block:="") -> Dictionary:
	var party: Node=game.party;var lb: Dictionary=party.state.longball
	var result: Dictionary={"blocks":0,"riders":0}
	if not at.is_finite():return result
	result.blocks=_push_blocks(team,at,launcher,direct_block)
	result.riders=_splash_riders(team,at,launcher,direct_victim)
	var big: bool=direct_victim!="" or direct_block!="" or int(result.blocks)+int(result.riders)>=2
	lb.boom_seq+=1;lb.boom_at=game._array(at);lb.boom_radius=BLOCK_RADIUS
	game._event("boom",at+Vector3.UP*1.4,team,launcher,direct_victim,BIG_WORD if big else SMALL_WORD)
	return result

func _push_blocks(team: int,at: Vector3,launcher: String,direct_block: String) -> int:
	var party: Node=game.party;var count:=0
	for id in party.state.longball.blocks:
		var entry: Dictionary=party.state.longball.blocks[id]
		if entry.scored or int(entry.team)==team:continue
		var block: RigidBody3D=game.toys().body(str(id))
		if not is_instance_valid(block):continue
		var offset:=block.global_position-at;var distance:=offset.length()
		if distance>BLOCK_RADIUS:continue
		var falloff:=1.0-distance/BLOCK_RADIUS
		if str(id)==direct_block:falloff=maxf(falloff,.6)
		var radial:=Vector3(offset.x,0,offset.z)
		radial=radial.normalized() if radial.length_squared()>.01 else game.forward(team)
		# Splash never steals a block a charger or gunner just hit; the direct hit keeps full credit.
		game._mark_block(str(id),launcher,float(party.state.elapsed),"block_mortar",str(id)!=direct_block)
		# Applied above centre so a column tips outward rather than sliding.
		game.toys().impulse_prop(str(id),radial*BLOCK_IMPULSE*falloff+Vector3.UP*BLOCK_LIFT*falloff,Vector3.UP*.45-radial*.1)
		count+=1
	return count

func _splash_riders(team: int,at: Vector3,launcher: String,direct_victim: String) -> int:
	var party: Node=game.party;var count:=0;var riders: Dictionary=party._riders()
	for id in party.state.roster:
		if id==direct_victim or int(game.team_of(id))==team:continue
		var rider: Node3D=riders.get(id)
		if not is_instance_valid(rider):continue
		var centre:=rider.global_position+Vector3.UP*.9
		if centre.distance_to(at)>RIDER_RADIUS:continue
		var away:=rider.global_position-at;away.y=0
		var push:=Vector2(away.x,away.z).normalized()*SPLASH_PUSH if away.length_squared()>.01 else Vector2.ZERO
		if not game.knockdown(id,launcher,push,SPLASH_HOLD):continue
		count+=1
		if game.allowed(launcher):
			game.rules.award(launcher,game.rules.SCORE_SPLASH,"splash","Splash +%d"%game.rules.SCORE_SPLASH)
			party.state.roster[launcher].splashes=int(party.state.roster[launcher].get("splashes",0))+1
		game._event("splash",rider.global_position+Vector3.UP*2.4,team,launcher,id,"+%d"%game.rules.SCORE_SPLASH)
	return count

## Ballistic landing point for the presentation ring (no drag, same as the ball).
## Solves against the floor height under the launch point, then snaps to the floor there:
## two ground queries per frame instead of a stepped search.
static func predict_landing(origin: Vector3,velocity: Vector3,gravity: float,origin_floor: float,floor_y: Callable) -> Vector3:
	var drop: float=origin.y-origin_floor
	var t:=(velocity.y+sqrt(maxf(0.0,velocity.y*velocity.y+2.0*gravity*drop)))/maxf(.001,gravity)
	var landing:=origin+Vector3(velocity.x,0,velocity.z)*t
	landing.y=float(floor_y.call(landing))
	return landing
