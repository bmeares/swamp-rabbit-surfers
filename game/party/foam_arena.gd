extends RefCounted
# Unity Park Foam Tag arena: a two-storey laser-tag build on one levelled datum.
# Pure data + construction + geometry queries. Rules live in ground_shootout.gd,
# CPU riders in foam_bots.gd. Every peer builds the identical arena from the
# layout tables below and the host's datum (state.shootout.datum).
# Local coordinates: x runs Blue(-) -> Gold(+), z is lateral, y is above datum.
# Each table lists the Blue-leaning half; the Gold half is the same piece rotated
# 180 degrees about the centre, so neither team gets a better deck or stair.
const ART=preload("res://party/arena_art.gd")
const HALF:=Vector2(32,23)
const DECK_LAYER:=4096 # walkable decks, stairs, railings, posts, fence: shared camera rays ignore them
const SHOT_MASK:=1|DECK_LAYER
const DECK_H:=2.8 # deck walking surface above the arena floor
const DECK_T:=.3
const RAIL_H:=1.0 # parapets cover legs and torso; heads stay exposed
const RAIL_T:=.18
const STAIR_RUN:=5.6 # 26.6 degree ramp collider, rendered as 10 open steps
const STAIR_W:=2.8 # wide enough that an off-centre approach lands on the ramp, not a rail end
const STAIR_STEPS:=10
const RAIL_FOOT:=2.2 # the lowest 2.2 m of each stair (about four steps) has no handrail
const RAIL_HEAD:=.6 # the tilted rail stops short of the deck edge so its corner never pokes onto the deck
const FENCE_H:=2.4 # one jump (1.9 m) cannot leave the arena
const POST:=.3
const COLORS:=[Color("70baf0"),Color("e8c547")]
const NEUTRAL:=[Color("76a99a"),Color("c99965")]
const DECKS:=[Rect2(-11,-15,12.25,6)]
const BRIDGE:=Rect2(-1.25,-9,2.5,18) # self-symmetric catwalk over the middle lane
const PAD:=Vector2.ZERO # power-up pad on the bridge centre
# Every deck has a home stair and a flank stair that comes up from the rival side.
const STAIRS:=[
 {"top":Vector2(-11,-13.5),"dir":Vector2(-1,0),"deck":0},
 {"top":Vector2(1.25,-13.7),"dir":Vector2(1,0),"deck":0}]
# Parapet panels on deck edges; the spaces between them are open drops.
const PARAPETS:=[
 [Vector2(-10.5,-15),Vector2(-7,-15)],[Vector2(-5,-15),Vector2(-1.5,-15)],
 [Vector2(-11,-11.5),Vector2(-11,-9)],
 [Vector2(-11,-9),Vector2(-8.5,-9)],[Vector2(-6,-9),Vector2(-3.5,-9)],
 [Vector2(1.25,-11.8),Vector2(1.25,-9)],
 [Vector2(-1.25,-7.5),Vector2(-1.25,-2)],[Vector2(1.25,-7.5),Vector2(1.25,-2)]]
# Ground cover: tall pieces (>=2.2) hide a rider, low walls (1.2) leave the head open.
const COVERS:=[
 {"at":Vector2(-23.5,-12),"size":Vector3(1.2,2.6,8.4),"team":true}, # spawn screens: decks cannot see return pockets
 {"at":Vector2(-23.5,0),"size":Vector3(1.2,2.6,8.4),"team":true},
 {"at":Vector2(-23.5,12),"size":Vector3(1.2,2.6,8.4),"team":true},
 {"at":Vector2(-16,-5),"size":Vector3(2.4,2.4,2.4)},
 {"at":Vector2(-16,6),"size":Vector3(1.0,1.2,4.0)},
 {"at":Vector2(-8,-3.5),"size":Vector3(1.0,1.2,4.0)},
 {"at":Vector2(-6,5),"size":Vector3(2.4,2.4,2.4)},
 {"at":Vector2(-11,19),"size":Vector3(4.0,1.2,1.0)},
 {"at":Vector2(-4,-19),"size":Vector3(3.0,2.2,1.2)},
 {"at":Vector2(-13,12),"size":Vector3(2.2,2.2,2.2)}]
