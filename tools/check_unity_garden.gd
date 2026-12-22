extends "res://../tools/check_outing.gd"
## tools/run_check.sh --fps --timeout=600 check_unity_garden
## Exercise the actual bike and instrument in Free Play as well as tick
## boundaries that are hard to hit with ordinary steering.
const Chimes = preload("res://world/music_garden.gd")
const OUTING := "a_little_music"
var heard := PackedInt32Array()

func bounds():
	var along: Vector2 = Chimes.point(Chimes.lane(3.25,1.07))
	check(along.distance_to(Vector2(3.25,1.07)) < .0002,"lane coordinates invert")
	check(Chimes.crossed(Vector2(-1.,0.),Vector2(3.6,0.)) == PackedInt32Array([4,5,6]),"swept forward")
	check(Chimes.crossed(Vector2(3.6,0.),Vector2(-1.,0.)) == PackedInt32Array([5,4,3]),"swept reverse")
	check(Chimes.crossed(Vector2(.5,2.),Vector2(.5,-2.)) == PackedInt32Array([4]),"side entry")
	check(Chimes.crossed(Vector2(-2.,1.6),Vector2(2.,1.6)).is_empty(),"pass on boundary path")
	check(Chimes.crossed(Vector2(-9.,0.),Vector2(9.,0.)).is_empty(),"no chord on teleport")
	check(Chimes.crossed(Vector2(.3,0.),Vector2(.31,0.)).is_empty(),"quiet on the same key")

func ride(instrument: Node3D, direction: float):
	var forward := instrument.global_basis.x*direction
	var hub := instrument.global_position
	p.position = hub - forward*9.3 + Vector3.UP*.25
	p.rotation.y = atan2(-forward.x,-forward.z)
	p.velocity = Vector3.ZERO
	p.speed = 0.
	p.reset_physics_interpolation()
	await frames(16)
	heard.clear()
	Input.action_press("move_forward")
	for step in 240:
		await physics_frame
		if (p.position-hub).dot(forward)>8.7: break
	Input.action_release("move_forward")
	var expected:=PackedInt32Array([0,1,2,3,4,5,6,7])
	if direction<0.: expected.reverse()
	print("GARDEN RIDE ",direction," ",heard," actual ",p.position)
	check(heard==expected,"all eight notes exactly once")
	check((p.position-hub).dot(forward)>8.7 and p.mode=="bike","clear run along the instrument")
	p.speed=0.
	p.velocity=Vector3.ZERO

func test_book():
	main.menus.open_pause()
	await process_frame
	var book=main.menus.open_scrapbook()
	await process_frame
	book.show_tab("Journal")
	await process_frame
	var journal=book.current
	var tab:Button=journal._tabs.Species
	tab.grab_focus()
	await process_frame
	var grid:GridContainer=journal._pages.Species.get_node("Species").get_child(0)
	var n:=grid.get_child_count()
	check(n>4 and grid.columns==2,"wildlife uses two columns at handheld resolution")
	check(tab.find_valid_focus_neighbor(SIDE_RIGHT)==grid.get_child(0),"the tab enters at the first card")
	for i in n:
		var tile:Control=grid.get_child(i)
		var left:Control=tab if i%2==0 else grid.get_child(i-1)
		check(tile.find_valid_focus_neighbor(SIDE_LEFT)==left,"left from %d"%i)
		if i%2==0 and i+1<n: check(tile.find_valid_focus_neighbor(SIDE_RIGHT)==grid.get_child(i+1),"right from %d"%i)
		if i>=2: check(tile.find_valid_focus_neighbor(SIDE_TOP)==grid.get_child(i-2),"up from %d"%i)
		if i+2<n: check(tile.find_valid_focus_neighbor(SIDE_BOTTOM)==grid.get_child(i+2),"down from %d"%i)
	book.close_book(false)
	main.menus.close_pause()

