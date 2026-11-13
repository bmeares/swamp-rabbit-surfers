extends "res://../tools/check_b81_party_ui.gd"
class LocalView extends Node:
 var rider: Node3D
 var coop=null
 func local_riders() -> Array:return [rider]
class Guest extends Node3D:
 var main: Node
 var panel=null
 var state: Dictionary={}
 var people: Dictionary={}
 func _authority() -> bool:return false
 func _riders() -> Dictionary:return people
 func _id(rider: Node3D) -> String:return "local%d" % int(rider.coop_index) if int(rider.coop_index)>0 else str(rider.name)
var output:=""
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("RADAR99 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func still(label: String):
 if output=="":return
 await frames(5);await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"))
func run():
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--out="):output=argument.trim_prefix("--out=")
 if output!="":DirAccess.make_dir_recursive_absolute(output);root.size=Vector2i(1280,800)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("manhunt","downtown",{"format":"practice","arena_camera":"shared","participants":crew}),"Downtown Chase starts with its radar installed")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var radar: Control=party._hud.get_node_or_null("ChaseRadar")
 check(radar!=null and not radar._roads.is_empty() and not radar._grid.is_empty(),"radar indexes the actual downtown street network")
 var people: Dictionary=party._riders();var ids: Array=party.state.roster.keys()
 for i in ids.size():people[ids[i]].position=Vector3(60+i*4,0,-495)
 party.state.playground.headstart=0
 radar._process(.11)
 var group: Array=radar.views();var group_model: Dictionary=radar.snapshot(group[0])
 check(group.size()==1 and group[0].shared and group_model.blips.size()==4,"shared screen gets one readable radar showing the whole local crew")
 check(group_model.blips.any(func(blip):return blip.searcher and blip.color==radar.SEARCHER) and group_model.blips.any(func(blip):return not blip.searcher and blip.color==radar.HIDER),"searchers and hiders have distinct consistent radar colours")
 party._hud_text();await still("shared-radar")
 main.coop.shared=false;party.set_camera_view("split");radar._process(.11)
 var split: Array=radar.views()
 check(split.size()==4 and split.map(func(view):return view.id)==ids,"every local split-screen hider and searcher gets their own radar focus")
 var own_model: Dictionary=radar.snapshot(split[1])
 check(own_model.blips.any(func(blip):return blip.self and blip.id==ids[1]) and own_model.blips.size()==4,"individual radar identifies self and nearby players from either role")
 party._hud_text();await still("split-four-radars")
 var helper: Node=load("res://coop/coop.gd").new();var layout_ok:=true
 for size in [Vector2(1280,800),Vector2(1920,1080),Vector2(800,1280)]:
  for count in range(2,13):
   for area: Rect2 in helper._rects(count,size):layout_ok=layout_ok and area.encloses(radar.layout(area))
 check(layout_ok,"radar fits every 2–12 player split in landscape and portrait")
 helper.free()
 var old: Vector3=people[ids[3]].position;people[ids[3]].position=people[ids[0]].position+Vector3(100,0,0)
 check(radar.snapshot(split[0]).blips.size()==3,"individual radar range is bounded to 100 feet")
 people[ids[3]].position=old
 var state: Dictionary=party.state.playground
 state.pings=[[60,0,-490],[300,0,-495]];state.ping_until=float(party.state.elapsed)+2
 var ping_model: Dictionary=radar.snapshot(split[0])
 check(ping_model.pings.size()==2 and ping_model.pings.all(func(offset):return offset.length()<=radar.RANGE_M),"current searcher pings appear as bounded direction blips")
 state.ping_until=float(party.state.elapsed)-1
 check(radar.snapshot(split[0]).pings.is_empty(),"expired pings disappear from radar")
 var local:=LocalView.new();local.rider=people[ids[1]];root.add_child(local)
 var guest:=Guest.new();guest.main=local;guest.state=party.state.duplicate(true);guest.people=people;root.add_child(guest)
 var remote: Control=load("res://party/chase_radar.gd").new();remote.party=guest;guest.add_child(remote)
 var before: Dictionary=guest.state.duplicate(true)
 remote._process(.11)
 check(remote.visible and remote._frame.size()==1 and remote._frame[0].view.id==ids[1] and guest.state==before,"a non-authoritative online hider renders radar from snapshots without changing game state")
 radar.hide();await still("online-hider-radar")
 local.rider=people[ids[0]];remote._process(.11)
 check(remote._frame[0].blips.any(func(blip):return blip.self and blip.searcher),"online searcher radar identifies its own role and the hiders")
 await still("online-searcher-radar")
 guest.state.phase="results";remote._process(.11)
 check(not remote.visible,"radar leaves results and menus clear")
 guest.state.phase="playing";guest.state.kind="soccer";remote._process(.11)
 check(not remote.visible,"radar cannot leak into another event")
 remote.free();guest.free();local.free()
 await clear()
 print("RADAR99 RESULT checks=",checks," failures=",failures);quit(0 if failures==0 else 1)
