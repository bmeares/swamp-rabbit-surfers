extends SceneTree
func _initialize(): call_deferred("run")
func run():
	var script = load("res://content/world_missions.gd")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json"))
	var fail := 0
	for q in data.quests:
		if not q.get("world_mission", false): continue
		for sp in q.steps:
			if sp.get("activity", "") != "stencil": continue
			var cells: Array = sp.target.duplicate()
			for i in sp.scramble: cells = script.stencil_press(cells, int(i))
			var reverse := cells.duplicate()
			for i in sp.scramble: reverse = script.stencil_press(reverse, int(i))
			if not script.stencil_matches(reverse, sp.target): fail += 1
			var solution: Array = script.stencil_solution(cells, sp.target)
			for i in solution: cells = script.stencil_press(cells, int(i))
			if not script.stencil_matches(cells, sp.target): fail += 1
			print("WORLD_RULES ", "PASS " if script.stencil_matches(cells, sp.target) else "FAIL ", sp.label, " legal_solution=", solution)
	print("WORLD_RULES failures=", fail)
	quit(int(fail > 0))