const RETURN_X:=27.0
const RETURN_LANES:=[-12.0,0.0,12.0]

var center:=Vector2.ZERO
var datum:=0.0
var decks: Array[Rect2]=[] # both teams' decks, index 0 Blue-leaning, 1 Gold-leaning
var walk_rects: Array[Rect2]=[] # every raised walking surface, including the bridge
var stairs: Array[Dictionary]=[] # {top,bottom,dir,deck,team}
var covers: Array[Dictionary]=[] # {at,size,team(-1 neutral)}
var parapets: Array=[] # [Vector2,Vector2]
var ground_blocks: Array[Rect2]=[] # 2D footprints that stop ground movement

func _init(origin:=Vector2.ZERO,level:=0.0):
 center=origin;datum=level
 for rect: Rect2 in DECKS:decks.append(rect)
 for rect: Rect2 in DECKS:decks.append(mirror_rect(rect))
 # The bridge's walk area overlaps each deck by a metre so inset route checks
 # pass the junction; only the visual bridge stops at the deck edge.
 walk_rects.assign(decks.duplicate());walk_rects.append(BRIDGE.grow_individual(0,1,0,1))
 for team in 2:
  for row: Dictionary in STAIRS:
   var top: Vector2=row.top if team==0 else -row.top;var dir: Vector2=row.dir if team==0 else -row.dir
   stairs.append({"top":top,"dir":dir,"bottom":top+dir*STAIR_RUN,"deck":int(row.deck)+team,"team":0 if (top+dir*STAIR_RUN).x<0 else 1})
 for team in 2:
  for row: Dictionary in COVERS:
   covers.append({"at":row.at if team==0 else -row.at,"size":row.size,"team":team if row.get("team",false) else -1})
  for pair: Array in PARAPETS:
   var a: Vector2=pair[0] if team==0 else -pair[0];var b: Vector2=pair[1] if team==0 else -pair[1]
   parapets.append([a,b])
 for cover: Dictionary in covers:ground_blocks.append(Rect2(cover.at-Vector2(cover.size.x,cover.size.z)*.5,Vector2(cover.size.x,cover.size.z)))
 for stair: Dictionary in stairs:ground_blocks.append(stair_rect(stair))
 for at: Vector2 in posts():ground_blocks.append(Rect2(at-Vector2.ONE*POST*.5,Vector2.ONE*POST))

static func mirror_rect(rect: Rect2) -> Rect2:return Rect2(-rect.end,rect.size)
static func stair_rect(stair: Dictionary) -> Rect2:
 var a: Vector2=stair.top;var b: Vector2=stair.bottom;var side:=Vector2(-stair.dir.y,stair.dir.x)*STAIR_W*.5
 return Rect2(a.min(b)-side.abs(),(a-b).abs()+side.abs()*2)

func world(local: Vector3) -> Vector3:return Vector3(center.x+local.x,datum+local.y,center.y+local.z)
func local2(at: Vector3) -> Vector2:return Vector2(at.x-center.x,at.z-center.y)
func floor_point(local: Vector2) -> Vector3:return world(Vector3(local.x,0,local.y))
func deck_point(local: Vector2) -> Vector3:return world(Vector3(local.x,DECK_H,local.y))
func pad_point() -> Vector3:return deck_point(PAD)
func return_point(team: int,lane: float) -> Vector3:return floor_point(Vector2(-RETURN_X if team==0 else RETURN_X,lane))

func on_walk(local: Vector2,inset:=0.0) -> bool:
 for rect: Rect2 in walk_rects:
  if rect.grow(-inset).has_point(local):return true
 return false
# 0 ground, 1 raised walkway; stairs count as raised once above half height.
func level_of(at: Vector3) -> int:
 return 1 if at.y-datum>DECK_H*.55 and on_walk(local2(at),-.4) else 0
