extends RefCounted
## A stop in a Free Play outing. Locations are read from the live ride, so a
## moving exhibit or a changed storefront uses the same spot as the interaction.
const PASS = preload("res://interact/green_pass.gd")
const CHIMES = preload("res://world/music_garden.gd")
const FOOD := ["belladinas","carolina_ale_house","perfect_buns"]
const ARCHITECTURE := {
	"lanneau_norwood_funderburk_house":"Lanneau–Norwood House",
	"huguenot_mill":"Huguenot Mill",
	"peace_center":"Peace Center",
}

static func _stop(position, label: String, action: String, clue := "") -> Dictionary:
	if not position is Vector3 or not position.is_finite(): return {}
	return {"position":position,"label":label,"action":action,"clue":clue}

static func _next(tour: Node, a: Dictionary, found: Dictionary) -> Dictionary:
	var main: Node = tour.ex.main
	var rider: Node3D = tour.ex.rider()
	var content: Node = main.content
	if a.kind == "river_ride":
		if is_instance_valid(tour.outing): return tour.outing.destination()
		var mary = content.npcs.get("mary_mcgowan")
		if not is_instance_valid(mary): return {}
		return _stop(mary.global_position,"Meet Mary at the Bike Valet","Say hello",
			"Meet Mary on the trail under South Main Street. Ask her to ride to Unity Park.")
	var key := ""
	var index := 0
	for t in a.targets:
		if not found.has(t):
			key = t
			break
		index += 1
	if key == "": return {}
	match a.kind:
		"campus":
			var row:Array=PASS.STOPS[key]
			return _stop(PASS.target(main,key),row[0],row[1],row[2])
		"chimes":
			var p := CHIMES.lane(CHIMES.center(index))
			return _stop(main.ground(p), CHIMES.NAME, "Play the %s key" % key,
				"Try the %s key, or ride the whole path beside the splash pad." % key)
		"mouse":
			if tour.mice.size() <= index: return {}
			return _stop(main.ground(tour.mice[index]),tour.MOUSE_NAMES[index],"Look down",tour.MOUSE_CLUES[index])
		"walk":
			if tour.blocks.size() <= index: return {}
			# Guide to the sidewalk. The observation radius still spans the street.
			var q: Vector2 = tour.blocks[index]
			var v: Vector2 = tour.blocks[mini(index+1,tour.blocks.size()-1)] - tour.blocks[maxi(index-1,0)]
			var edge: float = main.get_node("World").main_hw_at(q)
			return _stop(main.ground(q + v.normalized().orthogonal() * (edge+1.1)), "Walk block %d" % (index+1), "Walk this block")
		"architecture":
			return _stop(content.place(key),ARCHITECTURE.get(key,key.capitalize()),"Pause for a look")
		"coffee","food":
			var stops: Array = a.targets if a.kind=="coffee" else FOOD
			for rid in stops:
				if found.has(rid) or (a.kind=="food" and tour.state().get("food_businesses",{}).has(rid)): continue
				var place = content.place(rid)
				var store: Dictionary = content.data.restaurants.get(rid,{})
				if place != null and not store.is_empty():
					return _stop(place,store.name,"Order coffee" if a.kind=="coffee" else "Order a bite")
		"garden":
			if not main.community: return {}
			for plot in main.community.data.plots:
				if plot.id==key:
					return _stop(main.ground(Vector2(plot.xz[0],plot.xz[1])),"McHan Street garden","Tend the bed")
		"flyball":
			if not main.lmx.has("fluor_field"): return {}
			# On the grass by the left-field line, straight in from the gate where the walls are low.
			return _stop(main.lmx.fluor_field*Vector3(-50,0,-14),"Fluor Field, over the low wall","Play Fly Ball",
				"Go in at the gate and hop over the low wall onto the grass. Five balls come your way.")
		"trolley":
			var crowd = tour.get_node_or_null("/root/Crowd")
			if not crowd or not is_instance_valid(crowd.trolley) or not rider: return {}
			var nearest := Vector3.INF
			for stop in crowd.trolley.stop_points():
				var p: Vector3 = main.ground(stop[0])
				if rider.global_position.distance_squared_to(p)<rider.global_position.distance_squared_to(nearest): nearest = p
			return _stop(nearest,"Main Street trolley","Board the trolley")
		"zoo":
			for animal in tour.get_tree().get_nodes_in_group("zoo_animal"):
				if animal is Node3D and animal.get_meta("species_id","")==key:
					return _stop(animal.global_position,key.capitalize(),"Watch for a moment")
			return _stop(content.place("greenville_zoo_gate"),"Greenville Zoo","Walk the exhibits")
		"festival":
			var events = tour.get_node_or_null("/root/Events")
			if events:
				for id in events.active:
					if found.has(id) or not id in a.targets: continue
					for prop in events.props.get(id,[]):
						if is_instance_valid(prop) and prop.is_inside_tree():
							return _stop(prop.global_position,str(id).capitalize(),"Enjoy the festival")
	return {}

static func next(tour:Node, id:String) -> Dictionary:
	var a: Dictionary = tour.by_id.get(id,{})
	if a.is_empty() or not tour.available(id): return {}
	var g: Dictionary = tour.state()
	if g.completed.has(id) and a.kind!="river_ride": return {}
	var found: Dictionary = g.progress.get(id,{})
	var result := _next(tour,a,found)
	if result.is_empty(): return {}
	result.id = id
	result.step = (tour.outing.stage if is_instance_valid(tour.outing) else 0) if a.kind=="river_ride" else found.size()
	result.title = "%s  ·  %d/%d" % [a.name,result.step,a.targets.size()]
	return result
