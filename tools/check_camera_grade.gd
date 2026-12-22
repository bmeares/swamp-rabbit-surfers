extends SceneTree
## Fast section test of the divided bridge at the trail, including the actual
## source deck endpoints and the mounted rider's camera arm in either direction.
const CHURCH = preload("res://world/church_bridge.gd")
const PASSAGE = preload("res://camera/bridge_clearance.gd")
class Section extends Node:
	var _osm_bridge_grid := {0:[]}
	var _osm_bridge_lines := [[null,0,0,0,3.72,null,[-9.,-9.],0,[],1,Vector2(0.,2.1),.9]]
	func _cell(_eye): return 0
	func _bridge_probe(xz: Vector2, slack: float) -> Array:
		return [0,0.,1. if xz.x>0 else -1.,absf(xz.x)] if absf(xz.x)<3.72+slack else []
	func _bridge_deck_y(_record,_u,_eye) -> float: return -9.
	func height(_x,_z) -> float: return -9.49

var checked:=0
var failed:=0
func expect(ok:bool,label:String):
	checked+=1
	if not ok:
		failed+=1
		push_error(label)

func _initialize():
	var road:=Section.new()
	var n:=0
	var source = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json"))
	for bridge in source.bridges:
		if bridge.key not in ["2223,3540|2369,3160","2272,3123|2138,3507"]: continue
		var east:bool=bridge.key.begins_with("2223")
		var line:=PackedVector2Array([CHURCH.EAST,Vector2(236.9,316.)] if east else [CHURCH.WEST_START,CHURCH.WEST])
		var approach:=PackedVector2Array([Vector2(132.9,604.6),CHURCH.EAST] if east else [CHURCH.WEST,Vector2(163.7,483.1)])
		CHURCH.join_approaches(line,true)
		CHURCH.join_approaches(approach,false)
		expect(line[0 if east else -1]==approach[-1 if east else 0],"Ramp meets road")
		expect(CHURCH.matches(line[0]),"Structure recognizes extended span")
		var first:=line[0]
		var profile:=CHURCH.approach(bridge,first,road)
		var south:float=profile.y[0 if east else -1]
		expect(absf(south+9.49)<.001,"No raised edge at the end of the street")
		var step:float=profile.len/(profile.y.size()-1)
		for i in range(1,profile.y.size()):
			expect(absf(profile.y[i]-profile.y[i-1])/step < .124,"No drop at joint %d"%i)
		for pier in profile.piers:
			expect(pier.u>=0 and pier.u<=profile.len and is_finite(pier.top),"Pier stays under its span")
		n+=1
	expect(n==2,"Both carriageways found")
	for sign:float in [-1.,1.]:
		var guard=PASSAGE.new()
		var preferred:=deg_to_rad(12.)
		for frame in 244:
			var x:float=sign*(frame*.25-30.)
			var aim:=Vector3(x+sign*6.*cos(preferred),-11.0,0.)
			var angle:float=guard.pitch(road,aim,-sign*PI*.5,6.,preferred,1./60.)
			if absf(x)<4.:
				expect(aim.y+6.*sin(angle)<=-9.-.9-.52,"Eye under the soffit")
			if frame==243:
				expect(is_equal_approx(angle,preferred),"Orbit recovers after leaving the deck")
		guard.reset()
		expect(guard.pitch(road,Vector3(6.,-7.6,0.),-PI*.5,6.,preferred,.016)==preferred,"Unchanged on top of the bridge")
	road.free()
	print("CHURCH checks=",checked," failures=",failed)
	quit(int(failed>0))
