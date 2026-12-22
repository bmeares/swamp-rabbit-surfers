# Live WP12 zoo integration: Cleveland Park activation, published collection,
# visitor grounds and animal animation. Run with a fresh XDG_DATA_HOME.
extends SceneTree

var ZOO  # loaded in run(): a compile-time preload ran before the autoloads (zoo.gd uses PerfTelemetry) and failed

var bad := 0

func check(label: String, good: bool, details: String):
	print("ZOO %-17s %s %s" % [label,"ok" if good else "FAIL",details])
	bad += int(not good)

func _initialize():
	call_deferred("run")

func run():
	ZOO = load("res://world/zoo.gd")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	while main.get_node_or_null("World") == null or main.zoo == null:
		await process_frame
	var p: Node3D = main.me()
	var zoo: Node3D = main.zoo
	check("lazy start",not zoo._built,"built=%s" % zoo._built)
	p.global_position = main.ground(ZOO.GATE) + Vector3.UP
	for i in 100: await process_frame
	check("near activation",zoo._built,"at=%s" % p.global_position.snappedf(1))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/zoo.json"))
	var ids: Array = data.animals.map(func(row): return row.species_id)
	var seen: Array = zoo.animals.keys()
	seen.sort()
	ids.sort()
	check("verified roster",seen == ids and not seen.has("elephant"),"ids=%s" % str(seen))
	check("journal metadata",zoo.animals.values().all(func(n): return n.is_in_group("zoo_animal") and n.has_meta("species_id") and n.has_meta("area")),
		"grouped=%d" % zoo.animals.size())
	var detailed := ["masai_giraffe","amur_leopard","orangutan","red_panda"]
	var detailed_ok: bool = detailed.all(func(id): return zoo.animals[id].get_node_or_null("AnimalMesh") != null and zoo.animals[id].find_children("*","MeshInstance3D",true,false).size() >= 1)
	check("featured meshes",detailed_ok,
		"four detailed GLBs loaded under unchanged resident roots")
	var loop: MeshInstance3D = zoo.get_node_or_null("ZooVisitorLoop")
	check("terrain path",loop != null and loop.mesh.get_surface_count() == 1 and loop.mesh.surface_get_array_len(0) > 300,
		"vertices=%d" % (loop.mesh.surface_get_array_len(0) if loop else -1))
	var habitats_ok := true
	var habitat_details := []
	for id in ZOO.HABITATS:
		var habitat: Node = zoo.get_node_or_null("Habitat_%s" % id)
		habitats_ok = habitats_ok and habitat != null
		if habitat:
			var floor_ok := habitat.get_node_or_null("HabitatSubstrate_%s" % id) is MeshInstance3D
			var fence_ok := habitat.get_node_or_null("HabitatFence_%s" % id) is MultiMeshInstance3D
			var barriers := habitat.find_children("HabitatBarrier*","StaticBody3D",true,false).size()
			habitats_ok = habitats_ok and floor_ok and fence_ok and barriers >= 4
			habitat_details.append("%s:%s/%s/%d" % [id,floor_ok,fence_ok,barriers])
	var asia: Node = zoo.get_node_or_null("Habitat_asia")
	var asia_split := asia != null
	if asia:
		for species in ["leopard","panda","orangutan"]:
			var section: Node = asia.get_node_or_null("Asia_%s_Habitat" % species)
			asia_split = asia_split and section != null
			if section:
				asia_split = asia_split and section.get_node_or_null("HabitatSubstrate_asia_%s" % species) is MeshInstance3D
		asia_split = asia_split and (asia.get_node_or_null("AsiaHabitatDivider_1365") is StaticBody3D
			and asia.get_node_or_null("AsiaHabitatDivider_1374") is StaticBody3D)
	var lagoon: Node = zoo.get_node_or_null("Habitat_lagoon")
	var lagoon_edge := lagoon != null and (lagoon.get_node_or_null("LagoonWater") is MeshInstance3D
		and lagoon.get_node_or_null("LagoonShore") is MeshInstance3D)
	check("habitats",habitats_ok and asia_split and lagoon_edge,
		"ground/fence/barriers %s; Asia split=%s lagoon edge=%s" % [", ".join(habitat_details),asia_split,lagoon_edge])
	var deck: StaticBody3D = zoo.get_node_or_null("GiraffeFeedingDeck")
	var giraffe_ground: Vector3 = main.ground(Vector2(1305,-185))
	check("visitor features",deck != null and deck.position.y-giraffe_ground.y > 4.0
		and zoo.get_node_or_null("GiraffeDeckRamp") is StaticBody3D
		and zoo.get_node_or_null("GiraffeHoldingBarn") != null
		and zoo.get_node_or_null("EktopiaFloor") is StaticBody3D
		and zoo.get_node_or_null("EktopiaFoundation") is StaticBody3D
		and zoo.get_node_or_null("EktopiaEntranceDoors") != null
		and zoo.get_node_or_null("GiftsSnacks") != null and zoo.get_node_or_null("EducationCenter") != null,
		"4m deck/ramp, holding barn, grounded Ektopia, gifts, education")
	var woods: Node = zoo.get_node_or_null("WoodedBoundary")
	check("context",zoo.get_node_or_null("FutureFarmBarn") != null and zoo.get_node_or_null("AviaryCanopy") != null
		and zoo.get_node_or_null("PlaygroundPlatform") != null and woods != null and woods.get_child_count() >= 60,
		"farm, aviary, playground; boundary canopy parts=%d" % (woods.get_child_count() if woods else 0))
	var visitor_count := zoo.get_children().filter(func(n): return String(n.name).begins_with("ZooVisitor_")).size()
	var stroller_count := zoo.get_children().filter(func(n): return String(n.name).begins_with("ZooStrollerBody_")).size()
	check("people",zoo.get_node_or_null("ZooKeeper") != null
		and visitor_count >= 16 and stroller_count >= 3,
		"keeper=%s visitors=%d strollers=%d" % [zoo.get_node_or_null("ZooKeeper") != null, visitor_count, stroller_count])
	var giraffe: Node3D = zoo.animals.masai_giraffe
	var home: Vector3 = giraffe.get_meta("home")
	# The giraffe chews at the feeding deck and stays there; the flamingo in the lagoon walks.
	var skeleton: Skeleton3D = giraffe.find_children("*","Skeleton3D",true,false)[0]
	var jaw := skeleton.find_bone("jaw")
	var first := skeleton.get_bone_pose_rotation(jaw)
	var wader: Node3D = zoo.animals.chilean_flamingo
	var shore := wader.position
	var chewed := 0.0
	for i in 90:
		await process_frame
		chewed = maxf(chewed,first.angle_to(skeleton.get_bone_pose_rotation(jaw)))
	check("animal motion",chewed > 0.01 and giraffe.position.distance_to(home) < 0.001 and wader.position.distance_to(shore) > 0.02,
		"giraffe chewed %.3f rad on the spot, flamingo walked %.2fm" % [chewed,wader.position.distance_to(shore)])
	p.global_position = main.ground(Vector2.ZERO) + Vector3.UP
	for i in 100: await process_frame
	check("far unload",not zoo._built and zoo.animals.is_empty(),"built=%s residents=%d" % [zoo._built,zoo.animals.size()])
	print("ZOO %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(int(bad > 0))
