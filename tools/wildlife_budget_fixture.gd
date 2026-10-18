extends "res://world/wildlife.gd"
var activations := 0
func _ready(): pass
func _spawn(kind: String, data: Dictionary) -> Dictionary:
	activations += 1
	var animal := Node3D.new()
	add_child(animal)
	data.merge({"node":animal,"anim":null,"kind":kind})
	return data
