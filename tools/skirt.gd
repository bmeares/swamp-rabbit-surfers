extends RefCounted
## How a skirt hangs on the legs under it. The waist belongs to the hips.
## Farther down the thighs carry more and more of the cloth in front and at
## the sides, so the hem rides over a raised knee while the back keeps
## hanging. Between the legs the two shares run softly into each other.

# The shares of the hips, the left and the right thigh for one point of the
# cloth, measured from the hips. A hand above the knee the legs carry it all.
static func hold(p: Vector3) -> Vector3:
	var low := clampf((.02-p.y)/.33,0.,1.)
	var ahead := -p.z/maxf(Vector2(p.x*.7,p.z).length(),.12)
	var side := 1.-ahead*ahead
	# The back stays with the hips, so it also falls over a saddle. Only its hem
	# gives in to the legs, so on a bench it tucks under instead of hanging through.
	var tuck := .4*smoothstep(.14,.31,-p.y)
	var most := .9+.06*side if ahead>0. else lerpf(tuck,.96,side*side)
	var legs := most*(1.-pow(1.-low,2.5))
	var left := legs*(.5+.5*tanh(p.x*10.))
	return Vector3(1.-legs,left,legs-left)

# More rings between the given ones: the cut stays the same, but it can bend.
static func rings(rows: Array, step := .045) -> Array:
	var fine := [rows[0]]
	for j in range(1,rows.size()):
		var low: Array = rows[j-1]
		var high: Array = rows[j]
		var steps := ceili((high[0]-low[0])/step)
		for i in range(1,steps+1):
			var row := []
			for k in low.size(): row.append(lerpf(low[k],high[k],float(i)/steps))
			fine.append(row)
	return fine

# The inside, seen from below: up along the cloth and closed over the legs.
static func lining(hem: Array) -> Array:
	var rows := []
	for step in [[.095,.001,.001],[.09,.56,.53],[.065,.91,.87],[.02,.987,.97],[0.,1.,1.]]:
		var row := hem.duplicate()
		row[0] += step[0]
		row[1] *= step[1]
		row[2] *= step[2]
		rows.append(row)
	return rows
