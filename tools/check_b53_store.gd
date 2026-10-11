extends SceneTree
var failures := 0
func check(ok: bool, message: String):
	print("B53STORE ","PASS " if ok else "FAIL ",message)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	var fixture = load("res://../tools/b53_store_fixture.gd")
	var main = fixture.ShopMain.new()
	root.add_child(main)
	var player = main.PLAYER.new()
	player.name = "1"
	player.coop_index = 1
	main.players.add_child(player)
	player.set_physics_process(false)
	main.save = {"bucks":1050,"owned":[],"free_play":false,"appearance":main.PLAYER.normalize({})}
	main.econ[1] = main.save
	main._apply_play(player)
	var life = fixture.new()
	life.main = main
	life.catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	root.add_child(life)
	life.progression = load("res://content/progression.gd").new()
	life.progression.life = life
	life.add_child(life.progression)
	var preview = load("res://ui/gear_preview.gd")
	for id in ["longboard","bmx"]:
		var matches: Array = life.catalog.store.filter(func(it): return it.id==id)
		check(matches.size()==1 and matches[0].kind=="vehicle" and matches[0].value==id,"shop catalog includes "+id)
		var item: Dictionary = matches[0]
		check(life.progression.lock_reason(item,main.save)=="" and id not in player.allowed,"Story ride starts purchasable and unowned "+id)
		var view: Dictionary = preview.build(life,item)
		root.add_child(view.model)
		preview.play(view)
		await process_frame
		check(view.clip=="ride/coast" and view.model.find_children("RideWheel*","Node3D",true,false).size()==(4 if id=="longboard" else 2),"shop preview uses code geometry and riding pose "+id)
		check(view.model.find_children("*","AnimationPlayer",true,false).any(func(a): return a.current_animation=="ride/coast"),"preview animator plays fitted coast pose "+id)
		view.model.free()
		var before: int = main.save.bucks
		life.purchase_item(id)
		check(id in main.save.owned and id in player.allowed and main.save.bucks==before-int(item.price),"server purchase charges once and unlocks Story ride "+id)
		life.purchase_item(id)
		check(main.save.bucks==before-int(item.price) and main.save.owned.count(id)==1,"repeat purchase cannot charge again "+id)
		player.mode=id
	var account = JSON.parse_string(JSON.stringify(main.save))
	main.save = account
	main._apply_play(player)
	check("bmx" in player.allowed and "longboard" in player.allowed and main.save.bucks==0,"existing owned save survives JSON round-trip and restores both rides")
	life.free()
	main.free()
	print("B53STORE DONE failures=",failures)
	quit(1 if failures else 0)
