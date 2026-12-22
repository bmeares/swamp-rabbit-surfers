extends RefCounted
## Routes around the mill villages. Each address is the bottom of an actual
## porch, fitted as part of building the house. Adjacent stops lie on the
## same bank of the river and never send the rider back through a building.
const PLAN = preload("res://world/mill_village.gd")
const ROUNDS := [
	[["Smythe Street",-2120,-2680],["Norwood Street",-2253,-2663],["Donaldson Street",-2325,-2598]],
	[["Colonial Avenue",-2074,-2821],["Highlawn Avenue",-2199,-2951],["Odom Circle",-2129,-3063]],
	[["Hellams Street",-2207,-2632],["McBeth Street",-2255,-2521],["Finley Street",-2384,-2573]],
	[["Odom Circle",-2082,-3012],["Highlawn Avenue",-2231,-2940],["Colonial Avenue",-2277,-2844]],
	[["Donaldson Street",-2235,-2597],["Norwood Street",-2333,-2679],["Finley Street",-2332,-2709]],
]
const BAG = preload("res://world/market/bread_bag.res")

static func plan(stops: Array, number: int) -> Dictionary:
	var route:Array = ROUNDS[posmod(number,ROUNDS.size())]
	var pool:Array[Vector3]=[]
	var names:Array[String]=[]
	for request in route:
		var center:=Vector2(request[1],request[2])
		var score:=INF
		var best: Array=[]
		for stop in stops:
			var p:Vector3=stop[0]
			var point:=Vector2(p.x,p.z)
			var dist:=point.distance_to(center)
			if dist>140.: continue
			if stop[1]!=request[0]: dist+=170.
			if dist>=score or stop[1] in names: continue
			var separate:=true
			for old in pool:
				if p.distance_squared_to(old)<58.*58.: separate=false
			if not separate: continue
			score=dist
			best=stop
		if best.is_empty(): return {}
		pool.append(best[0])
		names.append(best[1])
	return {"pool":pool,"streets":names,"n":0,"bakery":true,"total":pool.size(),"target":pool[0],"seq":true}

# Connect the mapped right-of-way to the café window. Crossing the grocery
# floor or the Reedy is never a shortcut. The two exits pass through the
# gaps in the actual parking bays and join their streets at the curb cuts.
static func walks(routes:Dictionary, graph:AStar2D):
	var exits:=[]
	for p:Vector2 in [PLAN.ENTRIES[0][2],PLAN.ENTRIES[2][2],Vector2(59.,-3.6)]:
		var q:=PLAN.world(p)
		var id:=graph.get_closest_point(q)
		if id<0 or q.distance_to(graph.get_point_position(id))>14.: return
		exits.append(id)
	var name_id:int=routes.names.size()
	routes.names.append("Café walk")
	var junctions:={}
	var used:={}
	for walk in [
		[Vector2(17.825,-3.97),Vector2(14.16,-3.97),Vector2(14.16,-8.714),
			Vector2(17.825,-8.714),Vector2(17.825,-19.35),Vector2(29.2,-19.35),
			Vector2(29.2,-28.),Vector2(30.55,-36.),Vector2(29.37,-52.),Vector2(25.53,-65.95)],
		[Vector2(17.825,-3.97),Vector2(19.06,-3.97),Vector2(19.06,2.25),
			Vector2(19.23,17.9),Vector2(17.3,23.),Vector2(16.19,38.),Vector2(15.94,45.12),
			Vector2(11.18,49.34),Vector2(10.23,59.75),Vector2(13.28,71.31)],
		[Vector2(3.87,-3.3),Vector2(9.3,-3.42),Vector2(14.16,-3.97),Vector2(17.825,-3.97),Vector2(19.06,-3.97),
			Vector2(30.,-3.97),Vector2(45.,-3.97),Vector2(56.8,-3.97)]]:
		var prev:=-1
		for pt:Vector2 in walk:
			var id:int=junctions.get_or_add(pt,routes.points.size())
			if id==routes.points.size(): routes.points.append([PLAN.world(pt).x,PLAN.world(pt).y])
			var edge:=Vector2i(mini(prev,id),maxi(prev,id))
			if prev>=0 and not used.has(edge):
				routes.edges.append([prev,id,name_id])
				used[edge]=true
			prev=id
		routes.edges.append([prev,exits.pop_front(),name_id])
