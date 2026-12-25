extends RefCounted
## Hampton Station's yard, between Cedar Lane Court and the south hall: a few tables in the shade beside the coffee trike, two
## benches, young trees at the edges. Everything stands round the open middle: the photo spot (-1312, -2208), the way to
## the hall's doors and the way in from the street stay free, and so does the view of the hall from the south.
const YAW := .447   # along the hall's south front

static func build(places) -> void:
	for row in [[Vector2(-1325.4, -2206.6), .2], [Vector2(-1328.2, -2212.4), 1.1], [Vector2(-1322.6, -2213.6), 2.3]]:
		var table: MeshInstance3D = places._at("YardTable", places.BISTRO, row[0], row[1], false, 70.)
		places._solid(table, Vector3(0, .342, 0), Vector3(.47, .734, .47))
		places._seat(table, Vector3(0, .513, .837), 0., "Hampton Station")
		places._seat(table, Vector3(0, .513, -.837), PI, "Hampton Station")
	# Both benches look over the lawn at the brick hall.
	places._bench("Hampton Station", Vector2(-1303.2, -2201.6), .35)
	places._bench("Hampton Station", Vector2(-1322.4, -2196.4), -.35)
	places._grove(Vector2(-1332.6, -2207.4), places.MAPLE, .4, 8.2)
	places._grove(Vector2(-1326.6, -2219.4), places.DOGWOOD, 1.7, 5.8)
	places._grove(Vector2(-1298.4, -2206.8), places.MAPLE, 2.2, 8.8)
	places._grove(Vector2(-1296.6, -2218.6), places.MYRTLE, .9, 6.6)
	places._grove(Vector2(-1309.4, -2194.6), places.DOGWOOD, 2.9, 5.6)
	# Flower tubs along the foot of the hall, clear of its doors.
	for q in [Vector2(-1324.6, -2226.4), Vector2(-1305.6, -2235.4)]:
		var tub: MeshInstance3D = places._at("YardPlanting", places.TOWN.PLANTER, q, YAW, false, 80.)
		places._solid(tub, Vector3(0, .386, 0), Vector3(2.06, .79, 1.18))
