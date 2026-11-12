extends RefCounted
# A real Player capsule whose input actions come from a held-key dictionary,
# so tests drive the production movement code exactly as a keyboard would.
class Human extends "res://player/player.gd":
 var keys: Dictionary={}
 var _was: Dictionary={}
 func _ready():
  appearance=normalize({})
  set_physics_process(false)
 func _physics_process(_dt):pass
 func _ip(action: String) -> bool:return float(keys.get(action,0.0))>.5
 func _ijp(action: String) -> bool:return _ip(action) and float(_was.get(action,0.0))<=.5
 func _ijr(action: String) -> bool:return not _ip(action) and float(_was.get(action,0.0))>.5
 func _iax(negative: String,positive: String) -> float:return float(keys.get(positive,0.0))-float(keys.get(negative,0.0))
 func step(dt: float):
  _physics_process_body(dt);_was=keys.duplicate()
