extends RefCounted
# Greenville Cup power stacks: Reedy-Rides-style Speed / Sprint / Jump tiers
# that persist through a race. Host-owned in roster[id].race.power; every peer
# applies them to the rider's party_stats each tick (prepare_rider).
# Story reference at max upgrades: cruise x1.25 (gear_speed), sprint x1.35 x1.5
# (legs), jump x1.45 and up to 14 decaying air hops. The Cup tops out a little
# under that so a maxed rider still fits the 12 m streets.
const KINDS:=["speed","sprint","jump"]
const MAX_TIER:=3
const SPEED_PER_TIER:=.07          # cruise multiplier per Speed tier (x1.21 at 3)
const SPRINT_MULT_PER_TIER:=.06    # extra sprint ceiling per Sprint tier (x1.40 at 3)
const SPRINT_CAPACITY_PER_TIER:=.55
const SPRINT_REFILL_PER_TIER:=.30
const JUMP_SCALE_PER_TIER:=.20     # hop height multiplier per Jump tier (x1.6 at 3: Story-style building hops)
const JUMP_HOPS_PER_TIER:=1        # extra air hops per Jump tier
const ORB_RADIUS:=2.4
const ORB_RESPAWN:=6.0             # seconds before the same orb serves the same rider again
const DROP_LIFE:=12.0
const MAX_DROPS:=6

static func empty() -> Dictionary:return {"speed":0,"sprint":0,"jump":0}

static func clean(value: Variant) -> Dictionary:
 var out:=empty()
 if value is Dictionary:
  for kind: String in KINDS:out[kind]=clampi(int(value.get(kind,0)),0,MAX_TIER)
 return out

static func total(power: Dictionary) -> int:
 return int(power.get("speed",0))+int(power.get("sprint",0))+int(power.get("jump",0))

## Total stacks allowed by this lap: everyone escalates through the race and is
## fully powered on the final lap (2 laps: 5 then 9; 3 laps: 3, 6, 9).
static func lap_cap(lap: int,laps: int) -> int:
 return clampi(ceili(float(MAX_TIER*KINDS.size())*float(clampi(lap,1,laps))/float(maxi(1,laps))),1,MAX_TIER*KINDS.size())

## Apply stacks to a racing profile (vehicle_rules.race_profile) in place.
static func apply(stats: Dictionary,power: Dictionary):
 var speed_tier:=int(power.get("speed",0));var sprint_tier:=int(power.get("sprint",0));var jump_tier:=int(power.get("jump",0))
 stats.speed=float(stats.speed)*(1.0+SPEED_PER_TIER*speed_tier)
 stats.accel=float(stats.accel)*(1.0+.05*speed_tier)
 stats.sprint_mult=1.22+SPRINT_MULT_PER_TIER*sprint_tier+float(stats.get("sprint_bonus",0.0))
 stats.sprint_capacity=float(stats.get("sprint_capacity",1.0))*(1.0+SPRINT_CAPACITY_PER_TIER*sprint_tier)
 stats.sprint_refill=float(stats.get("sprint_refill",1.0))*(1.0+SPRINT_REFILL_PER_TIER*sprint_tier)
 stats.hop_scale=float(stats.hop_scale)*(1.0+JUMP_SCALE_PER_TIER*jump_tier)
 stats.hops=int(stats.hops)+JUMP_HOPS_PER_TIER*jump_tier
 stats.power=power.duplicate()

## Host-side ceilings for a vehicle_rules.RACING row with these stacks (mirrors
## apply(), without building a stats dictionary): cruise speed, sprint multiplier.
static func cruise(profile: Dictionary,power: Dictionary) -> float:
 return float(profile.get("speed",20.0))*(1.0+SPEED_PER_TIER*clampi(int(power.get("speed",0)),0,MAX_TIER))
static func sprint_ceiling(profile: Dictionary,power: Dictionary) -> float:
 return 1.22+SPRINT_MULT_PER_TIER*clampi(int(power.get("sprint",0)),0,MAX_TIER)+float(profile.get("sprint_bonus",0.0))

## Which stack an orb raises: a fixed kind, or (for "any") the lowest not maxed.
static func grant(power: Dictionary,kind: String,cap_total: int,bonus: int) -> Array:
 var gained: Array=[]
 for n in 1+bonus:
  if total(power)>=cap_total:break
  var pick:=kind
  if pick=="any" or int(power.get(pick,0))>=MAX_TIER or n>0:
   pick="";var lowest:=MAX_TIER
   for k: String in KINDS:
    if int(power[k])<lowest:lowest=int(power[k]);pick=k
  if pick=="" or int(power[pick])>=MAX_TIER:break
  power[pick]=int(power[pick])+1;gained.append(pick)
 return gained

## Knock the highest stack loose (returns its kind, "" if none).
static func knock(power: Dictionary) -> String:
 var pick:="";var highest:=0
 for k: String in KINDS:
  if int(power[k])>highest:highest=int(power[k]);pick=k
 if pick!="":power[pick]=int(power[pick])-1
 return pick

## Height a jump-tier rider can reach from flat ground with every air hop
## (used to size roof steps and by CPU riders deciding on the high line).
static func reach(stats_hop_scale: float,hops: int) -> float:
 var h:=1.8*stats_hop_scale
 for i in hops:h+=1.5*stats_hop_scale*pow(.93,i+1)
 return h
