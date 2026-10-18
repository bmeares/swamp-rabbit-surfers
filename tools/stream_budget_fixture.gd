extends "res://world/world_builder.gd"
# Observe the production scheduler's actual request without building the city.
var received := -1.0
func _pump(budget_ms: float): received = budget_ms
func _wet(_dt: float): pass