# Height of the walkable surface a rider at this point stands on or falls toward.
func support_height(at: Vector3) -> float:
 var local:=local2(at)
 if at.y-datum>DECK_H-.6 and on_walk(local,-.2):return datum+DECK_H
 for stair: Dictionary in stairs:
  var along: float=(local-stair.top).dot(stair.dir);var across: float=absf((local-stair.top).dot(Vector2(-stair.dir.y,stair.dir.x)))
  if along>=0 and along<=STAIR_RUN and across<=STAIR_W*.5:return datum+DECK_H*(1.0-along/STAIR_RUN)
 return datum
func inside(at: Vector3,margin:=0.0) -> bool:
 return Rect2(-HALF-Vector2.ONE*margin,(HALF+Vector2.ONE*margin)*2).has_point(local2(at))

func posts() -> Array:
 var out: Array=[]
 for rect: Rect2 in decks:
  for x in [rect.position.x+.25,rect.position.x+rect.size.x*.5,rect.end.x-.25]:
   for z in [rect.position.y+.25,rect.end.y-.25]:out.append(Vector2(x,z))
 for z in [-4.5,4.5]:
  for x in [BRIDGE.position.x+.2,BRIDGE.end.x-.2]:out.append(Vector2(x,z))
 return out

# A ground route between two floor points: blocked by cover, stairs and posts.
func ground_clear(a: Vector2,b: Vector2,inflate:=.8) -> bool:
 if not Rect2(-HALF+Vector2.ONE*1.2,(HALF-Vector2.ONE*1.2)*2).has_point(a) or not Rect2(-HALF+Vector2.ONE*1.2,(HALF-Vector2.ONE*1.2)*2).has_point(b):return false
 for rect: Rect2 in ground_blocks:
  if _segment_hits_rect(a,b,rect.grow(inflate)):return false
 return true
# A raised route stays on the decks and bridge the whole way.
func deck_clear(a: Vector2,b: Vector2,inset:=.55) -> bool:
 var steps:=maxi(2,ceili(a.distance_to(b)/.5))
 for i in steps+1:
  if not on_walk(a.lerp(b,float(i)/steps),inset):return false
 return true
static func _segment_hits_rect(a: Vector2,b: Vector2,rect: Rect2) -> bool:
 if rect.has_point(a) or rect.has_point(b):return true
 var corners:=[rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]
 for i in 4:
  if Geometry2D.segment_intersects_segment(a,b,corners[i],corners[(i+1)%4])!=null:return true
 return false

# ---------------------------------------------------------------- construction
# Static colliders: one body for the floor, one for ground cover (layer 1, as
# before) and one for every raised piece on DECK_LAYER. Visuals are merged per
# material, so the whole arena is a handful of meshes.
func build(parent: Node3D,low_ground: float) -> Dictionary:
 var parts: Dictionary={}
 var floor_body:=_body(parent,"FoamTagGround",1)
 var cover_body:=_body(parent,"FoamTagCover",1)
 var deck_body:=_body(parent,"FoamTagDecks",DECK_LAYER)
 _floor(floor_body,parts,low_ground)
 for cover: Dictionary in covers:_cover(cover_body,parts,cover)
 for index in decks.size():_deck(deck_body,parts,decks[index],index)
 _bridge(deck_body,parts)
 for stair: Dictionary in stairs:_stair(deck_body,parts,stair)
 for pair: Array in parapets:_parapet(deck_body,parts,pair[0],pair[1])
 for at: Vector2 in posts():
  _shape(deck_body,Vector3(POST,DECK_H-DECK_T,POST),Transform3D(Basis.IDENTITY,world(Vector3(at.x,(DECK_H-DECK_T)*.5,at.y))))
  _add(parts,"metal",Color("6f7c86"),ART._box(Vector3(POST,DECK_H-DECK_T,POST)),Transform3D(Basis.IDENTITY,world(Vector3(at.x,(DECK_H-DECK_T)*.5,at.y))))
 _fence(deck_body,parts)
 _markings(parts)
 var root:=Node3D.new();root.name="FoamTagArt";parent.add_child(root)
 for key: String in parts:
  var entry: Dictionary=parts[key]
  ART._batch(root,entry.parts,entry.material)
 for child in root.get_children():
  if child is GeometryInstance3D and key_is_transparent(child.material_override):child.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 return {"floor":floor_body,"cover":cover_body,"decks":deck_body,"art":root}

