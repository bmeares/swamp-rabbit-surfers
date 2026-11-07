extends "res://interact/swim.gd"
func water_at(at: Vector2) -> Dictionary:
 return {"depth":2.0 if at.x<2 else 0.0,"kind":"river" if at.x<2 else "none"}
