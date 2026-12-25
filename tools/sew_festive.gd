extends "res://../tools/sunday_cast.gd"
## Colors and small sewn pieces shared by the holiday bakes (bake_christmas.gd).
const W = preload("res://sunday/workshop.gd")
const U := Vector3.UP
const R := Vector3.RIGHT
const Z := Vector3.BACK
const INK := "2f3041"
const CREAM := "fff1cc"
const BUTTER := "ffca49"
const CORAL := "e35138"
const JADE := "25776a"
const GRAPE := "594386"
const HIDE := "854025"
const MOSS := "72a744"
const SKY := "6295b0"
const WHITE := "fff5dc"
const PINK := "f0867e"
const NAVY := "29456a"

# A four-petal dogwood pin. The same motif runs through the caps and bike helmet.
func flower(w, p: Vector3, size: float, cloth := CREAM, center := BUTTER):
	for i in 4:
		var a:=TAU*i/4+.62
		w.ball(p+Vector3(-sin(a),cos(a),0)*size*.47,Vector3(.41,.59,.16)*size,cloth,Basis(Z,a))
	w.ball(p-Z*size*.18,Vector3(.32,.32,.18)*size,center)

func star(w, p: Vector3, radius: float, cloth := BUTTER):
	for i in 5:
		var a:=TAU*i/5
		var ray:=Vector3(-sin(a),cos(a),0)
		w.rod(p-ray*.19*radius,p+ray*.88*radius,radius*.27,cloth,true)
	w.ball(p-Z*.008,Vector3(.36,.36,.16)*radius,cloth)

func mask(w, p: Vector3, size: float, cloth := CREAM):
	w.ball(p,Vector3(.46,.4,.17)*size,cloth)
	for s in [-1,1]:
		w.ball(p+Vector3(.19*s,.46,0)*size,Vector3(.145,.36,.11)*size,cloth,Basis(Z,-s*.24))
		w.ball(p+Vector3(.165*s,.516,-.093)*size,Vector3(.06,.16,.04)*size,PINK,Basis(Z,-s*.24))
		w.ball(p+Vector3(.18*s,.02,-.161)*size,Vector3(.046,.063,.031)*size,INK)
	w.ball(p+Vector3(0,-.083,-.178)*size,Vector3(.06,.047,.022)*size,CORAL)

func cap(w, cloth, rim, bill := false):
	w.sew([[.093,.353,.338,0],[.104,.392,.39,0],[.145,.398,.394,0],
		[.224,.387,.393,.006],[.307,.355,.362,.016],[.379,.302,.302,.022],
		[.422,.236,.231,.023],[.455,.141,.143,.019],[.466,.04,.035,.02],[.468,0,0,.02]],cloth,28)
	w.sew([[.099,.375,.381,0],[.102,.399,.398,0],[.119,.403,.403,0],
		[.134,.4,.401,0],[.14,.394,.395,0]],rim,32)
	if bill:
		w.ball(Vector3(0,.16,-.312),Vector3(.349,.035,.259),rim,Basis(R,-.115))
		w.ball(Vector3(0,.18,-.296),Vector3(.346,.034,.255),cloth,Basis(R,-.12))

func brim(w, width:float, cloth, trim, slope:=0.):
	w.sew([[.124,.313,.316,0],[.111,width*.92,width*.94,0],[.12+slope,width,width,0],
		[.14+slope,width*.99,width*.99,0],[.16,.388,.392,0]],cloth,32)
	w.sew([[.12+slope,width,width,0],[.127+slope,width*1.009,width*1.009,0],
		[.136+slope,width*1.002,width*1.002,0]],trim,32)

func ribbon(w, color, width := .4, height := .155, thickness := .057):
	w.sew([[height,width-.017,width-.017,0],[height+.008,width,width,0],
		[height+thickness-.006,width,width,0],[height+thickness,width-.009,width-.009,0]],color,28)
