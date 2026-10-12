extends "res://crowd/traffic.gd"
var active := true
var samples := 0
var dropped := 0
func _closed(point: Vector2) -> bool:
	samples += 1
	return active and point.x >= 10.0 and point.x <= 20.0
func _closure_any() -> bool: return active
func _seen(_xz: Vector2, _player: Vector2) -> bool: return true
func _drop(car: Dictionary):
	dropped += 1
	cars.erase(car)
