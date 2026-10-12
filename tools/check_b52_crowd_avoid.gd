extends SceneTree
# b55: NPCs keep their normal path and pace around players. Unit fixture:
# head-on/overtaking/stationary proximity, player bell, NPC-NPC and furniture avoidance.
# tools/run_check.sh --timeout=30 check_b52_crowd_avoid
const GEO := preload("res://crowd/geo.gd")
var failures := 0
func check(ok: bool, label: String):
	print("AVOID ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func walker(c: Node) -> Dictionary:
	return {"id": 1, "type": "ped", "cat": "sidewalk", "kind": "sidewalk", "li": 0, "s": 60.0, "dir": 1, "v0": 1.4, "v": 1.4,
		"lane": 0.35, "shift": 0.0, "pause": 0.0, "cross": -1.0, "xz": Vector2(0.35, -60.0), "yaw": 0.0, "aside": 0.0,
		"aside_dir": 0, "turn_left": 0.0, "corner_left": 0.0, "corner_from": Vector2.ZERO, "furniture_off": 0.0, "rang": {},
		"hold": "", "t": 3.0, "coast": false, "cxs": PackedFloat32Array(), "dead": false, "hidden": false}

func run_case(c: Node, label: String, rx_off: float, v: float):
	var a := walker(c)
	var dt := 1.0 / 60.0
	var rx: float = a.xz.x + rx_off
	var rz: float = a.xz.y - 22.0 if v > 0.0 else a.xz.y + 22.0
	if is_zero_approx(v): rz=a.xz.y-1.0
	var stable:=true
	for i in 60 * 6:
		c.player.global_position=Vector3(rx,0,rz)
		c._move_line(a, [], dt, Vector2(rx, rz), false)
		rz += v * dt
		stable=stable and is_equal_approx(a.v,1.4) and is_zero_approx(a.shift) and is_equal_approx(a.xz.x,0.35)
	check(stable and is_equal_approx(a.s,68.4),label+": unchanged lane, pace and route progress")

func run():
	var c: Node = load("res://crowd/crowd.gd").new()
	c.main = Node.new()
	c.lines = {"sidewalk": [GEO.line([Vector2(0, 0), Vector2(0, -200)])]}
	c.enabled = false
	root.add_child(c.main)
	root.add_child(c)
	await process_frame
	c.player=Node3D.new(); root.add_child(c.player)
	for row in [["head-on on right",0.6,7.0],["head-on on left",-0.6,7.0],["head-on straight",0.0,7.0],["overtaking on right",0.6,-7.0],["overtaking on left",-0.6,-7.0],["skates head-on",0.4,4.0],["stationary player",0.0,0.0]]:
		run_case(c,row[0],row[1],row[2])
	var a:=walker(c); c.agents.assign([a]); c.player.position=Vector3(0.35,0,-57)
	var before:=a.duplicate(true)
	c.bell_heard()
	check(a==before,"player bell does not change NPC path, shift, pause or animation hold")
	var b:=walker(c); b.id=2; b.s=a.s+1; b.v=0.4
	c._move_line(a,[a,b],0.1,Vector2.ZERO,false)
	check(a.v<1.4,"NPC still slows behind another NPC on a narrow sidewalk")
	a=walker(c); a.kind="trail"; c.lines.trail=c.lines.sidewalk
	b=walker(c); b.kind="trail"; b.id=2; b.s=a.s+5; b.v=0.4
	c._move_line(a,[a,b],0.1,Vector2.ZERO,false)
	check(a.shift<0,"NPC still overtakes another NPC on the trail")
	a=walker(c)
	c.furniture_grid={c._cell(a.xz):[[a.xz,0.2]]}
	c._move_line(a,[],0.1,Vector2.ZERO,false)
	check(absf(a.furniture_off)>0,"NPC still avoids sidewalk furniture")
	a=walker(c); c.agents.assign([a])
	var position: Vector2=a.xz
	var correction: Vector2=c.push_out(position+Vector2(0.1,0),0.35)
	check(correction.length()>0.4 and a.xz==position,"collision separates the player without moving the NPC")
	c.player.free(); c.main.free(); c.free()
	print("AVOID ", "OK" if failures == 0 else "FAILED %d" % failures)
	quit(1 if failures else 0)
