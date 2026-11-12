extends RefCounted
# Greenville Cup HUD drawing kit. Static helpers draw onto any CanvasItem so the
# dashboard, minimap and results board share one visual language:
# Fraunces numerals for the things you glance at (place, countdown, finish),
# Source Sans for everything you read. Fonts/styles are created once.
const INK:=Color("132b2c")
const INK_SOFT:=Color("1d3b3a")
const PAPER:=Color("f6efdc")
const MUTED:=Color("a9c2b7")
const MINT:=Color("79ddc4")
const GOLD:=Color("f4ce76")
const CORAL:=Color("f2946b")
const SKY:=Color("92d7ff")
const TRACK:=Color("51716b")
const ORDINAL_SUFFIX:=["th","st","nd","rd"]
const ITEM_COLORS:={"bubble":SKY,"confetti":Color("f29cb3"),"jetpack":GOLD}
const ITEM_ORDER:=["confetti","bubble","jetpack"] # roulette cycle
const POWER_COLORS:={"speed":GOLD,"sprint":MINT,"jump":SKY}
const FRAUNCES:="res://ui/fonts/fraunces/Fraunces.ttf"
const SOURCE_SANS:="res://ui/fonts/sourcesans3/SourceSans3.ttf"
static var _fonts: Dictionary={}
static var _boxes: Dictionary={}
static var _numbers: Dictionary={}

static func _face(path: String,axes: Dictionary) -> Font:
 if not ResourceLoader.exists(path):return ThemeDB.fallback_font
 var face:=FontVariation.new();face.base_font=load(path)
 var server:=TextServerManager.get_primary_interface();var tags: Dictionary={}
 for key: String in axes:tags[server.name_to_tag(key)]=axes[key]
 face.variation_opentype=tags
 return face

# "display": soft heavy Fraunces; "bold"/"body": Source Sans 3.
static func font(role: String) -> Font:
 if not _fonts.has(role):
  match role:
   "display":_fonts[role]=_face(FRAUNCES,{"wght":800,"opsz":72,"SOFT":100,"WONK":1})
   "bold":_fonts[role]=_face(SOURCE_SANS,{"wght":750})
   _:_fonts[role]=_face(SOURCE_SANS,{"wght":560})
 return _fonts[role]

static func number(value: int) -> String:
 # Cached decimal strings: the HUD redraws often and must not allocate them.
 if not _numbers.has(value):_numbers[value]=str(value)
 return _numbers[value]

static func suffix(place: int) -> String:
 var teen:=place%100>=11 and place%100<=13
 return ORDINAL_SUFFIX[0] if teen or place%10>3 else ORDINAL_SUFFIX[place%10]

static func box(fill: Color,edge:=Color(0,0,0,0),radius:=10,border:=0) -> StyleBoxFlat:
 var key:=Vector4i(fill.to_rgba32(),edge.to_rgba32(),radius,border)
 if not _boxes.has(key):
  var style:=StyleBoxFlat.new();style.bg_color=fill;style.border_color=edge
  style.set_border_width_all(border);style.set_corner_radius_all(radius);style.anti_aliasing=true
  _boxes[key]=style
 return _boxes[key]

static func plate(canvas: CanvasItem,rect: Rect2,edge:=Color(0,0,0,0),radius:=12,alpha:=.86):
 canvas.draw_style_box(box(Color(INK,alpha),edge,radius,2 if edge.a>0 else 0),rect)

static func width(text: String,size: int,role:="body") -> float:
 return font(role).get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x

# Text with a dark outline so it reads over bright sky and asphalt alike.
static func text(canvas: CanvasItem,at: Vector2,value: String,size: int,color:=PAPER,role:="body",outline:=0,align:=HORIZONTAL_ALIGNMENT_LEFT,max_width:=-1.0):
 var face:=font(role)
 if align!=HORIZONTAL_ALIGNMENT_LEFT:
  var measured:=face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
  at.x-=measured*(.5 if align==HORIZONTAL_ALIGNMENT_CENTER else 1.0)
 if outline>0:canvas.draw_string_outline(face,at,value,HORIZONTAL_ALIGNMENT_LEFT,max_width,size,outline,Color(INK,.92))
 canvas.draw_string(face,at,value,HORIZONTAL_ALIGNMENT_LEFT,max_width,size,color)

static func fit(value: String,size: int,limit: float,role:="body") -> String:
 if width(value,size,role)<=limit:return value
 while value.length()>2 and width(value+"…",size,role)>limit:value=value.left(-1)
 return value+"…"

# Big ordinal "2nd": numeral in Fraunces, suffix raised beside it.
static func ordinal(canvas: CanvasItem,baseline_left: Vector2,place: int,size: int,color: Color,scale_value:=1.0) -> float:
 var big:=roundi(size*scale_value);var small:=maxi(10,roundi(big*.38))
 var digits:=number(place);var digits_width:=width(digits,big,"display")
 text(canvas,baseline_left,digits,big,color,"display",maxi(4,roundi(big*.09)))
 text(canvas,baseline_left+Vector2(digits_width+big*.04,-big*.42),suffix(place),small,color,"display",maxi(3,roundi(small*.18)))
 return digits_width+big*.04+width(suffix(place),small,"display")