func run():
	bounds()
	root.size=Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	main=load("res://main.tscn").instantiate()
	main.SAVE="user://garden-test.json"
	root.add_child(main)
	current_scene=main
	await process_frame
	while main.menus==null or main.menus.title_ui==null: await process_frame
	main.menus.hide_title()
	main.save.free_play=true
	main.save.new_slot=true
	await main.begin(false)
	await frames(20)
	p=main.me()
	var instruments=main.find_child("MusicGarden",true,false)
	var ix:=root.get_node("Interact")
	var tour=ix.explore.minigames
	var guide=main.lifestyle.guide
	var entry: Dictionary=tour.by_id[OUTING]
	check(entry.targets.size()==Chimes.NOTES.size(),"one target per note")
	check(ResourceLoader.exists("res://ui/guide/chimes.png"),"journal picture is present")
	check(instruments.sample.get_length()>.38,"mallet has a natural decay")
	check(instruments.keys.instance_count==8,"matching keys over the path")
	check(tour.select(OUTING) and tour.is_guided(OUTING),"journal starts an outing")
	var first: Dictionary=tour.route_stop(OUTING)
	check(first.label==Chimes.NAME and first.position.distance_to(instruments.global_position)<7.5,"guide goes to the actual keys")
	var town:=main.get_node("World")
	check(town.dt_skip.get("dt_m0968_m0785")=="unity_park","generic block omitted")
	var pavilion: Node3D=town.find_child("UnityPavilion",true,false)
	check(pavilion!=null and pavilion.position.distance_to(Vector3(-971.53,6.133,-780.165))<.1,"pavilion on the surveyed lot")
	await go(main.ground(Chimes.lane(-9.3)))
	await frames(16)
	check(tour.is_guided(OUTING),"fast travel to the park preserves the selected outing")
	instruments.struck.connect(func(key:int): heard.append(key))
	# A few keys can be collected in any order on foot or by bike.
	instruments._play(4)
	instruments._play(4)
	instruments._play(7)
	check(heard==PackedInt32Array([4,7]),"no double-strike in the same tick")
	await frames(64)
	check(tour.state().progress.get(OUTING,{}).size()==2 and guide.outing.get("step",-1)==2,"partial phrase saved and routed")
	check(FileAccess.file_exists(main.SAVE),"a real save was written")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
	check(saved.get("minigames",{}).get("progress",{}).get(OUTING,{}).size()==2,"partial phrase on disk")
	tour.cancel()
	check(not tour.is_guided(OUTING) and tour.select(OUTING) and guide.outing.get("step",-1)==2,"resume after a break")
	await ride(instruments,1.)
	check(tour.state().completed.has(OUTING) and not guide.visiting(),"completion removes the pin")
	await ride(instruments,-1.)
	check(tour.state().completed.has(OUTING) and tour.state().selected=="","still playable after completion without repeat rewards")
	check(tour.select(OUTING) and tour.state().progress.get(OUTING,{}).is_empty() and tour.state().times[OUTING]==1,"once more from the first key, the stamp stays")
	tour.cancel()
	check(instruments._voices.size()==6,"voice count bounded")
	var archive: Array=main.get_node("InfoCards").state().get("history",[])
	check(archive.filter(func(card):return card.id=="unity_music_garden").size()==1,"one archived card")
	for seat in main.content._meeting_places.seats:
		if seat[2]!="Greenville Water Splash Pad": continue
		var front: Vector3 = seat[0] - Basis(Vector3.UP,seat[1]).z*.92 - Vector3.UP*.563
		check(blocked(front,.39).is_empty(),"bench has an open approach")
	for point in [Vector2(-942.35,-747.63),Vector2(-928.45,-770.77)]:
		var crossing:Vector3=main.ground(point)
		check(blocked(crossing,.39).is_empty(),"gate gives room for the bicycle")
	await test_book()
	print("UNITY GARDEN ",passes," passed, ",fails," failed")
	main.queue_free()
	await frames(8)
	quit(1 if fails else 0)
