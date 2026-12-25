extends SceneTree
# Actual Coop view lifecycle with twelve lightweight rigs; headless, isolated XDG,
# Dummy audio. Root owns native pixels/GPU verification.
class Rider extends Node3D:
	var cam: Camera3D
	var cam_xf := Transform3D()
	var _cam_fresh := false
class Host extends Node3D:
	var world_ready := false
	var begin_pending := true
	var travel_pending := false  # main.gd field; coop.gd reads it when it hands the root 3D back (2.57.0)
	var msg := ""
	var freecam = null
	var cutscenes = null
	var map = null
	var lifestyle = null
	var content = null
	var env = null
	var menus = null
	var travel = null
	var menu = null
	var shop = null
	var coop: Node
	var player: Rider
	func me(): return player
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("COUCH_VIEW84 ", "PASS " if ok else "FAIL ", label)
func run():
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var host := Host.new(); host.name = "Main"; root.add_child(host)
	host.player = Rider.new(); host.add_child(host.player)
	host.player.cam = Camera3D.new(); host.player.add_child(host.player.cam); host.player.cam.make_current()
	var coop: Node = load("res://coop/coop.gd").new(); coop.main = host; host.coop = coop; host.add_child(coop)
	coop.set_process(false); coop.set_physics_process(false); coop.shared = false
	root.disable_3d = true
	for index in range(2,13):
		var rider := Rider.new(); rider.position = Vector3(index * 2, 0, 0); host.add_child(rider)
		var member := {"index":index,"device":index-1,"rider":rider,"slot":0,"save":{},"earned":0,"dirty":false}
		coop.members.append(member); coop._ensure_camera(member)
	check(not coop._split and not coop._layer.visible, "loading-created split layer starts hidden before any split transition")
	check(coop.members.all(func(member): return not member.view.box.visible), "all eleven prepared guest panes remain hidden under loading")
	coop._set_split(false)
	check(not coop._layer.visible and root.disable_3d, "first false-to-false split update hides its background without uncovering Main's loading viewport")
	var original_modes := []
	for member in coop.members: original_modes.append(member.view.vp.render_target_update_mode)
	coop.shared = true; coop._set_split(false)
	check(not coop._layer.visible and not coop._split, "a shared picture chosen during loading keeps the opaque split background hidden")
	check(coop.members.all(func(member): return member.view.vp.render_target_update_mode == SubViewport.UPDATE_DISABLED), "a shared picture leaves the split viewports idle")
	check(root.disable_3d, "shared selection preserves the loading screen's deliberate root 3D hold")
	host.begin_pending = false; host.world_ready = true; root.disable_3d = false
	coop._set_split(false)
	check(not coop._layer.visible and not root.disable_3d and root.get_camera_3d() == host.player.cam, "shared handoff leaves the real root camera visible with no brown split overlay")
	coop.shared = false; coop._set_split(true)
	check(coop._split and coop._layer.visible and root.disable_3d and coop._root3d_off, "switching to split reveals all panes and borrows root 3D suppression")
	var restored := true
	for index in coop.members.size():
		var mode: int = coop.members[index].view.vp.render_target_update_mode
		# SubViewportContainer changes visible children to WHEN_VISIBLE itself.
		restored = restored and mode != SubViewport.UPDATE_DISABLED and mode in [original_modes[index], SubViewport.UPDATE_WHEN_VISIBLE, SubViewport.UPDATE_ALWAYS]
	check(restored and coop.members.all(func(member): return member.view.box.visible), "split resumes each borrowed viewport's rendering and visibility")
	check(coop._p1.vp.get_camera_3d() == coop._p1.cam and coop._p1.box.visible, "P1 receives its real current mirror camera")
	paused = true
	coop.shared = true; coop._set_split(false)
	check(not coop._split and not coop._layer.visible and not root.disable_3d and not coop._root3d_off, "pause-menu shared-view change immediately restores the root camera without the overlay")
	coop.shared = false; coop._set_split(true)
	check(paused and coop._split and coop._layer.visible and root.disable_3d, "pause-menu split change reveals panes without resuming gameplay")
	coop._set_split(false)
	check(not coop._split and not coop._layer.visible and not root.disable_3d, "return to exploration while paused restores the full-view backdrop")
	paused = false
	coop._set_split(true)
	coop.leave_all()
	check(not coop._split and not coop._layer.visible and not root.disable_3d and not coop._root3d_off, "leaving all seats restores the single-view rendering state")
	host.queue_free(); await process_frame; await process_frame
	check(not root.disable_3d, "teardown leaves no borrowed root rendering suppression")
	print("COUCH_VIEW84_RESULT checks=",checks," failures=",failures)
	quit(failures)
