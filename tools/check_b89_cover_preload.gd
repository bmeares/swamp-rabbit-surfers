extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
	checks+=1
	if not ok:failures+=1
	print("B89_COVER ","PASS " if ok else "FAIL ",label)
func run():
	if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):quit(2);return
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	var fixture:=GDScript.new()
	fixture.source_code="""extends "res://main.gd"
func _ready():set_process(false);set_physics_process(false)
func _party_seed_applicable(q: String) -> bool:return q in ["High", "Ultra"]
func _startup_focus() -> Vector2:return Vector2(-950,-480)
"""
	if fixture.reload()!=OK:quit(2);return
	load("res://world/env.gd").save_quality("High")
	var host: Node=fixture.new();root.add_child(host)
	var before: Dictionary=host.save.duplicate(true)
	host.party_session=true;host.begin_pending=true
	host._prepare_party_cover()
	check(host._party_cover_preload and host._party_lobby_preload!=null and not host.has_node("World") and host.env==null,"covered direct start schedules immutable reads before World creation")
	var deadline:=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and (host._party_ground_preparation==null or host._party_lobby_preload.completed.is_empty()):await process_frame
	check(host._party_ground_preparation!=null and not host._party_lobby_preload.completed.is_empty() and host.begin_pending,"ground preparation and landmark reads progress during the loading cover")
	await host._finish_party_cover_preload()
	check(not host._party_cover_preload and host._party_lobby_preload.idle() and not host._party_lobby_preload.resources.is_empty(),"handoff drains the one outstanding read before synchronous World resource use")
	var world:=Node3D.new();world.name="World";host.add_child(world)
	host._poll_party_lobby_preload()
	check(not host._party_cover_preload and host._party_lobby_preload.pending.is_empty(),"World creation stops further optional requests")
	host.party_session=false;host.begin_pending=false;world.free()
	deadline=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline and (host._party_lobby_preload!=null or host._party_ground_preparation!=null):await process_frame
	check(host._party_lobby_preload==null and host._party_ground_preparation==null and not process_frame.is_connected(host._party_lobby_frame),"cancel drains in-flight work and disconnects its callback")
	check(host.save==before and host.env==null and not host.has_node("World"),"completion cannot create gameplay state or alter the Story save")
	host.players.free();host.spawner.free();host.free()
	print("B89_COVER_RESULT checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
