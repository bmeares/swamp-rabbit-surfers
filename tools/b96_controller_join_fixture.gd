extends RefCounted
class Crew extends "res://../tools/b84_couch_fixture.gd".Coop:
	func _slot_choices() -> Array: return [{"slot":0,"text":"Guest"}]
class Party extends Node:
	var main: Node
	func _id(_rider: Node) -> String: return "1"
class Cards extends RefCounted:
	var party: Node
	var panel: Control
	var editor: Control
	var buttons: Array[Button]=[]
	var dp:=1.0
