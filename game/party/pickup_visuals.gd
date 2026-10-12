extends RefCounted
# Recognizable session-only picnic baskets and loaner wheels, resting on ground.
const TOYS = preload("res://party/toy_visuals.gd")
static func station(kind: String) -> Node3D:
 var parts:=[]
 var cream:=Color("f5eacb")
 var green:=Color("5fc9b8")
 if kind=="gift":
  var wicker:=Color("b87a42")
  parts.append(TOYS._part(TOYS._box(Vector3(1.3,.12,.85)),Vector3(0,.12,0),wicker))
  for x in [-.61,.61]: parts.append(TOYS._part(TOYS._box(Vector3(.10,.56,.85)),Vector3(x,.39,0),wicker))
  for z in [-.39,.39]: parts.append(TOYS._part(TOYS._box(Vector3(1.3,.56,.10)),Vector3(0,.39,z),wicker))
  parts.append(TOYS._part(TOYS._box(Vector3(1.15,.04,.72)),Vector3(0,.64,0),cream))
  for x in [-.43,.43]: parts.append(TOYS._part(TOYS._box(Vector3(.07,.65,.07)),Vector3(x,.95,0),wicker))
  parts.append(TOYS._part(TOYS._box(Vector3(.93,.07,.07)),Vector3(0,1.27,0),wicker))
  for x in [-.3,0,.3]: parts.append(TOYS._part(TOYS._ball(.16),Vector3(x,.79,0),Color("f08a6c") if x==0 else green))
 elif kind=="ride":
  # A neutral parking dock serves each rider's selected match vehicle.
  parts.append(TOYS._part(TOYS._box(Vector3(1.6,.05,2.2)),Vector3(0,.04,0),cream))
  for x in [-.65,.65]:
   parts.append(TOYS._part(TOYS._box(Vector3(.09,.7,.09)),Vector3(x,.4,0),green))
  parts.append(TOYS._part(TOYS._box(Vector3(1.4,.09,.09)),Vector3(0,.75,0),green))
 elif kind=="return":
  parts.append(TOYS._part(TOYS._box(Vector3(1.5,.18,1.1)),Vector3(0,.18,0),green))
  for x in [-.65,.65]: parts.append(TOYS._part(TOYS._box(Vector3(.12,.4,1.1)),Vector3(x,.42,0),cream))
  parts.append(TOYS._part(TOYS._box(Vector3(1.2,.4,.12)),Vector3(0,.42,.49),cream))
  parts.append(TOYS._part(TOYS._box(Vector3(.55,.08,.12)),Vector3(0,.29,0),Color("273d47")))
 elif kind=="skates":
  for x in [-.32,.32]:
   parts.append(TOYS._part(TOYS._box(Vector3(.30,.28,.62)),Vector3(x,.32,0),green))
   parts.append(TOYS._part(TOYS._box(Vector3(.28,.25,.24)),Vector3(x,.56,.17),cream))
   for z in [-.22,-.07,.07,.22]:
    parts.append(TOYS._part(TOYS._tube(.07,.24),Vector3(x,.11,z),Color("364352"),Vector3(0,0,PI/2)))
 else:
  # Loaner stations display the vehicle itself on a low mat, rather than a cube.
  parts.append(TOYS._part(TOYS._box(Vector3(1.6,.05,2.2)),Vector3(0,.04,0),cream))
  var board: bool=kind=="longboard"
  var scooter: bool=kind=="scooter"
  var radius:=.13 if board else .2 if scooter else .36
  var height:=.24 if board else .32 if scooter else .68
  for z in [-.68,.68]:
   parts.append(TOYS._part(TOYS._tube(radius,.12),Vector3(0,radius+.08,z),Color("364352"),Vector3(0,0,PI/2)))
  parts.append(TOYS._part(TOYS._box(Vector3(.34,.12,1.45)),Vector3(0,height,0),green))
  if not board:
   parts.append(TOYS._part(TOYS._box(Vector3(.08,.90,.08)),Vector3(0,height+.35,-.67),green))
   parts.append(TOYS._part(TOYS._box(Vector3(.65,.08,.08)),Vector3(0,height+.80,-.67),Color("364352")))
  if not board and not scooter:
   parts.append(TOYS._part(TOYS._box(Vector3(.08,.47,.08)),Vector3(0,height+.18,.40),green))
   parts.append(TOYS._part(TOYS._box(Vector3(.34,.09,.28)),Vector3(0,height+.44,.40),Color("364352")))
 return TOYS._node("PicnicBasket" if kind=="gift" else "Loaner_"+kind,parts)
