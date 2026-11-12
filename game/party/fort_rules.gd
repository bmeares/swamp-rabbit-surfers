extends RefCounted
# Fort Fight arena layout, scoring and fort rebuild rules (host authority).
# Field-local coordinates: team 0 defends -x, team 1 defends +x, the play lane is
# centred on z=BAG_Z. Layout is point-symmetric so neither side has a better lane.

# --- Arena layout ---
const BAG_Z:=18.0
const BAY_X:=17.0            # slugger tee, behind the fort
const FORT_X:=12.0           # fort wall line
const BLOCK_SIZE:=Vector3(1.20,1.35,1.75)
# [z offset, levels]. Two three-high gate towers frame a 2.75 m gate that low
# mortar shots and chargers can use; 10 blocks per team, 20 + 2 balls = 22 bodies.
const FORT_COLUMNS:=[[-4.2,2],[-2.25,3],[2.25,3],[4.2,2]]
const TURRET_X:=14.4         # beside and just behind the fort
const TURRET_Z:=7.6          # team 0 at +z, team 1 at -z (point symmetry)
const STAND_SIZE:=Vector3(1.9,1.05,1.9)
const MOUNT_RANGE:=2.7
# [x, z offset, length]; team-neutral, point-symmetric sandbag walls.
const COVERS:=[[0.0,0.0,2.6],[-6.6,3.3,2.4],[6.6,-3.3,2.4],[-3.2,-5.4,2.2],[3.2,5.4,2.2]]
const COVER_HEIGHT:=1.1
const COVER_DEPTH:=.75
const HALF_LENGTH:=24.0
const HALF_WIDTH:=10.5

# --- Scoring ---
const SCORE_BLOCK:=1
const SCORE_TAG:=3           # mortar direct hit on a rider
const SCORE_SPLASH:=1        # mortar splash knockdown
const SCORE_BONK:=2          # melee bat bonk
const SCORE_TURRET_KO:=2       # tuned up from 1: CPU matches showed gunners under 12% of points     # turret pressure knockdown
const SCORE_FORT_DOWN:=5
const SOURCES:=["block_mortar","block_melee","block_turret","tag","splash","bonk","turret","fort_down"]
const ROLE_OF_SOURCE:={"block_mortar":"slugger","tag":"slugger","splash":"slugger","block_melee":"charger","bonk":"charger","block_turret":"gunner","turret":"gunner","fort_down":"team"}

# --- Rider hit capsule (shared by melee, turret balls and mortar tags) ---
const RIDER_FEET:=.35        # capsule segment, metres above the rider root
const RIDER_HEAD:=1.55
const RIDER_RADIUS:=.40      # bat and turret balls; add the projectile's own radius
const TAG_REACH:=.30         # mortar ball (radius .42) vs rider: deliberately tighter (tuned)

# --- Knockdowns and recovery ---
const STAGGER:=.3            # knock seconds at or below this are a stumble, not a knockdown
const STAGGER_HOLD:=.2       # turret ball stumble
const CLASH_HOLD:=.25        # bat-clash stumble (must stay <= STAGGER)
const KNOCK_IMMUNITY:=1.8    # after getting up
const FORT_REBUILD_DELAY:=9.0     # was 4.0: CPU matches levelled forts every 15-20 s

var game: RefCounted
func _init(owner: RefCounted): game=owner

static func side(team: int) -> float: return -1.0 if team==0 else 1.0
static func column_count() -> int: return FORT_COLUMNS.size()
static func blocks_per_team() -> int:
	var total:=0
	for column in FORT_COLUMNS:total+=int(column[1])
	return total
static func block_id(team: int,column: int,level: int) -> String: return "fort_%d_%d_%d"%[team,column,level]
static func block_local(team: int,column: int,level: int) -> Vector3:
	return Vector3(side(team)*FORT_X,BLOCK_SIZE.y*(level+.5)+.025,BAG_Z+float(FORT_COLUMNS[column][0]))
