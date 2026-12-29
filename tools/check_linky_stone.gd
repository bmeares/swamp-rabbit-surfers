extends SceneTree
## Whole-city smoke test for the Linky Stone approach, loop, discovery and
## postcard. Uses a temporary save directory through tools/run_check.sh.
var host: Node
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("GARDEN FAIL ", description)

func wait_frames(n: int):
	for i in n: await physics_frame

func run():
	seed(1048)
	var park := load("res://world/linky_stone.gd")
	var walks := load("res://world/linky_walks.gd")
	var ui_size := load("res://ui/ui_size.gd")
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://garden-check.json"
	root.add_child(host)
	current_scene = host
	await wait_frames(4)
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.quests = {}
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	host.save.calendar_month = 4
	await host.begin(false)
	await wait_frames(12)
	var ex = root.get_node("Interact").explore
	var w = host.get_node("World")
	var sp = ex.spots
	var actor: CharacterBody3D = host.me()
	var place: Dictionary = sp.list.filter(func(s): return s.id=="linky_stone")[0]
	var count := 0
	for s in sp.list:
		var f: Dictionary = sp.frame(s.reward.id)
		check(!f.is_empty() and f.kind=="frame","valid reward for "+s.name)
		count += 1
	check(count==9 and sp.frame_count()==count+5,"Gallery includes the starter, three outings, pressed flowers and nine discoveries")
	var gate: Vector2 = park.ARCH
	var p: Vector3 = host.ground(gate,true)
	check(sp.inside(place,p),"the arbor is within the spot")
	check(not sp.inside(place,p+Vector3.UP*5.),"the Academy Street deck above is out")
	check(not sp.inside(place,host.ground(Vector2(-243.,-390.7),true)),"the river greenway is outside the discovery")
	var roof: float = w.terrain.height(gate.x,gate.y) + park.ARCH_LIFT + 2.63
	check(roof-p.y>2.2,"arbor has riding headroom")
	var kiosks: Array = w.kiosks.filter(func(item): return item[2] == place.name)
	check(kiosks.size() == 1, "one map board by the garden entrance")
	if kiosks.size() == 1:
		var board: Vector2 = kiosks[0][1]
		check(is_nan(w._falls_bench_y(board)), "map board leaves the arbor path clear")
		check(absf(kiosks[0][0].y - host.ground(board, true).y) < .15, "read the map below the viaduct")
	var legs := 0
	for walk in w.get_node("FallsDistrict").bench_profiles:
		if walk.id not in [walks.EAST_LEG, walks.WEST_LEG]: continue
		var steepest := 0.
		for k in range(1, walk.P.size()):
			steepest = maxf(steepest, absf(walk.h[k] - walk.h[k-1]) / walk.P[k].distance_to(walk.P[k-1]))
		check(steepest < .06, "step-free walk to the brick landing from " + walk.id)
		var end: Vector2 = walk.P[-1] if walk.id == walks.EAST_LEG else walk.P[0]
		for k in 10:
			var q := end.lerp(walks.LANDING, k / 10.)
			check(is_finite(w._falls_bench_y(q)), "continuous paving at %s" % q)
		legs += 1
	check(legs == 2, "both garden paths meet the greenway")
	for s in walks.connections():
		var holes := 0
		for i in range(1,s.pts.size()):
			var a: Vector2 = s.pts[i-1]
			var b: Vector2 = s.pts[i]
			var q := a.lerp(b,.5)
			if is_nan(w._falls_bench_y(q)): holes += 1
		check(holes==0,"%s graded with %d missing slabs"%[s.id,holes])
	var trees := 0
	for idx in w.trees_near(walks.RING,22.):
		var q: Vector2 = w.tree_spots[idx]
		check(is_nan(w._falls_bench_y(q)),"no tree rooted in a garden walk at %s"%q)
		trees += 1
	check(trees>=9,"surveyed trees retained")
	var oak = w.trees_near(Vector2(-232.28,-390.14),.25)
	check(oak.size()==1 and w.tree_species[oak[0]].begins_with("willow_oak"),"oak moved into the planting bed")
	check(w.trees_near(Vector2(-231.6,-386.1),.5).is_empty(),"no residual trunk on the asphalt")
	# Sample both directions of Academy at route positions. A Greenlink
	# bus crossing on the deck used to travel through the arbor at eye level.
	var transit := 0
	for service in host.content.buses:
		if str(service.route.id) not in ["502","506"]: continue
		var pts: PackedVector2Array=service.pts
		var count_on_deck:=0
		for k in pts.size()-1:
			var near:=Geometry2D.get_closest_point_to_segment(gate,pts[k],pts[k+1])
			if near.distance_to(gate)>18.: continue
			var forward:=pts[k].direction_to(pts[k+1])
			for m in range(-35,36,3):
				var point:=near+forward*m
				var top: float=w.bridge_deck_top(point)
				if not is_finite(top):continue
				var actual: float=host.content._bus_road_y(point,forward)
				check(absf(top-actual)<.26,"route %s on Academy at %s (%.2f vs %.2f)"%[service.route.id,point,actual,top])
				check(actual-w.terrain.height(point.x,point.y)>3.3,"transit clears the lower park")
				count_on_deck+=1
		if count_on_deck>=19:transit+=1
	check(transit==2,"both Greenlink routes cross over Linky Stone")
	var prior: int = sp.shown
	ui_size.apply(root,"Larger")
	await host.teleport(host.ground(Vector2(-236.49,-398.58),true)+Vector3.UP*.035,true)
	await wait_frames(45)
	check(sp.shown==prior+1 and sp.last_found==place.id,"visit the cottage")
	var cards = host.get_node("InfoCards")
	var hud = host.get_node("HUD")
	check(cards.featured(place.name) and not cards.panel.visible,"one discovery overlay (visible=%s info=%s)"%[sp.card.visible,cards.panel.visible])
	check(not hud.toast.visible or not hud._park_line.visible,"no duplicate park toast")
	check(not hud.place_l.visible or hud.place_l.text!=place.name,"ticket temporarily replaces duplicate location label")
	check(sp.card.get_node("Box/Park").visible,"first visit still shows park count and award")
	check(cards.state().history.any(func(e):return e.title==place.name),"Scrapbook retains the park note")
	check(ex.journal().frames.count("gingersnap")==1,"award one frame")
	check(ex.place_name(actor.global_position)==place.name,"name on the saved print")
	check(ex.photo.frames().any(func(f):return f.id=="gingersnap"),"available on the camera")
	for size in ["Standard","Large","Larger"]:
		ui_size.apply(root,size)
		await wait_frames(3)
		sp._fit()
		await wait_frames(3)
		var box: Rect2=sp.card.get_global_rect()
		check(Rect2(Vector2.ZERO,sp.card.get_parent_area_size()).encloses(box),"ticket on screen at "+size)
		for label in ["Title","Kicker","Lore","Reward","Park"]:
			check(box.grow(1.).encloses(sp.card.get_node("Box/"+label).get_global_rect()),label+" within card at "+size)
	check(sp.take_suggestion(actor.global_position)=="gingersnap","first photo uses new frame")
	check(sp.take_suggestion(actor.global_position)=="","next photo respects the chosen frame")
	sp.find(place)
	check(sp.shown==prior+1 and ex.journal().frames.count("gingersnap")==1,"revisits are quiet")
	var seats:=0
	for a in host.content._meeting_places.seats:
		if a[2]==place.name:
			seats += 1
			check(w.trees_near(Vector2(a[0].x,a[0].z),1.2).is_empty(),"unobstructed reading seat")
	check(seats==2,"both seats face the garden")
	print("GARDEN DONE %d checks failures=%d"%[checks,failures])
	host.queue_free()
	await wait_frames(5)
	quit(1 if failures else 0)
