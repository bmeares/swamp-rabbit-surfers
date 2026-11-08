extends RefCounted
class Main extends "res://../tools/rabbit_powerups_fixture.gd".Main:
	var clock:=0.0
	var world_ready:=true
	var begin_pending:=false
class Life extends Node:
	var main: Node
	var inside:=false
	var concert_return: Dictionary={}
	var rabbit_tokens: Node
	var progression: Node
	var director: Node
	var panel: Control
	var catalog: Dictionary={"progression":{"caps":{},"unlock_rules":[]},"store":[],"venues":[]}
	var saves:=0
	func save():saves+=1
	func apply_gear():pass