static func key_is_transparent(material: Material) -> bool:
 return material is BaseMaterial3D and material.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED

func _body(parent: Node3D,title: String,layer: int) -> StaticBody3D:
 var body:=StaticBody3D.new();body.name=title;body.collision_layer=layer;body.collision_mask=0;parent.add_child(body);return body
func _shape(body: StaticBody3D,size: Vector3,xf: Transform3D):
 var collision:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=size;collision.shape=box;collision.transform=xf;body.add_child(collision)
func _add(parts: Dictionary,kind: String,color: Color,mesh: Mesh,xf: Transform3D,material: Material=null):
 var key:=kind+":"+color.to_html()
 if not parts.has(key):parts[key]={"parts":[],"material":material if material else ART.mat(kind,color)}
 parts[key].parts.append({"mesh":mesh,"transform":xf})
func _solid(body: StaticBody3D,parts: Dictionary,kind: String,color: Color,size: Vector3,xf: Transform3D):
 _shape(body,size,xf);_add(parts,kind,color,ART._box(size),xf)

func _floor(body: StaticBody3D,parts: Dictionary,low_ground: float):
 # One level floor for both teams. Where the park lawn dips below the datum a
 # plinth skirt closes the gap; the slab top is the exact surface riders use.
 var size:=Vector3(HALF.x*2+2,.6,HALF.y*2+2)
 _shape(body,size,Transform3D(Basis.IDENTITY,world(Vector3(0,-.3,0))))
 var turf:=ART._box(Vector3(size.x,.04,size.z))
 _add(parts,"grass",Color("5f8c55"),turf,Transform3D(Basis.IDENTITY,world(Vector3(0,-.02,0))))
 var skirt:=maxf(.2,datum-low_ground+.3)
 _add(parts,"rubber",Color("3b4a4f"),ART._box(Vector3(size.x+.1,skirt,size.z+.1)),Transform3D(Basis.IDENTITY,world(Vector3(0,-.04-skirt*.5,0))))

func _cover(body: StaticBody3D,parts: Dictionary,cover: Dictionary):
 var size: Vector3=cover.size;var at: Vector2=cover.at
 var color: Color=COLORS[int(cover.team)] if int(cover.team)>=0 else NEUTRAL[0] if size.y>2 else NEUTRAL[1]
 var xf:=Transform3D(Basis.IDENTITY,world(Vector3(at.x,size.y*.5,at.y)))
 _solid(body,parts,"foam",color,size,xf)
 for x in [-1,1]:
  for z in [-1,1]:_add(parts,"rubber",Color("284b49"),ART._box(Vector3(.12,size.y+.04,.12)),xf.translated(Vector3(x*(size.x*.5-.025),0,z*(size.z*.5-.025))))
 for y in [-1,1]:_add(parts,"fabric",Color("f5e6bd"),ART._box(Vector3(size.x+.03,.09,size.z+.03)),xf.translated(Vector3(0,y*size.y*.31,0)))

func _deck(body: StaticBody3D,parts: Dictionary,rect: Rect2,team: int):
 var mid:=rect.get_center()
 _shape(body,Vector3(rect.size.x,DECK_T,rect.size.y),Transform3D(Basis.IDENTITY,world(Vector3(mid.x,DECK_H-DECK_T*.5,mid.y))))
 _grating(parts,rect,team)

