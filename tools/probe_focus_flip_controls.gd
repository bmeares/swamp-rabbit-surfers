# Verify an old/new focus project actually runs its selected predicate.
extends SceneTree
const FOCUS = preload("res://world/focus.gd")

func _initialize() -> void:
	var results := {
		"old_only_cell": FOCUS.contains(Vector2(-5964.0, -6324.0)),
		"new_only_cell": FOCUS.contains(Vector2(1964.0, -2692.0)),
	}
	print("FOCUS_FLIP_CONTROLS ", JSON.stringify(results))
	quit(0)
