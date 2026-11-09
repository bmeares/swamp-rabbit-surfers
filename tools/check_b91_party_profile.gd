extends SceneTree
# Actual Env eligibility, with a test-only hardware detection result. No world
# boot, renderer change, settings write, or real player data is required.
class TestMain extends Node3D:
	var party_session := true
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B91_PARTY_PROFILE ", "PASS " if ok else "FAIL ", label)
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var env_script: GDScript = load("res://world/env.gd")
	var saved_detection: int = env_script._deck_detected
	var host := TestMain.new(); host.name = "Main"; root.add_child(host)
	# Attach the real script after the empty node's ready notification; eligibility
	# reads only the actual parent/session and these existing policy fields.
	var environment := Node3D.new(); host.add_child(environment)
	environment.set_script(env_script)
	env_script._deck_detected = 1
	environment.render_resolution = "Auto"
	for quality in ["High", "Ultra"]:
		environment.quality = quality
		check(environment.party_auto_profile(), quality + " Auto enables the existing Deck Party policy")
		for resolution in ["Native", "1080p", "720p", "480p"]:
			environment.render_resolution = resolution
			check(not environment.party_auto_profile(), quality + " " + resolution + " preserves the explicit resolution choice")
		environment.render_resolution = "Auto"
		host.party_session = false
		check(not environment.party_auto_profile(), quality + " Story releases eligibility immediately")
		host.party_session = true
		env_script._deck_detected = 0
		check(not environment.party_auto_profile(), quality + " on a non-Deck device keeps the normal policy")
		env_script._deck_detected = 1
	for quality in ["Basic", "Low"]:
		environment.quality = quality
		check(not environment.party_auto_profile(), quality + " keeps its existing policy")
	environment.quality = "High"
	check(environment.party_auto_profile(), "return to Deck High Auto Party re-evaluates current state")
	check(environment.quality == "High" and environment.render_resolution == "Auto", "eligibility never mutates quality or resolution")
	env_script._deck_detected = saved_detection
	host.free()
	print("B91_PARTY_PROFILE_RESULT checks=", checks, " failures=", failures)
	quit(int(failures > 0))
