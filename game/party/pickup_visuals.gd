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
 elif kind=="return":
  parts.append(TOYS._part(TOYS._box(Vector3(1.5,.18,1.1)),Vector3(0,.18,0),green))
  for x in [-.65,.65]: parts.append(TOYS._part(TOYS._box(Vector3(.12,.4,1.1)),Vector3(x,.42,0),cream))
  parts.append(TOYS._part(TOYS._box(Vector3(1.2,.4,.12)),Vector3(0,.42,.49),cream))
  parts.append(TOYS._part(TOYS._box(Vector3(.55,.08,.12)),Vector3(0,.29,0),Color("273d47")))
 return TOYS._node("PicnicBasket" if kind=="gift" else "Loaner_"+kind,parts)
