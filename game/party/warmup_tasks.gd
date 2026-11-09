extends RefCounted
# Progress observes real local/authoritative actions. It never awards match points
# or counts a press that missed its target as a successful sporting action.
const TASKS:={
 "soccer":[["pass_hits","Pass"],["shot_hits","Power shot"]],
 "platform_climb":[["pump","Pump"],["gold_landings","Gold landing"]],
 "shootout":[["shot_seq","Fire"],["points","Tag"]],
 "baseball":[["launches","Bat a ball"],["points","Break cover or tag"]],
 "greenville_race":[["pickups","Collect item"],["earned_boosts","Earn boost"]],
 "manhunt":[["points","Score"]]
}
const GUIDES:={
 "soccer":"Beside the ball: tap {fire} for a pass. Hold, then release for a power shot.",
 "platform_climb":"Press {jump} as you touch a trampoline to pump. Steer onto the gold pad.",
 "shootout":"Aim the crosshair at a rival and press {fire}. Move around cover to find a clear shot.",
 "baseball":"Swing at your team's ball with {fire}. Aim with {look}: low to break cover (+1), loft to tag riders (+3). Keep moving!",
 "greenville_race":"Tap {jump} for a short hop; hold for height. Brake into bends; draft and land facing forward for boost.",
 "manhunt":"Runners: reach a new lit refuge. Hunter: catch a runner. Everyone takes a turn."
}
static func sample(kind: String,row: Dictionary,rider: Node=null) -> Dictionary:
 var out: Dictionary={}
 for task in TASKS.get(kind,[]):
  var key: String=task[0]
  if key=="pump":out[key]=int(rider.get("bounce_pump_serial")) if is_instance_valid(rider) and rider.get("bounce_pump_serial")!=null else 0
  elif kind=="greenville_race":out[key]=int(row.get("race",{}).get(key,0))
  else:out[key]=int(row.get(key,0))
 return out

static func observe(progress: Dictionary,kind: String,id: String,values: Dictionary) -> Dictionary:
 var current: Dictionary=progress.get_or_add(id,{"baseline":values.duplicate(),"done":{}})
 for task in TASKS.get(kind,[]):
  var key: String=task[0]
  if int(values.get(key,0))>int(current.baseline.get(key,0)):current.done[key]=true
 return current.done
