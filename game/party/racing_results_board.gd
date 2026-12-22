extends RefCounted
# Cup results drawing: the live finish board shown during the victory lap and
# the race / series recap shown in the results phase. Pure drawing from models
# the dashboard prepares; no state reads or writes here beyond the dashboard API.
const PAINT=preload("res://party/racing_hud_paint.gd")
const SERIES=preload("res://party/greenville_racing.gd")
const POINT_PLACES:=6
const PODIUM_HEIGHTS:=[1.0,.72,.52]
const PODIUM_ORDER:=[1,0,2]
const RIGHT_COLUMN:=.24 # competition._layout_result_controls reserves this width.

static func live(canvas: CanvasItem,rect: Rect2,rows: Array,s: float,series: bool):
 PAINT.plate(canvas,rect,Color(PAINT.GOLD,.7),14,.86)
 var size_value:=maxi(13,roundi(15*s));var row_h:=30.0*s
 PAINT.text(canvas,rect.position+Vector2(14*s,24*s),"Finish order",maxi(13,roundi(17*s)),PAINT.GOLD,"display")
 var limit:=mini(rows.size(),floori((rect.size.y-36*s)/row_h))
 for i in limit:
  var row: Dictionary=rows[i];var y:=rect.position.y+34*s+i*row_h;var base:=y+row_h*.66
  if row.own:canvas.draw_style_box(PAINT.box(Color(row.color,.22),Color(row.color,.9),8,1),Rect2(Vector2(rect.position.x+4,y),Vector2(rect.size.x-8,row_h-2)))
  var alpha:=1.0 if row.done else .62
  PAINT.text(canvas,Vector2(rect.position.x+14*s,base),PAINT.number(row.place),size_value,Color(PAINT.GOLD if row.place==1 else PAINT.PAPER,alpha),"display")
  canvas.draw_circle(Vector2(rect.position.x+40*s,y+row_h*.5),5*s,Color(row.color,alpha))
  var right:=rect.end.x-12*s;var points_w:=0.0
  if series and int(row.points)>=0:
   var points:="+"+PAINT.number(int(row.points));points_w=PAINT.width(points,size_value,"bold")+10*s
   PAINT.text(canvas,Vector2(right,base),points,size_value,PAINT.GOLD,"bold",0,HORIZONTAL_ALIGNMENT_RIGHT)
  var value_w:=PAINT.width(str(row.value),size_value,"bold")
  PAINT.text(canvas,Vector2(right-points_w,base),str(row.value),size_value,Color(PAINT.MINT if row.done else PAINT.MUTED,alpha),"bold",0,HORIZONTAL_ALIGNMENT_RIGHT)
  PAINT.text(canvas,Vector2(rect.position.x+52*s,base),PAINT.fit(str(row.name),size_value,rect.size.x-70*s-points_w-value_w,"bold"),size_value,Color(PAINT.PAPER,alpha),"bold")

# Left results panel; the right column stays free for the host's buttons.
static func panel_rect(full: Rect2) -> Rect2:
 var dp:=minf(1.3,minf(full.size.x/960.0,full.size.y/600.0));var margin:=24*dp
 return Rect2(Vector2(margin,margin),Vector2(full.size.x-margin*3-maxf(190*dp,full.size.x*RIGHT_COLUMN),full.size.y-margin*2))

