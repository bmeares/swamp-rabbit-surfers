extends SceneTree
class Party extends Node3D:
	var main: Node
	func _ground(at: Vector2)->Vector3:return Vector3(at.x,1.2,at.y)
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok);print("TRACK87 ","PASS " if ok else "FAIL ",label)
func run():
	var party:=Party.new();party.main=Node3D.new();root.add_child(party.main);root.add_child(party)
	var script: Script=load("res://party/race_track.gd")
	if script==null:quit(1);return
	for course: String in ["unity","downtown","falls"]:
		var data: Dictionary=script.profile(party,course)
		check(script.valid(data),course+" pure finite authoritative profile validates")
		var track: Node3D=script.new();root.add_child(track)
		check(track.setup(data),course+" continuous colliding ribbon builds")
		check(track.setup(data) and track.builds==1,course+" repeat profile cannot rebuild geometry")
		var finite:=true;var exact:=true
		for point: Vector3 in data.center:
			finite=finite and point.is_finite()
			exact=exact and absf(track.surface_y(Vector2(point.x,point.z))-point.y)<.001
		check(finite and exact,course+" every center sample returns its actual physical floor height")
		check(is_nan(track.surface_y(Vector2(10000,10000))),course+" outside city points never claim track support")
		print("TRACK87_PROFILE ",course," length=",data.length," stations=",data.center.size())
		track.free()
	party.main.free();party.free();await process_frame;print("TRACK87_RESULT checks=",checks," failures=",failures);quit(failures)
