extends SceneTree
class OnlineView extends Node3D:
 var coop = null
 var players: Node
 var rider: Node
 func local_riders() -> Array: return [rider]
class PauseHost extends Node3D:
 var world_ready := true
 var begin_pending := false
 var freecam = null
 func me() -> Node3D: return self
var failures := 0
func _initialize(): call_deferred("run")
func check(condition: bool, label: String):
 print("PARTY_CAMERA_B57 ", "PASS " if condition else "FAIL ", label)
 if not condition: failures += 1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fixture = load("res://../tools/party_bots_fixture.gd")
 var main = fixture.World.new(); main.name = "Main"; root.add_child(main)
 var human = fixture.Human.new(); human.name = "1"; main.players.add_child(human)
 human.cam = Camera3D.new(); human.add_child(human.cam); human.cam.make_current()
 var party = load("res://party/competition.gd").new(); party.main = main; main.party = party; main.add_child(party); party.set_physics_process(false)
 for kind in party.CIRCUIT:
  check(party.start_round(kind, "unity", {"arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}), kind + " starts")
  party.state.phase = "playing"; party._prepare()
  var arena: Node = party._arena_camera
  arena.set_physics_process(false)
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
  check(party.state.roster.size() == 6 and arena.human_riders().size() == 1 and not arena.enabled(), kind + " solo + five CPUs retains rider camera")
  check(root.get_camera_3d() == human.cam, kind + " actual active camera belongs to human")
  if kind == "bumper":
   party.state.roster["1"].eliminated = true; arena.sync()
   check(not arena.enabled() and root.get_camera_3d() == human.cam, "solo eliminated human retains a valid spectator follow view")
  if kind in ["ctf", "jetpack_battle", "jetpack_race"]:
   human.global_position = Vector3(0, 80 if kind.begins_with("jetpack") else 0, 0)
   human._cam_fresh = true; human._follow_cam(1.0 / 60)
   check(human.cam.global_position.distance_to(human.global_position) < 9, kind + " readable follow stays close at altitude")
  party.stop_round()
 var second = fixture.Human.new(); second.name = "local2"; second.coop_index = 2; main.players.add_child(second)
 check(party.start_round("shootout", "unity", {"arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}), "two-human shared round starts")
 party.state.phase = "playing"; party._prepare()
 var arena: Node = party._arena_camera; arena.set_physics_process(false)
 human.global_position = Vector3(-3, 0, 0); second.global_position = Vector3(3, 0, 0)
 for bot in party._bots.actors.values(): bot.set_physics_process(false); bot.global_position = Vector3(1000, 1000, 1000)
 var points: Array = arena.frame_points()
 check(points.size() == 4 and points.all(func(point): return absf(point.x) <= 3 and point.y <= 2.5), "distant CPUs and arena footprint excluded from framing")
 arena.frame()
 check(arena.enabled() and root.get_camera_3d() == arena.camera and arena.camera.global_position.length() < 20, "shared camera fits readable human group")
 var online_view:=OnlineView.new()
 online_view.players=main.players
 online_view.rider=human
 root.add_child(online_view)
 party.main=online_view
 load("res://player/feel_prefs.gd").set_first_person(true)
 arena.sync()
 check(not arena.enabled() and root.get_camera_3d()==human.cam,"online first person retains its own view with other humans present")
 load("res://player/feel_prefs.gd").set_first_person(false)
 party.main=main
 arena.sync()
 online_view.free()
 paused = true
 party.set_camera_view("split")
 check(not arena.enabled() and root.get_camera_3d() == human.cam, "selection while tree paused immediately restores rider view")
 party.state.config.arena_camera = "shared"
 check(party.camera_view() == "split", "host state updates preserve local pause camera choice")
 party.set_camera_view("shared")
 check(arena.enabled(), "shared can be restored while paused")
 paused = false
 second.global_position = Vector3(140, 0, 0)
 arena.frame()
 check(arena.enabled() and party.camera_view()=="shared" and root.get_camera_3d()==arena.camera, "far-apart humans retain their selected shared view")
 var ceiling:=StaticBody3D.new();var ceiling_shape:=CollisionShape3D.new();var slab:=BoxShape3D.new();slab.size=Vector3(2000,.5,2000);ceiling_shape.shape=slab;ceiling.add_child(ceiling_shape);ceiling.position=Vector3(0,6,0);main.add_child(ceiling)
 await physics_frame;await physics_frame
 arena.frame()
 check(arena.enabled() and root.get_camera_3d()==arena.camera,"all-angle scenery obstruction cannot silently enable split screen")
 ceiling.free()
 party.state.roster["1"].eliminated=true;party.state.roster["local2"].eliminated=true
 arena.sync()
 check(arena.enabled(),"temporary all-return state keeps the selected camera alive")
 party.stop_round()
 for kind in ["soccer", "shootout", "platform_climb", "greenville_race"]:
  check(party.start_round(kind, "unity", {"arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}), kind + " two-human round starts")
  human.global_position = Vector3(-3, 30, 0); second.global_position = Vector3(3, 30, 0)
  party._arena_camera.sync()
  check(party._arena_camera.enabled(), kind + " respects staging shared setting")
  check(party.camera_view()=="shared",kind+" retains explicit local choice across new rounds")
  party.stop_round()
 check(party.start_round("soccer","unity",{"format":"practice","arena_camera":"split","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"stale-config restart prepares")
 check(party.camera_view()=="shared" and party._last_config.arena_camera=="shared","restart carries explicit local camera choice into remembered lobby configuration")
 var remembered: Dictionary=load("res://party/session_config.gd").read_saved()
 check(remembered.get("config",{}).get("arena_camera","")=="shared","remembered Quick Party setup retains the selected one-view mode")
 party.stop_round()
 main.free()
 var backdrop = PauseHost.new(); root.add_child(backdrop)
 var coop = load("res://coop/coop.gd").new(); root.add_child(coop)
 coop.main = backdrop; coop.set_process(false); coop.set_physics_process(false)
 paused = true
 coop._party_view = 0
 check(not coop._want_full(), "paused Party keeps selected split backdrop visible")
 coop._party_view = -1
 check(coop._want_full(), "exploration pause keeps full-view backdrop")
 paused = false
 coop.main = null; coop.free(); backdrop.free()
 quit(failures)