static func recap(dash: Control,full: Rect2,model: Dictionary,age: float,calm: bool):
 dash.draw_rect(full,Color(.02,.06,.058,.88))
 var rect:=panel_rect(full);var dp:=clampf(minf(full.size.x/960.0,full.size.y/600.0),.8,1.3)
 dash.draw_style_box(PAINT.box(Color(PAINT.INK,.96),Color(PAINT.MINT,.55),20,2),rect)
 var x:=rect.position.x+26*dp
 var party: Node=dash.party
 var series: bool=model.series;var complete: bool=model.complete
 var racing: Dictionary=party.state.get("racing",{})
 var eyebrow: String="Greenville Cup final standings" if complete else (dash.model.race_label()+"  ·  " if series else "Practice  ·  ")+str(racing.get("name","Greenville"))
 PAINT.text(dash,Vector2(x,rect.position.y+32*dp),eyebrow,roundi(16*dp),PAINT.MINT,"bold")
 var headline: String=party.result_headline()
 PAINT.text(dash,Vector2(x,rect.position.y+72*dp),PAINT.fit(headline,roundi(34*dp),rect.size.x-52*dp,"display"),roundi(34*dp),PAINT.GOLD,"display")
 var podium:=Rect2(Vector2(x,rect.position.y+92*dp),Vector2(rect.size.x-52*dp,(150 if complete else 112)*dp))
 _podium(dash,podium,model,age,calm,dp,complete)
 var table_top:=podium.end.y+30*dp
 var footer_h:=58*dp
 _table(dash,Rect2(Vector2(x,table_top),Vector2(rect.size.x-52*dp,rect.end.y-footer_h-table_top)),model,age,calm,dp)
 _footer(dash,Rect2(Vector2(x,rect.end.y-footer_h),Vector2(rect.size.x-52*dp,footer_h-14*dp)),model,dp)

static func _podium(dash: Control,area: Rect2,model: Dictionary,age: float,calm: bool,dp: float,complete: bool):
 var ranking: Array=model.ranking;var party: Node=dash.party
 for slot in 3:
  var rank: int=PODIUM_ORDER[slot]
  if rank>=ranking.size():continue
  var id: String=ranking[rank]
  var t:=1.0 if calm else clampf((age-.12*(2-rank))/.55,0,1);var rise:=1.0-pow(1.0-t,3)
  var w:=area.size.x*.3;var cx:=area.position.x+area.size.x*(.17+slot*.33)
  var h:=(area.size.y-34*dp)*float(PODIUM_HEIGHTS[rank])*rise
  var block:=Rect2(Vector2(cx-w*.5,area.end.y-h),Vector2(w,h))
  var color: Color=dash._color(id)
  dash.draw_style_box(PAINT.box(Color(color,.3),Color(color,.95),10,2),block)
  if rise<.15:continue
  var place: int=model.rows[rank].place
  var big:=roundi(30*dp);var total:=PAINT.width(PAINT.number(place),big,"display")+big*.04+PAINT.width(PAINT.suffix(place),maxi(10,roundi(big*.38)),"display")
  PAINT.ordinal(dash,Vector2(cx-total*.5,block.position.y+36*dp),place,big,PAINT.GOLD if place==1 else PAINT.PAPER)
  PAINT.text(dash,Vector2(cx,block.position.y-10*dp),PAINT.fit(dash._name(id),roundi(16*dp),w,"bold"),roundi(16*dp),color,"bold",4,HORIZONTAL_ALIGNMENT_CENTER)
  if complete and place==1:_crown(dash,Vector2(cx,block.position.y-36*dp),14*dp)

static func _crown(dash: Control,at: Vector2,r: float):
 dash.draw_colored_polygon(PackedVector2Array([at+Vector2(-r,r*.5),at+Vector2(-r,-r*.3),at+Vector2(-r*.5,r*.1),at+Vector2(0,-r*.6),at+Vector2(r*.5,r*.1),at+Vector2(r,-r*.3),at+Vector2(r,r*.5)]),PAINT.GOLD)

