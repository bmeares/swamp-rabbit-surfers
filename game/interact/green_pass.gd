extends RefCounted
## A Day on the Green. The journal and the real doors share one set of
## addresses. The library stop is the book return next to the entrance.
const ID := "a_day_on_the_green"
const SITE = preload("res://world/heritage_green.gd")
const THEATRE := "greenville_theatre"
const LIBRARY := "hughes_main_library"
const FRAME := {"kind":"frame","id":"heritage_green","name":"Garden Ticket",
	"border":"#733C31","rule":"#F3C467","ink":"#FFF3D8"}
const STOPS := {
	"hughes_main_library":["Hughes Main Library","Return a book","Slip a book into the return beside the round library entrance.", "A bookmark falls out. Someone sketched a tiny rabbit in the margin."],
	"upcountry_history_museum":["Upcountry History Museum","Visit the history museum","Find the red brick clock tower across the lawn.","An old street map shows a railway where you rode this morning."],
	"sigal_music_museum":["Sigal Music Museum","Visit the music museum","Look for the red sign on the Buncombe Street side.","One bright harpsichord note follows you back outside."],
	"greenville_theatre":["Greenville Theatre","Pick up a playbill","Walk between the white columns to the green ticket doors.","A folded playbill, still warm from the printer."],
	"greenville_county_museum_of_art":["County Museum of Art","Visit the art museum","Go up the steps beside the three tall paintings.","A watercolor of the river catches the afternoon light."],
	"childrens_museum_upstate":["Children’s Museum","Visit the children’s museum","Follow the checkered wall to the steps on the College Street side.","A paper pinwheel turns in the breeze as you open the door."],
}

static func target(main:Node,id:String)->Vector3:
	if id==THEATRE: return SITE.frame()*Vector3(0.,.55,31.78)
	return main.anchor(id,"book_return" if id==LIBRARY else "entrance",Vector3.INF)

static func nearest(main:Node,pos:Vector3)->String:
	if not SITE.BOUNDS.has_point(Vector2(pos.x,pos.z)):return ""
	for id in STOPS:
		if target(main,id).distance_squared_to(pos)<9.:return id
	return ""

static func stamp(stops:Node,key:String,found:Dictionary,done:bool):
	var ex:Node=stops.ex
	if done:
		var frames:Array=ex.journal().frames
		if FRAME.id not in frames: frames.append(FRAME.id)
		ex.spots.suggested_frame=FRAME.id
		ex.show_toast("Six stamps collected","A Day on the Green","Your Garden Ticket frame is ready in the camera.",5.8)
	else:
		ex.show_toast("A Day on the Green   %d / 6"%found.size(),STOPS[key][0],STOPS[key][3],4.6)
	if ex.toast.visible: ex.toast.show_stamps(found,key)
	var audio:=stops.get_node_or_null("/root/Audio")
	if audio: audio.play_event("park_discovered",null,-7. if done else -12.)