func _bridge(body: StaticBody3D,parts: Dictionary):
 var mid:=BRIDGE.get_center()
 _shape(body,Vector3(BRIDGE.size.x,DECK_T,BRIDGE.size.y),Transform3D(Basis.IDENTITY,world(Vector3(mid.x,DECK_H-DECK_T*.5,mid.y))))
 # The two bridge halves take their own team's trim.
 for team in 2:
  var half:=Rect2(BRIDGE.position.x,BRIDGE.position.y if team==0 else 0.0,BRIDGE.size.x,BRIDGE.size.y*.5)
  _grating(parts,half,team)
 var ring:=TorusMesh.new();ring.inner_radius=.95;ring.outer_radius=1.12;ring.rings=24;ring.ring_segments=4
 _add(parts,"plastic",Color("fff1c9"),ring,Transform3D(Basis.IDENTITY,pad_point()+Vector3.UP*.03))

# Open grating: riders under a deck stay visible from the Shared camera and the
# deck itself still reads as a solid walkway with a bright team-coloured frame.
func _grating(parts: Dictionary,rect: Rect2,team: int):
 var mid:=rect.get_center()
 var plate:=PlaneMesh.new();plate.size=Vector2(rect.size.x-.1,rect.size.y-.1)
 _add(parts,"grate",COLORS[team],plate,Transform3D(Basis.IDENTITY,world(Vector3(mid.x,DECK_H-.02,mid.y))),grate_material(COLORS[team]))
 var beam: Color=COLORS[team].darkened(.25)
 for side in [-1,1]:
  _add(parts,"foam",beam,ART._box(Vector3(rect.size.x,DECK_T,.16)),Transform3D(Basis.IDENTITY,world(Vector3(mid.x,DECK_H-DECK_T*.5,mid.y+side*(rect.size.y*.5-.08)))))
  _add(parts,"foam",beam,ART._box(Vector3(.16,DECK_T,rect.size.y)),Transform3D(Basis.IDENTITY,world(Vector3(mid.x+side*(rect.size.x*.5-.08),DECK_H-DECK_T*.5,mid.y))))
 for x in range(1,int(rect.size.x/2.0)):
  _add(parts,"metal",Color("59656d"),ART._box(Vector3(.08,.2,rect.size.y-.2)),Transform3D(Basis.IDENTITY,world(Vector3(rect.position.x+x*2.0,DECK_H-.2,mid.y))))

static var _grate_materials: Dictionary={}
static func grate_material(color: Color) -> StandardMaterial3D:
 var key:=color.to_html()
 if _grate_materials.has(key):return _grate_materials[key]
 var image:=Image.create(32,32,false,Image.FORMAT_RGBA8)
 for y in 32:
  for x in 32:
   var bar:=x%8==0 or y%8==0
   image.set_pixel(x,y,Color(1,1,1,.9) if bar else Color(.85,.9,.95,.05))
 image.generate_mipmaps()
 var material:=StandardMaterial3D.new()
 material.albedo_color=color.lightened(.25);material.albedo_texture=ImageTexture.create_from_image(image)
 material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;material.cull_mode=BaseMaterial3D.CULL_DISABLED
 material.uv1_triplanar=true;material.uv1_scale=Vector3.ONE*.5;material.roughness=.6
 material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
 _grate_materials[key]=material
 return material

