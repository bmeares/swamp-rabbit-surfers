extends SceneTree
var failures := 0
func check(ok: bool, label: String):
	print("PEDESTRIAN_TRAFFIC ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func rider_car(x: float, speed := 12.0, direction := 1) -> Dictionary:
	return {"xz":Vector2(x,0),"ri":0,"s":x,"dir":direction,"lane":0.0,"v":speed,"target":speed,"stall":5.0,"nxt":{},"dead":false,"leave_t":0.0}
func _initialize(): call_deferred("run")
func run():
	var traffic = load("res://../tools/traffic_closure_fixture.gd").new()
	root.add_child(traffic)
	traffic.set_process(false)
	traffic.roads = [{"line":traffic.GEO.line([Vector2.ZERO,Vector2(40,0)])}]
	traffic._closures_active = true
	var car := rider_car(6.0)
	traffic._drive(car,0.2,[])
	check(car.s == 6.0 and car.v == 0.0 and not car.dead,"approaching car holds outside closure with bumper clearance")
	car = rider_car(1.0,40.0)
	traffic._drive(car,1.0,[])
	check(car.s == 1.0 and car.v == 0.0,"long far-traffic update cannot jump over a closed crowd zone")
	car = rider_car(24.0,12.0,-1)
	traffic._drive(car,0.2,[])
	check(car.s == 24.0 and car.v == 0.0,"reverse-direction traffic also stops outside crowd")
	car = rider_car(15.0)
	traffic._drive(car,0.1,[])
	traffic._drive(car,0.1,[])
	check(car.s == 15.0 and car.v == 0.0 and car.dead and traffic._kill.size()==1,"car inside a new closure stops immediately and is removed once, even with legacy leave flag")
	traffic.cars.assign([rider_car(15.0),rider_car(30.0)])
	traffic._on_closure_changed([])
	check(traffic.dropped==1 and traffic.cars.size()==1 and traffic.cars[0].s==30.0,"visible cars inside newly closed streets are removed immediately")
	traffic.active = false
	traffic._on_closure_changed([])
	var samples: int = traffic.samples
	check(not traffic._stop_for_closure(rider_car(6.0),0.2) and traffic.samples==samples,"reopening restores normal driving without per-car closure scans")
	traffic.active = true
	traffic._closures_active = true
	traffic.roads[0].line = traffic.GEO.line([Vector2.ZERO,Vector2(0,10),Vector2(30,10)])
	car = rider_car(0.0,25.0)
	check(traffic._stop_for_closure(car,1.0),"prediction follows curved road segments into closure")
	traffic.free()
	print("PEDESTRIAN_TRAFFIC DONE failures=",failures)
	quit(1 if failures else 0)
