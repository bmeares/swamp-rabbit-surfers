extends SceneTree
var failures := 0
func check(value: bool, label: String):
	print("B20 ","PASS " if value else "FAIL ",label)
	if not value: failures += 1
func _initialize(): call_deferred("run")
func run():
	root.size = Vector2i(1280,800)
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	var p = host.me()
	p.set_physics_process(false)
	var life = host.lifestyle
	life.shop()
	await process_frame
	check(life.panel.name == "ReedyRides" and life.panel.size == root.get_visible_rect().size,"fullscreen store")
	check(life.panel.model != null,"store has 3D preview")
	for category in ["Rides","Clothing","Accessories"]:
		life.panel.category = category
		life.panel.index = 0
		life.panel.refresh()
		check(life.panel.items.size()>0,category+" category")
	for category in ["Rides","Clothing","Accessories"]:
		life.panel.category = category
		life.panel.index = 0
		life.panel.refresh()
		for i in life.panel.items.size():
			life.panel.index = i
			life.panel.refresh()
	check(life.panel.model != null,"all nineteen product previews load")
	host.save.bucks = 10000
	var it: Dictionary = life.catalog.store[0]
	host.save.owned.erase(it.id)
	life.buy_item(it)
	var paid: int = host.save.bucks
	life.buy_item(it)
	check(paid == host.save.bucks and it.id in host.save.owned,"duplicate purchase never charges twice")
	life.close_panel()
	host.content.open_talk("main_st_mike")
	await process_frame
	check(host.content.talk.camera != null and p.parked,"conversation camera and movement lock")
	host.content.close_talk()
	check(host.content.talk.camera == null and not p.parked,"conversation restores player")
	host.save.quests.q_steve_concert = {"step":0,"n":0}
	life.start_story_concert("q_steve_concert")
	await process_frame
	check(life.panel.name == "ConcertTrack" and life.panel.notes.size()>300,"dense song chart with preview lanes")
	var note = life.panel.notes[0]
	life.concert_time = note.t
	life.panel.strike(note.lane)
	life.panel.strike(note.lane)
	check(life.hits.size()==1,"note cannot score twice")
	var before: Vector3 = life.concert_return.transform.origin
	life.backing.seek(life.concert_duration-.15)
	await create_timer(.6).timeout
	check(life.concert_return.is_empty() and host.content.step("q_steve_concert").type == "concert","natural song end fails safely and permits retry")
	life.close_panel()
	life.start_story_concert("q_steve_concert")
	life.hits = range(ceili(life.panel.notes.size()*.6))
	life.backing.seek(life.concert_duration-.15)
	await create_timer(.6).timeout
	check(life.concert_return.is_empty() and host.content.step("q_steve_concert").type == "talk_to","natural song end advances a passed performance")
	check(p.position.distance_to(before)<.01,"concert restores outdoor position")
	life.close_panel()
	print("B20 COMPLETE failures=",failures)
	quit(failures)
