extends RefCounted
# Session-only input: keep network snapshots small and reject unknown stage identifiers.
const MAX_STAGES := 16
const KINDS := ["race", "bumper", "shootout", "ctf", "soccer", "jetpack_race", "jetpack_battle","manhunt","crown_chase","bulldog","cornhole","balloon_pop","platform_climb"]
const COURSES := ["falls", "downtown", "unity"]

static func sanitize(value: Variant) -> Array:
 var stages: Array = []
 if not value is Array: return stages
 for entry in value.slice(0,MAX_STAGES):
  if not entry is Dictionary: continue
  var kind := str(entry.get("kind",""))
  var course := str(entry.get("course","falls"))
  if kind in KINDS and course in COURSES: stages.append({"kind":kind,"course":course})
 return stages if stages.size()>=2 else []

static func winner(ballots: Dictionary, roster: Dictionary, fallback: String) -> String:
 var counts := {}
 for course in COURSES: counts[course]=0
 for id in ballots:
  if roster.has(id) and not roster[id].get("bot",false) and counts.has(ballots[id]): counts[ballots[id]]+=1
 var best := fallback if fallback in COURSES else COURSES[0]
 # Ties keep the scheduled course if tied, otherwise canonical course order.
 for course in COURSES:
  if counts[course]>counts[best]: best=course
 return best
