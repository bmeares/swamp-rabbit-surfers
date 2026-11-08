extends SceneTree
# Compare the optimized field to the prior dense algorithm over the same trace.
class DenseField extends "res://interact/field.gd":
	func _decay(dt: float):
		for i in data.size(): data[i]=data[i].move_toward(Vector2.ZERO,dt/DECAY_S)
		_active.clear() # unused by the dense reference
	func _recenter(pos: Vector3):
		var want:=Vector2i((Vector2(pos.x,pos.z)/CELL).floor())-Vector2i(N/2,N/2)
		if want==origin:return
		var d:=want-origin
		var old:=data.duplicate();data.fill(Vector2.ZERO)
		if absi(d.x)<N and absi(d.y)<N:
			for y in N:
				var sy:=y+d.y
				if sy<0 or sy>=N:continue
				for x in N:
					var sx:=x+d.x
					if sx>=0 and sx<N:data[y*N+x]=old[sy*N+sx]
		origin=want
		_active.clear()
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
	checks+=1
	if not ok:failures+=1
	print("B89_FIELD ","PASS " if ok else "FAIL ",label)
func step(field: Node,frame: int):
	var at:=Vector3(float(frame)*.35,0,sin(float(frame)*.018)*12)
	if frame>=237:at+=Vector3(120,0,-120)
	field._recenter(at)
	field._decay(2.0 if frame%139==138 else 1.0/30.0)
	for seat in 6:
		var angle:=float(frame)*.031+float(seat)
		field._stamp(at+Vector3(sin(angle)*7,0,cos(angle)*7),Vector3(5+seat,0,2-seat),.4+float(seat)*.1)
	if frame%31==0:field._radial(at+Vector3(3,0,-5),5.0,-.7 if frame%62==0 else .9)
func run():
	var sparse: Node=load("res://interact/field.gd").new()
	var dense:=DenseField.new()
	var equivalent:=true
	var exact_membership:=true
	var largest:=0
	for frame in 480:
		step(sparse,frame);step(dense,frame)
		if sparse.origin!=dense.origin or sparse.data!=dense.data:equivalent=false;break
		var nonzero:=0
		var seen: Dictionary={}
		for index in sparse._active:
			if seen.has(index) or sparse.data[index]==Vector2.ZERO:exact_membership=false
			seen[index]=true
		for value: Vector2 in sparse.data:nonzero+=int(value!=Vector2.ZERO)
		if nonzero!=sparse._active.size():exact_membership=false
		largest=maxi(largest,nonzero)
	check(equivalent,"all4096 texels match dense reference through riders, pulses, cell shifts and teleport")
	check(exact_membership,"active list contains every nonzero texel once")
	sparse._decay(3.0);dense._decay(3.0)
	check(sparse._active.is_empty() and sparse.data==dense.data and sparse.peak()==0,"expired trails return to exactly zero")
	sparse._radial(Vector3(300,0,-120),60,1)
	sparse._recenter(Vector3(-500,0,500))
	check(sparse._active.is_empty() and sparse.peak()==0,"teleport outside the texture clears membership and field")
	var timings: Dictionary={}
	for entry in [["dense",dense],["sparse",sparse]]:
		var started:=Time.get_ticks_usec()
		for frame in 2400:step(entry[1],frame)
		timings[entry[0]+"_us"]=Time.get_ticks_usec()-started
	print("B89_FIELD_BENCH ",JSON.stringify({"frames":2400,"trace_max_nonzero":largest,"timings":timings,"ratio":float(timings.sparse_us)/float(timings.dense_us),"scope":"CPU decay/recenter/stamps only; no FPS claim"}))
	sparse.free();dense.free()
	print("B89_FIELD_RESULT checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
