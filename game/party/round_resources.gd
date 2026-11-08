extends RefCounted
# Competitive rounds borrow a rider without consuming Story stamina or gifts.
# Reset once at stage entry; ordinary state updates must never refill a rider.
const START := {"stamina":1.0,"stamina_rings":1,"sprint_exhausted":false,"sprinting":false,"_sprint_latch":false,"_sprint_idle":0.0,"air_hops_used":0,"_arena_walk_held":false,"_arena_walk_scheme":false}

static func capture(rider: Node) -> Dictionary:
 var saved: Dictionary={}
 for key: String in START:
  var value: Variant=rider.get(key)
  if value!=null:saved[key]=value
 return saved

static func begin(rider: Node):
 for key: String in START:
  if rider.get(key)!=null:rider.set(key,START[key])

static func restore(rider: Node,saved: Dictionary):
 for key: String in START:
  if saved.has(key) and rider.get(key)!=null:rider.set(key,saved[key])