func _stair(body: StaticBody3D,parts: Dictionary,stair: Dictionary):
 var dir: Vector2=stair.dir;var top: Vector2=stair.top;var bottom: Vector2=stair.bottom
 var slope:=Vector3(dir.x*STAIR_RUN,-DECK_H,dir.y*STAIR_RUN).normalized()
 var side:=Vector3(-dir.y,0,dir.x)
 var normal:=side.cross(slope)
 if normal.y<0:normal=-normal;side=-side
 var basis:=Basis(slope,normal,side).orthonormalized()
 var length:=Vector2(STAIR_RUN,DECK_H).length()
 # Ramp collider: its top surface runs from the deck edge into the floor, so
 # capsules and bots walk it like any slope (no per-step catching).
 var extend:=.6;var thick:=.3
 var a:=world(Vector3(top.x,DECK_H,top.y));var b:=world(Vector3(bottom.x,0,bottom.y))+slope*extend
 _shape(body,Vector3(length+extend,thick,STAIR_W),Transform3D(basis,(a+b)*.5-normal*thick*.5))
 var team: int=int(stair.team)
 var rise:=DECK_H/STAIR_STEPS;var tread:=STAIR_RUN/STAIR_STEPS
 for k in STAIR_STEPS:
  var along:=STAIR_RUN-(k+.5)*tread;var at:=top+dir*along
  var xf:=Transform3D(Basis(Vector3.UP,atan2(-dir.x,-dir.y)),world(Vector3(at.x,(k+.5)*rise-rise*.275,at.y)))
  _add(parts,"wood",Color("d7b27a"),ART._box(Vector3(STAIR_W-.1,rise*.55,tread+.04)),xf)
  _add(parts,"plastic",COLORS[team],ART._box(Vector3(STAIR_W-.06,.05,.08)),xf.translated_local(Vector3(0,rise*.3,-((tread+.04)*.5-.04))))
 # Stringers and handrails on both sides; rails also stop riders stepping off.
 for s in [-1,1]:
  var offset: Vector3=side*(STAIR_W*.5+.06)*s
  var stringer:=Transform3D(basis,(world(Vector3(top.x,DECK_H,top.y))+world(Vector3(bottom.x,0,bottom.y)))*.5+offset-normal*.12)
  _add(parts,"foam",COLORS[team].darkened(.25),ART._box(Vector3(length,.3,.12)),stringer)
  # Handrails start above the first steps: the open foot of the stair can be
  # entered from the side without catching a rail end at ground level.
  var rail_length:=length-RAIL_FOOT-RAIL_HEAD
  var rail:=Transform3D(basis,(world(Vector3(top.x,DECK_H,top.y))+world(Vector3(bottom.x,0,bottom.y)))*.5+slope*(RAIL_HEAD-RAIL_FOOT)*.5+offset+Vector3.UP*RAIL_H*.55)
  _shape(body,Vector3(rail_length,RAIL_H*1.1,.12),rail)
  _add(parts,"metal",Color("c7d0d4"),ART._box(Vector3(rail_length,.08,.1)),rail.translated_local(Vector3(0,RAIL_H*.5,0)))
  for k in 4:
   var t:=lerpf(RAIL_HEAD/length,1.0-RAIL_FOOT/length,(k+.5)/4.0)
   _add(parts,"metal",Color("8a979e"),ART._box(Vector3(.06,RAIL_H,.06)),Transform3D(Basis.IDENTITY,world(Vector3(top.x,DECK_H,top.y)).lerp(world(Vector3(bottom.x,0,bottom.y)),t)+offset+Vector3.UP*RAIL_H*.5))

func _parapet(body: StaticBody3D,parts: Dictionary,a: Vector2,b: Vector2):
 var mid:=(a+b)*.5;var length:=a.distance_to(b)
 var along:=(b-a).normalized()
 var inward:=Vector2(-along.y,along.x)
 # Sit the panel just inside the walk surface edge.
 if not on_walk(mid+inward*.3):inward=-inward
 mid+=inward*RAIL_T*.5
 var team:=0 if mid.y<0 else 1
 var basis:=Basis(Vector3.UP,atan2(-along.y,along.x))
 var xf:=Transform3D(basis,world(Vector3(mid.x,DECK_H+RAIL_H*.5,mid.y)))
 _shape(body,Vector3(length,RAIL_H,RAIL_T),xf)
 _add(parts,"foam",COLORS[team],ART._box(Vector3(length,RAIL_H*.72,RAIL_T)),xf.translated_local(Vector3(0,-RAIL_H*.14,0)))
 _add(parts,"rubber",Color("2d3a40"),ART._box(Vector3(length+.04,RAIL_H*.12,RAIL_T+.05)),xf.translated_local(Vector3(0,RAIL_H*.44,0)))
 _add(parts,"fabric",Color("f5e6bd"),ART._box(Vector3(length+.02,.07,RAIL_T+.03)),xf.translated_local(Vector3(0,RAIL_H*.24,0)))