# A controller face button or keycap. Pad letters sit in a disc; keys in a cap.
static func glyph(canvas: CanvasItem,center: Vector2,label: String,size: int,pad: bool,color:=GOLD):
 var face_width:=width(label,size,"bold")
 var rect:=Rect2(center-Vector2(maxf(face_width*.5+size*.42,size*.62),size*.66),Vector2(maxf(face_width+size*.84,size*1.24),size*1.32))
 if pad and label.length()<=2:canvas.draw_circle(center,rect.size.y*.5,color);canvas.draw_arc(center,rect.size.y*.5,0,TAU,24,Color(INK,.6),1.5,true)
 else:canvas.draw_style_box(box(color,Color(INK,.5),roundi(size*.3),1),rect)
 text(canvas,center+Vector2(0,size*.36),label,size,INK,"bold",0,HORIZONTAL_ALIGNMENT_CENTER)

static func bar(canvas: CanvasItem,rect: Rect2,ratio: float,color: Color,back:=Color(INK,.7)):
 var radius:=roundi(rect.size.y*.5)
 canvas.draw_style_box(box(back,Color(0,0,0,0),radius),rect)
 if ratio>0.001:canvas.draw_style_box(box(color,Color(0,0,0,0),radius),Rect2(rect.position,Vector2(maxf(rect.size.y,rect.size.x*clampf(ratio,0,1)),rect.size.y)))

static func item_icon(canvas: CanvasItem,at: Vector2,kind: String,radius: float,color: Color):
 match kind:
  "bubble":
   canvas.draw_circle(at,radius*.82,Color(color,.2));canvas.draw_arc(at,radius*.82,0,TAU,32,color,maxf(2,radius*.14),true)
   canvas.draw_arc(at,radius*.55,PI*1.13,PI*1.6,12,PAPER,maxf(1.5,radius*.12),true)
  "confetti":
   canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-radius*.9,radius*.5),at+Vector2(-radius*.6,-radius*.35),at+Vector2(-radius*.2,-radius*.8),at+Vector2(radius*.2,-radius*.8),at+Vector2(radius*.6,-radius*.35),at+Vector2(radius*.9,radius*.5)]),color)
   canvas.draw_line(at+Vector2(-radius,radius*.6),at+Vector2(radius,radius*.6),PAPER,maxf(1.5,radius*.13),true)
   canvas.draw_circle(at+Vector2(0,radius*.9),radius*.18,color)
  "jetpack":
   for side in [-1,1]:
    canvas.draw_style_box(box(color,Color(0,0,0,0),3),Rect2(at+Vector2(side*radius*.45-radius*.23,-radius*.75),Vector2(radius*.46,radius*1.2)))
    canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(side*radius*.45-radius*.2,radius*.5),at+Vector2(side*radius*.45+radius*.2,radius*.5),at+Vector2(side*radius*.45,radius*1.1)]),CORAL)
  "pickup":
   canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(0,-radius),at+Vector2(radius,0),at+Vector2(0,radius),at+Vector2(-radius,0)]),color)
  _:
   canvas.draw_arc(at,radius*.62,0,TAU,24,Color(MUTED,.45),2,true)

static func chevron(canvas: CanvasItem,at: Vector2,direction: Vector2,size: float,color: Color,thickness:=3.0):
 var side:=direction.orthogonal()
 canvas.draw_polyline(PackedVector2Array([at-direction*size*.5+side*size*.6,at+direction*size*.5,at-direction*size*.5-side*size*.6]),color,thickness,true)

# Checkered start/finish flag (also used on the minimap start line).
static func checker(canvas: CanvasItem,rect: Rect2,cells:=Vector2i(4,3)):
 var cell:=rect.size/Vector2(cells)
 for y in cells.y:
  for x in cells.x:canvas.draw_rect(Rect2(rect.position+cell*Vector2(x,y),cell),PAPER if (x+y)%2==0 else INK)

# Power-up stack icons: speed (double chevron), sprint (bolt), jump (up arrow).
static func power_icon(canvas: CanvasItem,at: Vector2,kind: String,r: float,color: Color):
 match kind:
  "speed":
   for i in 2:chevron(canvas,at+Vector2((i-.5)*r*.7,0),Vector2.RIGHT,r*.9,color,maxf(2,r*.32))
  "sprint":
   canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(r*.25,-r),at+Vector2(-r*.55,r*.12),at+Vector2(-r*.02,r*.12),at+Vector2(-r*.25,r),at+Vector2(r*.55,-r*.12),at+Vector2(r*.02,-r*.12)]),color)
  "jump":
   chevron(canvas,at+Vector2(0,-r*.2),Vector2.UP,r*.95,color,maxf(2,r*.32))
   canvas.draw_line(at+Vector2(-r*.6,r*.75),at+Vector2(r*.6,r*.75),color,maxf(2,r*.28),true)
  _:
   canvas.draw_circle(at,r*.5,color)
