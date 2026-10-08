extends SceneTree
# b41 GIFTS: a save holding gifts stored with the old "Community Opening" text loads through the real path
# (content.st() -> _repair_quests -> migrations): names/descs update, everything else is untouched, second pass is a no-op.
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://../tools/check_b41_gift_names.gd
var failures := 0
func check(ok: bool, text: String):
	print("B41_GIFTS ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1
func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	host.SAVE = "user://b41_gift_fixture.json"
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var content: Node = host.content
	check(content != null, "content node present")
	var gifts := {
		"friend_knox_white_special": {"id": "friend_knox_white_special", "name": "Community Opening ribbon", "desc": "A piece of the ribbon from the Community Opening, framed.", "kind": "wall", "color": "e3bb63", "npc": "knox_white", "special": true},
		"friend_cameron_campbell_keepsake": {"id": "friend_cameron_campbell_keepsake", "name": "Community Opening clipboard", "desc": "A well-used clipboard with every box checked.", "kind": "wall", "color": "3e5c76", "npc": "cameron_campbell", "special": false},
		"friend_cameron_campbell_special": {"id": "friend_cameron_campbell_special", "name": "Main Street banner", "desc": "A Community Opening street banner, signed by the volunteer crew.", "kind": "wall", "color": "2f7d5b", "npc": "cameron_campbell", "special": true},
		"friend_mira_sutton_keepsake": {"id": "friend_mira_sutton_keepsake", "name": "Community keepsake", "desc": "A keepsake from your Community Opening volunteering.", "kind": "shelf", "color": "c8a060", "npc": "", "special": false},
		"friend_priya_keepsake": {"id": "friend_priya_keepsake", "name": "Water sample vial", "desc": "A labelled vial of clear Reedy water, 'Site 7, a good day.'", "kind": "shelf", "color": "5fa8c8", "npc": "priya", "special": false},
	}
	var s: Dictionary = {"owned": {}, "home": {"gifts": gifts.duplicate(true), "owned": {"x": 1}}, "bucks": 123, "flags": ["a"], "done": [], "tips": [], "quests": {}, "friends": {}}
	var untouched: Dictionary = s.duplicate(true)
	var f := FileAccess.open(host.SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(s))
	f.close()
	host.save = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	host.econ.erase(host.multiplayer.get_unique_id())
	var got: Dictionary = content.st()
	check(is_same(got, host.save), "st() returned the loaded save")
	var g: Dictionary = got.home.gifts
	check(g.friend_knox_white_special.name == "Conference District ribbon", "Knox name")
	check(g.friend_knox_white_special.desc == "A piece of the ribbon Knox cut at the Falls Park Conference District, framed.", "Knox desc")
	check(g.friend_cameron_campbell_keepsake.name == "Fall for Greenville clipboard", "Cameron clipboard")
	check(g.friend_cameron_campbell_special.desc == "A Fall for Greenville street banner, signed by the volunteer crew.", "Cameron banner desc")
	check(g.friend_cameron_campbell_special.name == "Main Street banner", "banner name unchanged")
	check(g.friend_mira_sutton_keepsake.desc == "A keepsake from your Fall for Greenville volunteering.", "retired-giver desc")
	check(not "community opening" in JSON.stringify(got).to_lower(), "no old text left anywhere in the save")
	# nothing else changed: compare with the expected result of only the text edits
	var expect: Dictionary = untouched.duplicate(true)
	for id in ["friend_knox_white_special", "friend_cameron_campbell_keepsake", "friend_cameron_campbell_special", "friend_mira_sutton_keepsake"]:
		expect.home.gifts[id].name = g[id].name
		expect.home.gifts[id].desc = g[id].desc
	for k in ["friend_priya_keepsake"]:
		check(JSON.stringify(g[k]) == JSON.stringify(gifts[k]), "unrelated gift identical")
	check(got.home.owned.has("x") and int(got.bucks) == 123 and got.flags.size() == 1 and got.flags[0] == "a" and got.friends.is_empty(), "other state identical")
	check(JSON.stringify(got.home.gifts) == JSON.stringify(expect.home.gifts), "gifts differ only in name/desc")
	var before := JSON.stringify(got)
	content._b41_gift_names_migrate(got)
	check(JSON.stringify(got) == before, "idempotent")
	print("B41_GIFTS COMPLETE failures=", failures)
	quit(int(failures > 0))