static func turret_local(team: int) -> Vector3: return Vector3(side(team)*TURRET_X,0,BAG_Z-side(team)*TURRET_Z)
static func cover_local(index: int) -> Vector3: return Vector3(float(COVERS[index][0]),0,BAG_Z+float(COVERS[index][1]))

func new_state() -> Dictionary:
	var by_source: Dictionary={}
	for source in SOURCES:by_source[source]=[0,0]
	return {"by_source":by_source,"rebuild_at":[-1.0,-1.0],"fort_down_seq":0,"fort_down_team":-1,"fort_down_at":[0,0,0],
		"bonk_seq":0,"bonk_at":[0,0,0],"bonk_word":"","smash_seq":0,"smash_at":[0,0,0],"smash_word":"",
		"boom_seq":0,"boom_at":[0,0,0],"boom_radius":0.0,"clang_seq":0,"clang_at":[0,0,0]}

## Awards points to `actor`'s team and records the scoring source for balance reports.
func award(actor: String,points: int,source: String,feedback: String) -> bool:
	var party: Node=game.party
	if not party.state.roster.has(actor):return false
	var team:=int(game.team_of(actor));var lb: Dictionary=party.state.longball
	lb.totals[team]+=points
	var bucket: Array=lb.by_source.get_or_add(source,[0,0]);bucket[team]+=points
	var row: Dictionary=party.state.roster[actor]
	row.points=int(row.get("points",0))+points;row.best=int(row.points);row.feedback=feedback
	var target: Dictionary=game._team_row(team);target.feedback=feedback;target.last_hit_at=float(party.state.elapsed)
	return true

func standing_blocks(team: int) -> int:
	var count:=0
	for row: Dictionary in game.party.state.longball.blocks.values():
		if int(row.team)==team and not row.scored:count+=1
	return count

## Called after a block scores: a fully levelled fort pays the attackers and schedules a rebuild.
func check_fort_down(team: int,attacker: String,elapsed: float):
	var lb: Dictionary=game.party.state.longball
	if standing_blocks(team)>0 or float(lb.rebuild_at[team])>=0:return
	lb.rebuild_at[team]=elapsed+FORT_REBUILD_DELAY
	var at: Vector3=game.ground(Vector3(side(team)*FORT_X,0,BAG_Z))+Vector3.UP*2.4
	lb.fort_down_seq+=1;lb.fort_down_team=team;lb.fort_down_at=game._array(at)
	if game.party.state.roster.has(attacker) and int(game.team_of(attacker))!=team:
		award(attacker,SCORE_FORT_DOWN,"fort_down","FORT DOWN +%d"%SCORE_FORT_DOWN)
	else:
		lb.totals[1-team]+=SCORE_FORT_DOWN;lb.by_source.fort_down[1-team]+=SCORE_FORT_DOWN
	game._event("fort_down",at,1-team,attacker)

func rebuild_tick(elapsed: float):
	var lb: Dictionary=game.party.state.longball
	for team in 2:
		var due:=float(lb.rebuild_at[team])
		if due<0 or elapsed<due:continue
		lb.rebuild_at[team]=-1.0
		rebuild(team)
		_push_back_attackers(team)

func rebuild(team: int):
	var toys: Node=game.toys()
	for column in column_count():
		for level in int(FORT_COLUMNS[column][1]):
			var id:=block_id(team,column,level)
			if is_instance_valid(toys.body(id)):toys.remove_prop(id)
			game.spawn_block(team,column,level)
	game._event("rebuild",game.ground(Vector3(side(team)*FORT_X,0,BAG_Z))+Vector3.UP*2.0,team,"")

func _push_back_attackers(team: int):
	# Enemy chargers inside the rebuilt half return to their own half so the
	# fresh fort is not instantly re-farmed; defenders stay where they are.
	var party: Node=game.party
	for id in party.state.roster:
		if int(game.team_of(id))==team:continue
		var rider: Node3D=party._riders().get(id)
		if not is_instance_valid(rider):continue
		var local: Vector3=game.field.affine_inverse()*rider.global_position
		if local.x*side(team)>2.0:party._effect(id,"rescue",game.spawn(id,0),Vector2.ZERO)
