extends "res://player/player.gd"
# Use the actual rider's collision/correct curb step without input or visuals.
func _ready(): set_physics_process(false)
func _physics_process(_delta): pass
