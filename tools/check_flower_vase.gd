extends "res://../tools/check_decor_room.gd"
## Cottage trail flower vase keepsake: grant, 1-cell footprint, seasonal stems,
## interactive bouquet refresh, persistence across mornings/reload, legacy migration,
## and Undo/Redo safety. No city build required.
const ID := "trail_vase"
const SF := preload("res://save_file.gd")
const VASE := preload("res://home/flower_vase.gd")
const BASKET := preload("res://explore/flower_basket.gd")

class Clock extends Node:
	var hour := 8.
	var day := 4

class Garden extends Node3D:
	func morning(): pass

func _combined_aabb(node: Node3D) -> AABB:
	var total := AABB()
	var first := true
	for child in node.get_children():
		if child is MeshInstance3D and child.mesh != null:
			var a: AABB = child.transform * child.mesh.get_aabb()
			total = a if first else total.merge(a)
			first = false
	return total

func _stem_meshes(node: Node3D) -> Array:
	var out := []
	for child in node.get_children():
		if child is MeshInstance3D and child.name != "Mesh":
			out.append(child.mesh)
	return out

func run():
	if FileAccess.file_exists(Host.SAVE) or FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	create_timer(45.).timeout.connect(func(): quit(2))
	await setup()
	home.set_process(false)
	host.env = Clock.new()
	host.add_child(host.env)
	home.garden = Garden.new()
	home.add_child(home.garden)

	var state: Dictionary = home.state()
	check(home.owned_n(ID) == 0, "no early flower vase before completing a bouquet")
	check(VASE.kind_for(host.save) == "" and VASE.stems_for(host.save).is_empty(), "empty save has no arranged stems")
	var empty_vase: Node3D = VASE.build("")
	var empty_box: AABB = _combined_aabb(empty_vase)
	check(empty_vase.get_child_count() == 1 and empty_box.size.x < .49 and empty_box.size.z < .49 and empty_box.size.y < .46,
		"empty stoneware vase fits cleanly in one cell " + str(empty_box))
	empty_vase.free()

	# Retroactive / Stored grant keeps an established room untouched and idempotent.
	var spring := ["daffodil", "tulip", "pansy", "daffodil", "tulip"]
	host.save.trail_finds = {"stems": spring.duplicate()}
	var before: Array = state.placed.duplicate(true)
	check(home.offer_vase(false) and not home.offer_vase(false), "offer_vase grants once and is idempotent")
	check(home.stored_n(ID) == 1 and state.placed == before, "retroactive offer leaves established layout untouched and puts vase in Stored")
	check(home.store_items().all(func(it): return it.id != ID), "trail flower vase is never for sale")
	check(state.get("vase_kind", "") == "trail " + " ".join(PackedStringArray(spring)), "grant records seasonal trail bouquet")
	check(VASE.describe(host.save) == "Holding daffodils, tulips and pansies from the trail.", "dynamic description lists trail stems in US English")
	check(home.items[ID].desc == VASE.describe(host.save) and home.items[ID].get("gville", false) and "plant" in home.items[ID].tags and "keepsake" in home.items[ID].tags,
		"keepsake item carries Greenville, keepsake, plant tags and live stem description")

	# Auto-place onto mantel/table, verify 1-cell footprint and exact seasonal stems.
	check(home._auto_place(ID), "keepsake vase auto-places onto mantel or surface")
	home.rebuild_decor()
	check(home.placed_n(ID) == 1 and home.vases.tables().is_empty(), "placed keepsake vase suppresses duplicate ephemeral table vase prompts")
	var place: Dictionary = home.living.has("vase")
	check(not place.is_empty() and is_instance_valid(place.node), "placed vase registers an interactive at_home spot")
	if place.is_empty():
		quit(1)
		return
	check(home.living.WORDS.get("vase") == "F: Arrange your bouquet", "vase prompt teaches bouquet arrangement")
	var vase_box := _combined_aabb(place.node)
	check(vase_box.size.x < .49 and vase_box.size.z < .49 and vase_box.size.y <= .46, "spring bouquet fits inside 1 cell " + str(vase_box))
	var expected_spring := spring.map(func(s): return BASKET.art("bunch_" + s))
	check(_stem_meshes(place.node) == expected_spring, "vase renders exact seasonal spring trail stems")

	# Verify winter stems and single-kind sunflower cut also fit within 1 cell.
	for sample in ["trail camellia holly camellia holly camellia", "sunflower", "camellia"]:
		var built: Node3D = VASE.build(sample)
		var b := _combined_aabb(built)
		check(b.size.x < .49 and b.size.z < .49 and b.size.y <= .46, sample + " fits in 1 cell " + str(b))
		built.free()

	# Interactive bouquet refresh: gated on carrying wildflowers or yard_flowers.
	check(not home.can_arrange_vase() and not home.living._free(place, null) and not home.arrange_vase(place),
		"cannot arrange without wildflowers or yard_flowers in gift bag")
	var summer := ["susan", "coneflower", "zinnia", "sunflower", "susan"]
	host.save.gift_bag = {"wildflowers": 1}
	state.bunch = "trail " + " ".join(PackedStringArray(summer))
	check(home.can_arrange_vase() and home.living._free(place, null), "carrying wildflowers enables Arrange your bouquet")
	check(home.arrange_vase(place), "arranging consumes wildflowers and updates vase")
	check(int(host.save.gift_bag.get("wildflowers", 0)) == 0, "arranging spends 1 wildflowers gift")
	check(state.vase_kind == "trail " + " ".join(PackedStringArray(summer)), "vase_kind updates to fresh summer trail bouquet")
	check(host.msg == "Fresh trail flowers in your vase.", "arranging commits warm confirmation message")
	check(home.items[ID].desc == "Holding black-eyed Susans, coneflowers, zinnias and sunflowers from the trail.", "description updates after arranging summer stems")
	place = home.living.has("vase")
	var expected_summer := summer.map(func(s): return BASKET.art("bunch_" + s))
	check(not place.is_empty() and _stem_meshes(place.node) == expected_summer, "rebuilt vase renders new summer stems")

	# Also verify yard_flowers single-kind arrangement works.
	host.save.gift_bag = {"yard_flowers": 1}
	state.bunch = "zinnia"
	check(home.can_arrange_vase() and home.arrange_vase(place), "carrying yard_flowers can also refresh the vase")
	check(int(host.save.gift_bag.get("yard_flowers", 0)) == 0 and state.vase_kind == "zinnia", "yard_flowers arranges single-kind zinnia bunch")
	check(home.items[ID].desc == "Holding zinnias.", "single-kind description formats cleanly")

	# Switch back to summer trail stems, then verify persistence across 5 mornings and disk reload.
	host.save.gift_bag = {"wildflowers": 1}
	state.bunch = "trail " + " ".join(PackedStringArray(summer))
	place = home.living.has("vase")
	check(home.arrange_vase(place), "re-arranging summer trail bouquet succeeds")
	for m in 5:
		host.env.day += 1
		home.new_morning()
	check(home.placed_n(ID) == 1 and state.vase_kind == "trail " + " ".join(PackedStringArray(summer)),
		"keepsake vase and its stems survive 5 mornings without clearing")
	var saved = SF.read(host.SAVE)
	check(saved is Dictionary and saved.get("home", {}).get("vase_kind", "") == "trail " + " ".join(PackedStringArray(summer)),
		"vase_kind is written to disk")
	host.save = saved
	home.rebuild_decor()
	place = home.living.has("vase")
	check(home.owned_n(ID) == 1 and home.placed_n(ID) == 1 and not place.is_empty() and _stem_meshes(place.node) == expected_summer,
		"reloading save preserves vase placement and exact seasonal stems")

	# Undo/Redo safety in Decorate mode.
	var rec := {}
	for r in home.state().placed:
		if str(r.id) == ID: rec = r.duplicate()
	home.begin_placement()
	editor = home.placing
	await frames(4)
	editor._go_section("Room")
	await frames(3)
	var idx: int = editor.cards.find_custom(func(cd): return cd.id == ID)
	check(idx >= 0, "Room list includes Trail flower vase")
	if idx >= 0:
		editor._row_pressed(idx)
		check(editor.mode == editor.HOLD and home.held.get("id") == ID, "picking up Trail flower vase enters HOLD mode")
		editor._press("x")
		check(home.stored_n(ID) == 1 and home.rec_by_uid(rec.uid).is_empty(), "Put away stores Trail flower vase")
		editor._press("undo")
		check(home.rec_by_uid(rec.uid) == rec and home.stored_n(ID) == 0, "Undo restores Trail flower vase cleanly")
		editor._press("redo")
		check(home.stored_n(ID) == 1 and home.rec_by_uid(rec.uid).is_empty(), "Redo stores Trail flower vase again")
		editor._press("undo")
		check(home.rec_by_uid(rec.uid) == rec and home.stored_n(ID) == 0, "second Undo restores Trail flower vase again")
	home.end_placement()
	await frames(3)
	place = home.living.has("vase")
	check(not place.is_empty() and _stem_meshes(place.node) == expected_summer, "seasonal stems stay intact after Undo/Redo round-trip")

	# Mixed gift bag (wildflowers + yard_flowers) keeps each bouquet paired with its own gift and message.
	var trail_kind := "trail " + " ".join(PackedStringArray(summer))
	home.state().bunch = trail_kind
	home.state().yard_bunch = "susan"
	host.save.gift_bag = {"wildflowers": 1, "yard_flowers": 1}
	place = home.living.has("vase")
	check(home.arrange_vase(place), "first arrange spends wildflowers when carrying both flower gifts")
	check(host.save.gift_bag.get("wildflowers", 0) == 0 and host.save.gift_bag.get("yard_flowers", 0) == 1
		and home.state().vase_kind == trail_kind and host.msg == "Fresh trail flowers in your vase.",
		"wildflowers arranges trail bouquet with trail toast while keeping yard_flowers intact")
	place = home.living.has("vase")
	check(home.arrange_vase(place), "second arrange spends yard_flowers")
	check(host.save.gift_bag.get("yard_flowers", 0) == 0 and home.state().vase_kind == "susan"
		and host.msg == "Fresh yard flowers in your vase.",
		"yard_flowers arranges yard_bunch (susan) with yard-flowers toast")

	# Garden cut and trishaw mixed bunch use accurate kinds and messages (never stale trail bouquet).
	home.state().bunch = "zinnia"
	host.save.gift_bag = {"wildflowers": 1}
	place = home.living.has("vase")
	check(home.arrange_vase(place) and home.state().vase_kind == "zinnia" and host.msg == "Fresh flowers in your vase.",
		"garden cut arranges zinnia with non-trail toast")
	home.state().bunch = "mixed"
	host.save.gift_bag = {"wildflowers": 1}
	place = home.living.has("vase")
	check(home.arrange_vase(place) and home.state().vase_kind == "mixed" and host.msg == "Fresh flowers in your vase.",
		"trishaw mixed bunch arranges mixed wildflowers instead of falling back to last trail bouquet")
	var mixed_node := VASE.build("mixed")
	var mixed_mesh := mixed_node.get_node_or_null("Mesh") as MeshInstance3D
	check(mixed_mesh != null and mixed_mesh.mesh.get_aabb().size.y > 0.30,
		"mixed wildflowers renders a full bouquet (height=%.3f m)" % [mixed_mesh.mesh.get_aabb().size.y if mixed_mesh else 0.0])
	mixed_node.free()

	# Legacy save.home.vase migration preserves displayed flowers without losing them.
	host.save = {"free_play": false, "bucks": 500, "owned": []}
	home.grant_key("mike")
	home.state().vase = {"on": home.MANTEL, "x": 0, "z": 5, "kind": "tulip", "left": 2}
	check(home.offer_vase(true), "legacy active vase triggers keepsake migration")
	check(home.state().get("vase_kind", "") == "tulip" and home.placed_n(ID) == 1 and home.state().get("vase", {}).is_empty(),
		"legacy vase.kind migrates into vase_kind and replaces ephemeral vase without losing flowers")

	# Retroactive migration (auto_place=false) of legacy kind == "" mixed wildflower vase stays full (not empty vessel).
	host.save = {"free_play": false, "bucks": 500, "owned": []}
	home.grant_key("mike")
	home.state().vase = {"on": home.MANTEL, "x": 0, "z": 5, "kind": "", "left": 2}
	check(home.offer_vase(false), "retroactive migration grants keepsake vase in Stored for legacy mixed vase")
	var retro_kind := str(home.state().get("vase_kind", ""))
	var retro_node := VASE.build(retro_kind)
	var retro_mesh := retro_node.get_node_or_null("Mesh") as MeshInstance3D
	check(retro_kind == "mixed" and home.stored_n(ID) == 1 and retro_mesh != null and retro_mesh.mesh.get_aabb().size.y > 0.30,
		"retroactive legacy kind='' vase migrates to mixed bouquet (kind=%s height=%.3f m)" % [retro_kind, retro_mesh.mesh.get_aabb().size.y if retro_mesh else 0.0])
	retro_node.free()

	host.queue_free()
	await frames()
	print("FLOWER VASE ", count, " checks, ", fails, " failure(s)")
	quit(1 if fails else 0)