static func _table(dash: Control,area: Rect2,model: Dictionary,age: float,calm: bool,dp: float):
 var columns: Array=model.columns;var party: Node=dash.party
 var head:=roundi(14*dp)
 PAINT.text(dash,Vector2(area.position.x,area.position.y),"Racer",head,PAINT.MUTED,"bold")
 for column: Array in columns:PAINT.text(dash,Vector2(area.position.x+area.size.x*float(column[0]),area.position.y),str(column[1]).capitalize() if str(column[1]).length()>2 else str(column[1]),head,PAINT.MUTED,"bold")
 var rows: Array=model.rows
 var row_h:=minf(40*dp,(area.size.y-12*dp)/maxi(1,rows.size()));var font:=maxi(13,roundi(minf(17*dp,row_h*.5)))
 var best_total:=1
 for row: Dictionary in rows:best_total=maxi(best_total,int(str(row["values"].back())) if str(row["values"].back()).is_valid_int() else 1)
 for i in rows.size():
  var row: Dictionary=rows[i];var id: String=row.id
  var t:=1.0 if calm else clampf((age-.25-i*.07)/.35,0,1)
  var y:=area.position.y+10*dp+i*row_h
  var band:=Rect2(Vector2(area.position.x-10*dp+(1-t)*24*dp,y),Vector2(area.size.x+20*dp,row_h-4*dp))
  var local: bool=id in dash._local_ids()
  dash.draw_style_box(PAINT.box(Color(dash._color(id),.2*t) if local else Color(.25,.43,.38,.18*t),Color(dash._color(id),.8*t) if local else Color(0,0,0,0),8,1 if local else 0),band)
  var base:=y+row_h*.62
  PAINT.text(dash,Vector2(band.position.x+12*dp,base),PAINT.number(int(row.place)),font,Color(PAINT.GOLD if int(row.place)==1 else PAINT.PAPER,t),"display")
  dash.draw_circle(Vector2(band.position.x+42*dp,y+row_h*.45),5*dp,Color(dash._color(id),t))
  var first_column:=area.position.x+area.size.x*float(columns[0][0])
  PAINT.text(dash,Vector2(band.position.x+54*dp,base),PAINT.fit(dash._name(id),font,first_column-band.position.x-62*dp,"bold"),font,Color(PAINT.PAPER,t),"bold")
  var values: Array=row["values"]
  for c in columns.size():
   var value:=str(values[c]);var last:=c==columns.size()-1
   var cx:=area.position.x+area.size.x*float(columns[c][0])
   var tone: Color=PAINT.GOLD if value.begins_with("+") or (last and model.series) else PAINT.PAPER
   PAINT.text(dash,Vector2(cx,base),value,font,Color(tone,t),"bold")
   if last and model.series and value.is_valid_int():
    var bar_x:=cx+PAINT.width(value,font,"bold")+8*dp;var bar_w:=area.end.x-bar_x
    if bar_w>24*dp:PAINT.bar(dash,Rect2(Vector2(bar_x,y+row_h*.36),Vector2(bar_w,6*dp)),float(int(value))/best_total*t,Color(dash._color(id),.9))

static func _footer(dash: Control,area: Rect2,model: Dictionary,dp: float):
 var party: Node=dash.party;var size_value:=roundi(14*dp)
 if model.series:
  PAINT.text(dash,Vector2(area.position.x,area.position.y+16*dp),"Points by place",size_value,PAINT.MUTED,"bold")
  var x:=area.position.x+PAINT.width("Points by place",size_value,"bold")+14*dp
  for i in POINT_PLACES:
   var label:=PAINT.number(i+1)+PAINT.suffix(i+1)+" "+PAINT.number(SERIES.series_points(i,POINT_PLACES))
   var w:=PAINT.width(label,size_value-1,"bold")+16*dp
   dash.draw_style_box(PAINT.box(Color(PAINT.INK_SOFT,1),Color(PAINT.GOLD,.4),9,1),Rect2(Vector2(x,area.position.y),Vector2(w,22*dp)))
   PAINT.text(dash,Vector2(x+8*dp,area.position.y+16*dp),label,size_value-1,PAINT.PAPER,"bold");x+=w+6*dp
 var next:=""
 if model.complete:next="Champions crowned · start a new Cup from the menu"
 elif model.series:next="Next: "+str(preload("res://party/racing_routes.gd").TITLES.get(party.state.get("scheduled_course","unity"),"Greenville"))+" in "+PAINT.number(ceili(float(party.state.get("next_in",0))))+"s"
 elif party.state.config.get("format","")!="practice":next="Race again in "+PAINT.number(ceili(float(party.state.get("next_in",0))))+"s"
 PAINT.text(dash,Vector2(area.position.x,area.end.y),next,roundi(16*dp),PAINT.PAPER,"bold")
