extends RefCounted
## Walking and cycling directions on Heritage Green. Join the promenades
## to the street graph at the striped crossings, never through the buildings.
const G = preload("res://world/heritage_green.gd")
# Points on the door side of the walk, just outside the trigger's centre.
# The exact in-game targets still come from the models (green_pass.gd).
const RETURN := Vector2(-70.68,-1259.09)
const CLOCK := Vector2(-150.58,-1288.70)
const SIGAL := Vector2(-155.25,-1223.05)
const TICKET := Vector2(-38.29,-1169.36)
const GALLERY := Vector2(32.48,-1207.90)
const CHILDREN := Vector2(60.43,-1141.39)
const PLAZA := Vector2(29.7,-1191.77)
const JUNCTION := Vector2(-28.96,-1155.04)
const COURT := Vector2(7.,-1139.12)
const Y := Vector2(-118.8,-1221.5)
const WEST_FORK := Vector2(-117.38,-1236.2)
const SOUTH_FORK := Vector2(-104.61,-1200.11)

static func walks(data:Dictionary,streets:AStar2D):
	var junctions:={}
	var label:int=data.names.size()
	data.names.append("Heritage Green")
	# This also keeps the directions working from the rest of the city.
	# No point ids from a particular release of story_routes are assumed.
	for i in G.CROSSINGS.size():
		var p:Vector2=G.CROSSINGS[i]
		var nearest:=streets.get_closest_point(p)
		if nearest < 0 or streets.get_point_position(nearest).distance_to(p)>9.: continue
		var point:=_point(data,junctions,p)
		data.edges.append([nearest,point,label])
	for line:Array in [
		[RETURN,Vector2(-67.,-1258.62),G.LIBRARY,G.NORTH_WEST,G.CROSSINGS[0],G.NORTH_EAST,G.NORTH_BEND,Vector2(-3.,-1259.88),Vector2(8.1,-1249.13),Vector2(7.49,-1221.34),Vector2(7.,-1195.59),PLAZA,GALLERY],
		[CLOCK,Vector2(-147.52,-1283.08),G.HISTORY,Vector2(-113.1,-1250.72),G.SPINE,Vector2(-79.6,-1242.05),G.RETURN_FORK,G.LIBRARY],
		[G.HISTORY,Vector2(-132.64,-1251.8),WEST_FORK,G.SPINE,Y,WEST_FORK],
		[SIGAL,Vector2(-157.9,-1220.32),Vector2(-146.77,-1208.3),G.MUSIC,Y],
		[G.SPINE,G.MIDDLE_WEST,G.CROSSINGS[1],G.MIDDLE_EAST,G.SOUTH_EAST,Vector2(-48.58,-1163.87),G.TICKET],
		[G.SPINE,SOUTH_FORK,G.SOUTH_WEST,G.CROSSINGS[2],G.SOUTH_EAST],
		[TICKET,Vector2(-39.74,-1165.72),G.TICKET,JUNCTION,COURT,G.PLAY,G.CHILDRENS_STEPS,Vector2(57.46,-1134.69),CHILDREN],
		[JUNCTION,G.ART,COURT],
		[G.ART,Vector2(7.,-1195.59)],
		[G.ART,PLAZA],
		[G.ART,G.SOUTH_CORNER,G.CHILDRENS_STEPS],
		[PLAZA,Vector2(38.48,-1158.11),G.SOUTH_CORNER],
		[Vector2(-67.,-1258.62),G.RETURN_FORK],
		[Vector2(7.49,-1221.34),Vector2(1.98,-1220.36),Vector2(-21.39,-1167.41),G.ART],
	]:
		var previous:=-1
		for p:Vector2 in line:
			var point:=_point(data,junctions,p)
			if previous>=0: data.edges.append([previous,point,label])
			previous=point

static func _point(data:Dictionary,index:Dictionary,p:Vector2)->int:
	if not index.has(p):
		index[p]=data.points.size()
		data.points.append([p.x,p.y])
	return index[p]
