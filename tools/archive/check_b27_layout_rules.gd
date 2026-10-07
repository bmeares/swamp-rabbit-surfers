extends SceneTree
var failures := 0
var assertions := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	assertions += 1
	print("B27_LAYOUT_RULES ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func run():
	var layout = load("res://content/mission_layout.gd")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	var solutions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/b27-worldqa/layout-solutions.json"))
	for q in data.quests:
		var specs: Array = []
		for index in q.steps.size():
			if q.steps[index].get("activity", "") == "layout": specs.append({"key":q.id+":"+str(index),"spec":q.steps[index]})
		for index in q.get("district_practice",{}).get("activities",[]).size():
			specs.append({"key":q.id+":bonus:"+str(index),"spec":q.district_practice.activities[index]})
		for item in specs:
			var sp: Dictionary = item.spec
			var positions: Dictionary = solutions[item.key][0].duplicate(true)
			check(layout.valid(sp,positions), "fully valid JSON layout: " + item.key)
			# Every piece and relationship stays valid. Add an obstruction under
			# a correctly placed piece: only the fixed-cell rule should reject it.
			for mask in ["blocked","reserved"]:
				var fixed: Dictionary = sp.duplicate(true)
				fixed[mask].append(float(positions[sp.pieces[0].id]))
				var goals: Array = layout.goals(fixed, positions)
				var relations_ok := true
				for i in range(2,goals.size()): relations_ok = relations_ok and goals[i].met
				check(not goals[0].met and relations_ok and not layout.valid(fixed,positions), "JSON " + mask + " alone rejects otherwise valid placement: " + item.key)
	var corridor: Dictionary = JSON.parse_string('{"width":3,"height":1,"entry":0,"exit":2,"blocked":[1],"reserved":[]}')
	check(layout.walking_path(corridor,{}).is_empty(), "JSON river barrier blocks the only IN–OUT path")
	corridor.blocked = []
	corridor.reserved = [1.0]
	check(layout.walking_path(corridor,{}).is_empty(), "JSON fixed-landscape barrier blocks the only IN–OUT path")
	corridor.reserved = []
	check(layout.walking_path(corridor,{}) == [0,1,2], "removing barrier reopens the path")
	print("B27_LAYOUT_RULES COMPLETE assertions=", assertions, " failures=", failures)
	quit(int(failures > 0))
