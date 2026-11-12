extends SceneTree
# ARCHIVED b93: the Trail Sprint bridge sweep split out of check_b85_trail_bridges.gd: it builds greenville_events.gd and samples greenville_routes.gd TRAIL (both deleted in b93); the Cup's bridges are swept by check_b87_racing_motion, check_b85_racing_world, check_b87_racing_city, which extend the fixture left in check_b85_trail_bridges.gd
# Genuine city collision survey. User data must be isolated; no res:// writes.
class Clock extends Node:
	signal changed
	var hour := 12.0
class Host extends Node3D:
	var env: Node
	var wj: Dictionary = {}
class Party extends Node3D:
	var main: Node
	var state: Dictionary = {"kind":"trail_sprint","round":1,"roster":{},"course":"unity"}
	func _ground(xz: Vector2) -> Vector3:
		var w: Node = main.get_node("World")
		return Vector3(xz.x,w.ground_y(xz,true)+1.2,xz.y)
var world: Node
var host: Host
var focus_actor: Node3D
var report := {"samples":[],"bad":[],"starts":[],"bridges":[],"complete":false}
var output := "user://trail-bridges.json"
func _initialize(): call_deferred("run")
func _name(hit: Dictionary) -> String:
	return str(hit.collider.get_path()) if hit.get("collider") is Node else "?"
func _probe(at: Vector3, side := 0.0) -> Dictionary:
	var space := host.get_world_3d().direct_space_state
	var floor_query := PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,at-Vector3.UP*2.0,1)
	floor_query.hit_back_faces = true
	var floor_hit := space.intersect_ray(floor_query)
	var foot := at
	if not floor_hit.is_empty(): foot.y=floor_hit.position.y+.035
	var shape := CapsuleShape3D.new();shape.radius=.38;shape.height=1.8
	var q := PhysicsShapeQueryParameters3D.new();q.shape=shape;q.collision_mask=1
	q.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.925)
	var hits := space.intersect_shape(q,12)
	var floor_contacts: Array=[]
	if not hits.is_empty():
		var rest: Dictionary=space.get_rest_info(q)
		if hits.all(func(h):return str(h.collider.name)=="SupportedTrailDeck") and rest.get("normal",Vector3.ZERO).y>.9:
			floor_contacts=hits.map(_name);hits=[]
	return {"at":[at.x,at.y,at.z],"side":side,"floor":not floor_hit.is_empty(),"floor_y":foot.y,"floor_name":_name(floor_hit),"hits":hits.map(_name),"floor_contacts":floor_contacts}
func run():
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
	host=Host.new();host.name="BridgeProbe";host.env=Clock.new();host.add_child(host.env);root.add_child(host)
	focus_actor=Node3D.new();host.add_child(focus_actor);focus_actor.position=Vector3(-1397,6,-994);focus_actor.add_to_group("collide_focus")
	host.wj=JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(host.wj)
	world=load("res://world/world_builder.gd").new();world.name="World";world.async_boot=true;world.party_boot=true
	world.force_quality="Ultra";world.pump_budget_ms=24.0;world.stream_focus=Vector2(-1200,-800);world.world_json=host.wj
	host.add_child(world);await world.build();world.set_process(false);world.set_physics_process(false)
	var party:=Party.new();party.main=host;host.add_child(party)
	for i in 6: party.state.roster[str(i+1)]={"team":i%2}
	var game: RefCounted=load("res://party/greenville_events.gd").new(party)
	game._ensure()
	for i in world.trail_bridges.size():
		var b: Array=world.trail_bridges[i]
		report.bridges.append({"id":i,"at":[b[4].x,b[4].y],"span":b[1],"levels":[b[2],b[3]]})
	print("TRAIL85_BRIDGES ",report.bridges)
	var raw: Array=load("res://party/greenville_routes.gd").sampled(load("res://party/greenville_routes.gd").TRAIL,.5)
	var bridges_only := "--bridges-only" in OS.get_cmdline_user_args()
	if bridges_only: raw=raw.filter(func(p):return p.distance_to(Vector2(-1390,-1005))<55 or p.distance_to(Vector2(-838,-486))<55)
	if world.get("_unity_trail_bridges") is Array:
		for record: Dictionary in world._unity_trail_bridges:
			for seg: Array in record.segments:
				var a: Vector2=seg[0];var b: Vector2=seg[1]
				var count:=maxi(1,ceili(a.distance_to(b)/.5))
				for j in count: raw.append(a.lerp(b,float(j)/count))
	var focus: Array=[]
	for i in range(0,raw.size(),120): focus.append(raw[i])
	var until:=Time.get_ticks_msec()+180000
	while not bridges_only and Time.get_ticks_msec()<until:
		world.stream(focus,24.0)
		world._queue=world._queue.filter(func(k):return world._tile_dist(k,focus)<70.0)
		world._pump(24.0);world._stream_glbs(focus,-1,-1.0,true);await process_frame
		if focus.all(func(p): return world.ring_progress(p,70,false)>.999): break
	world.update_colliders(game.points)
	for frame in 3: await physics_frame
	for i in raw.size():
		var xz: Vector2=raw[i]
		if i%30==0 or Vector2(focus_actor.position.x,focus_actor.position.z).distance_to(xz)>20:
			focus_actor.position=Vector3(xz.x,world.ground_y(xz,true),xz.y)
			world.terrain.stream(xz);world.update_colliders([focus_actor.position])
			for frame in 4: await physics_frame
		var direction: Vector2=(raw[mini(i+1,raw.size()-1)]-raw[maxi(i-1,0)]).normalized()
		for side: float in [-.75,0.0,.75]:
			var p: Vector2=xz+direction.orthogonal()*side
			var result:=_probe(game._surface(p,true),side)
			result.index=i
			report.samples.append(result)
			if not result.floor or not result.hits.is_empty(): report.bad.append(result)
	for i in 6:
		var at: Vector3=game.spawn(str(i+1),i)
		focus_actor.position=at;world.terrain.stream(Vector2(at.x,at.z));world.update_colliders([at]);await physics_frame;await physics_frame
		report.starts.append(_probe(at))
	report.complete=true;report.quality=world.fx_quality;report.density=world.density;report.stats=world.stats
	FileAccess.open(output,FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("TRAIL85_SURVEY samples=",report.samples.size()," bad=",report.bad.size()," starts=",report.starts," bridges=",report.bridges," output=",output)
	host.free();await process_frame;quit(0 if report.bad.is_empty() and report.starts.all(func(s):return s.floor and s.hits.is_empty()) else 1)