func _fence(body: StaticBody3D,parts: Dictionary):
 var net:=StandardMaterial3D.new();net.albedo_color=Color(.12,.17,.19,.42);net.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;net.cull_mode=BaseMaterial3D.CULL_DISABLED;net.roughness=1
 for side in [-1,1]:
  for axis in 2:
   var length:=HALF.x*2 if axis==0 else HALF.y*2
   var at:=Vector3(0,FENCE_H*.5,side*(HALF.y+.15)) if axis==0 else Vector3(side*(HALF.x+.15),FENCE_H*.5,0)
   var size:=Vector3(length+.3,FENCE_H,.2) if axis==0 else Vector3(.2,FENCE_H,length+.3)
   _shape(body,size,Transform3D(Basis.IDENTITY,world(at)))
   _add(parts,"net",Color("1f2b30"),ART._box(Vector3(size.x,FENCE_H-.5,size.z)*Vector3(1,1,1)),Transform3D(Basis.IDENTITY,world(at+Vector3.UP*.15)),net)
   _add(parts,"rubber",Color("2d3a40"),ART._box(Vector3(size.x,.4,size.z+.04)),Transform3D(Basis.IDENTITY,world(Vector3(at.x,.2,at.z))))
   var count:=int(length/4.0)
   for i in count+1:
    var t:=-length*.5+i*length/count
    var post:=Vector3(t,FENCE_H*.5,at.z) if axis==0 else Vector3(at.x,FENCE_H*.5,t)
    _add(parts,"metal",Color("6f7c86"),ART._box(Vector3(.14,FENCE_H,.14)),Transform3D(Basis.IDENTITY,world(post)))
  # Team-coloured top rail along each half.
  for team in 2:
   var x0:=-HALF.x if team==0 else 0.0
   for z in [-HALF.y-.15,HALF.y+.15]:
    _add(parts,"plastic",COLORS[team],ART._box(Vector3(HALF.x,.12,.24)),Transform3D(Basis.IDENTITY,world(Vector3(x0+HALF.x*.5,FENCE_H,z))))
   _add(parts,"plastic",COLORS[team],ART._box(Vector3(.24,.12,HALF.y*2)),Transform3D(Basis.IDENTITY,world(Vector3((-HALF.x-.15) if team==0 else (HALF.x+.15),FENCE_H,0))))

func _markings(parts: Dictionary):
 var paint:=Color("efe6c8")
 _add(parts,"plastic",paint,ART._box(Vector3(.18,.02,HALF.y*2-1)),Transform3D(Basis.IDENTITY,world(Vector3(0,.012,0))))
 for team in 2:
  var sign:=-1.0 if team==0 else 1.0
  # Home zone tint behind the spawn screens.
  _add(parts,"plastic",Color("5f8c55").lerp(COLORS[team],.45),ART._box(Vector3(8.4,.02,HALF.y*2-1.2)),Transform3D(Basis.IDENTITY,world(Vector3(sign*(HALF.x-4.5),.008,0))))
  _add(parts,"plastic",paint,ART._box(Vector3(.14,.02,HALF.y*2-1)),Transform3D(Basis.IDENTITY,world(Vector3(sign*(HALF.x-8.8),.014,0))))
  for lane: float in RETURN_LANES:
   var ring:=TorusMesh.new();ring.inner_radius=1.05;ring.outer_radius=1.2;ring.rings=24;ring.ring_segments=4
   _add(parts,"plastic",COLORS[team],ring,Transform3D(Basis.IDENTITY,return_point(team,lane)+Vector3.UP*.03))
  # Tall team banners behind the home zone read from every camera.
  for z in [-HALF.y+3,HALF.y-3]:
   var pole:=world(Vector3(sign*(HALF.x-1.2),2.6,z))
   _add(parts,"metal",Color("6f7c86"),ART._box(Vector3(.14,5.2,.14)),Transform3D(Basis.IDENTITY,pole))
   _add(parts,"fabric",COLORS[team],ART._box(Vector3(.06,1.8,1.3)),Transform3D(Basis.IDENTITY,pole+Vector3(0,1.4,-.7*sign)))
