extends SceneTree
# Actual Main coordination, with a delayed CPU installer replacing disk I/O.
# The archive itself is covered by check_b83_party_tile_seed (real checksums,
# atomic publication, corrupt input rejection and a real background worker).
var checks := 0
var failures := 0
var completed := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B88_PRESEED ", "PASS " if ok else "FAIL ", label)
func consumer(host: Node):
	var result: Dictionary = await host._prepare_party_seed("Ultra")
	if result.get("status", "") == "ready": completed += 1
func wait_done(host: Node):
	while host._party_seed_busy: await process_frame
	await process_frame
func run():
	for node in root.find_children("*", "Node", true, false):
		node.process_mode = Node.PROCESS_MODE_DISABLED
		node.set_process(false); node.set_physics_process(false)
	var fixture := GDScript.new()
	fixture.source_code = """extends "res://main.gd"
var installs := 0
var fail_once := false
func _ready(): set_process(false); set_physics_process(false)
func _party_seed_applicable(quality: String) -> bool: return quality in ["High", "Ultra"]
func _run_party_seed(_quality: String) -> Dictionary:
	installs += 1
	await get_tree().create_timer(0.08).timeout
	if fail_once:
		fail_once = false
		return {"status":"rejected"}
	return {"status":"ready","written":121,"tiles":26}
"""
	if fixture.reload() != OK: quit(2); return
	var host: Node = fixture.new(); host.name = "PreseedFixture"; root.add_child(host)
	var before: Dictionary = host.save.duplicate(true)
	consumer(host); consumer(host)
	check(host._party_seed_busy and completed == 0, "an immediate Play waits for the shared menu installation")
	var frames := 0
	while host._party_seed_busy: frames += 1; await process_frame
	await process_frame
	check(host.installs == 1 and host._party_seed_runs == 1 and completed == 2, "both callers receive one verified installation")
	check(frames > 0, "menu frames remain responsive while the CPU installer runs")
	consumer(host)
	check(host.installs == 1 and completed == 3, "later Play reuses the completed result without another archive read")
	check(not host.has_node("World") and host.save == before and host.env == null and host.content == null, "menu preparation creates no city, environment, NPCs or save changes")
	var low: Dictionary = await host._prepare_party_seed("Low")
	check(low.status == "not_applicable" and host.installs == 1, "a different graphics tier retains its normal startup path")
	host._party_seed_result.clear(); host.fail_once = true
	var failed: Dictionary = await host._prepare_party_seed("Ultra")
	check(failed.status == "rejected" and not host._party_seed_busy, "failed installation releases its in-flight state")
	var retry: Dictionary = await host._prepare_party_seed("Ultra")
	check(retry.status == "ready" and host.installs == 3, "launch retries a failed menu installation")
	host._party_seed_result.clear(); host.party_session = true
	consumer(host); host.party_session = false
	await wait_done(host)
	check(completed == 4 and host.save == before and not host.party_session and not host.has_node("World"), "canceling Party leaves only a reusable cache result")
	var high: Dictionary = await host._prepare_party_seed("High")
	check(high.status == "ready" and high.quality == "High" and host.installs == 5, "changing to High installs its own verified payload")
	var high_again: Dictionary = await host._prepare_party_seed("High")
	check(high_again.quality == "High" and host.installs == 5, "repeated High launch reuses only the matching quality result")
	consumer(host) # Ultra is now in flight; a High consumer waits, then installs High.
	var queued_high: Dictionary = await host._prepare_party_seed("High")
	check(queued_high.quality == "High" and host.installs == 7 and completed == 5, "concurrent different-quality callers never borrow the other payload")

	host.players.free(); host.spawner.free(); host.free()
	print("B88_PRESEED_RESULT checks=", checks, " failures=", failures)
	quit(int(failures > 0))
