extends SceneTree
# Exercise real range handovers and viewport ownership without loading a city.
class Host extends Node3D:
 var env: Node
 var coop: Node
 var party_session:=true
 var begin_pending:=false
 var travel_pending:=false
 var people: Array=[1,2,3,4]
 func local_riders() -> Array:return people
 func me() -> Node:return null
class EnvironmentFixture extends Node:
 var quality:="Ultra"
 var render_resolution:="Auto"
class WorldFixture extends Node3D:
 var far_field: Node
class SharedFixture extends Node:
 var shared:=false
 func effective_shared() -> bool:return shared
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1
 if not ok:failures+=1
 print("B89_RENDER ","PASS " if ok else "FAIL ",label)
func tree_mesh(label: String,begin: float,end: float) -> MultiMeshInstance3D:
 var node:=MultiMeshInstance3D.new();node.name=label
 node.visibility_range_begin=begin;node.visibility_range_end=end
 node.visibility_range_begin_margin=8;node.visibility_range_end_margin=20
 return node
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Host.new();root.add_child(host)
 host.env=EnvironmentFixture.new();host.add_child(host.env)
 host.coop=SharedFixture.new();host.add_child(host.coop)
 var world:=WorldFixture.new();world.name="World";host.add_child(world)
 var full:=tree_mesh("nature_red_maple_medium_1_2",0,88);world.add_child(full)
 var middle:=tree_mesh("nature_red_maple_mid_1_2",72,202);world.add_child(middle)
 var cards:=tree_mesh("nature_red_maple_card_1_2",178,322);world.add_child(cards)
 var far_cards:=tree_mesh("nature_red_maple_far_card_1_2",242,880);world.add_child(far_cards)
 var combined:=tree_mesh("nature_far_all_1_2",780,1290);combined.set_meta("tree_begin",780);world.add_child(combined)
 var prop:=tree_mesh("props_bench_1_2",0,250);world.add_child(prop)
 var policy: Node=load("res://world/party_render_policy.gd").new();host.env.add_child(policy)
 policy.refresh()
 check(policy.enabled and full.visibility_range_end==44,"Auto four views reduces only visual tree LOD distance")
 check(middle.visibility_range_begin<full.visibility_range_end and cards.visibility_range_begin<middle.visibility_range_end and far_cards.visibility_range_begin<cards.visibility_range_end,"all neighbouring tree LODs still overlap")
 check(far_cards.visibility_range_end-combined.visibility_range_begin==100,"combined tile cards retain the full100m unequal-cell overlap")
 check(combined.get_meta("tree_begin")==320 and combined.visibility_range_end==1290,"combined trees retain the original horizon")
 check(prop.visibility_range_end==250,"props and gameplay geometry are untouched")
 var streamed:=tree_mesh("nature_red_maple_mid_2_2",72,202);world.add_child(streamed)
 check(streamed.visibility_range_end==101,"new streamed tree batches inherit the active policy")
 host.env.render_resolution="Native";policy.refresh()
 check(not policy.enabled and full.visibility_range_end==88 and streamed.visibility_range_end==202 and combined.get_meta("tree_begin")==780,"explicit Native restores authored ranges and handover metadata")
 host.env.render_resolution="Auto";host.coop.shared=true;policy.refresh()
 check(not policy.enabled,"shared camera preserves single-view detail")
 host.coop.shared=false;host.people.resize(2);policy.refresh()
 check(not policy.enabled,"two views preserve authored tree detail")
 host.people=[1,2,3,4];host.party_session=false;policy.refresh()
 check(not policy.enabled,"Story never acquires Party tree policy")
 host.party_session=true;policy.refresh();host.env.quality="Low";policy.refresh()
 check(not policy.enabled and full.visibility_range_end==88,"low quality keeps its own authored LOD tier")
 host.queue_free();await process_frame
 var fixture:=GDScript.new()
 fixture.source_code="""extends "res://coop/coop.gd"
var menu_open:=false
func _ready():pass
func _process(_dt):pass
func _physics_process(_dt):pass
func _want_full() -> bool:return menu_open
func riders() -> Array:return [1,2]
func _layout():pass
"""
 check(fixture.reload()==OK,"real co-op render fixture compiles")
 var view_host:=Host.new();root.add_child(view_host)
 var coop: Node=fixture.new();coop.main=view_host;view_host.add_child(coop)
 coop._ensure_layer()
 var view: Dictionary=coop._new_view(2);coop.members.append({"view":view,"index":2})
 check(view.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"new hidden viewport never renders")
 coop._set_split(true)
 check(root.disable_3d and view.vp.render_target_update_mode==SubViewport.UPDATE_ALWAYS and coop._p1.vp.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"split views draw and root world is disabled")
 coop.set_party_replay(true);coop._set_split(true)
 check(root.disable_3d and not coop._split and view.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED and coop._p1.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"replay exclusively owns3D even after ordinary split recheck")
 coop.set_party_replay(false)
 check(coop._split and root.disable_3d and view.vp.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"replay release restores current split views")
 coop.set_party_replay(true);coop.menu_open=true;coop.set_party_replay(false)
 check(not coop._split and not root.disable_3d and view.vp.render_target_update_mode==SubViewport.UPDATE_DISABLED,"replay ending into menu restores one world view only")
 coop.menu_open=false;coop.set_party_replay(true);view_host.begin_pending=true;coop.menu_open=true;coop.set_party_replay(false)
 check(root.disable_3d and not coop._split,"replay cancellation preserves a newer loading cover")
 view_host.begin_pending=false
 root.disable_3d=false
 coop.set_party_replay(true)
 var borrowed:=SubViewport.new();view_host.add_child(borrowed)
 borrowed.render_target_update_mode=SubViewport.UPDATE_DISABLED
 coop._party_view=1
 coop._party_update_modes[weakref(borrowed)]=SubViewport.UPDATE_ALWAYS
 coop.members.clear()
 view_host.remove_child(coop)
 check(borrowed.render_target_update_mode==SubViewport.UPDATE_ALWAYS and not root.disable_3d and coop._party_update_modes.is_empty(),"scene exit releases viewport and root3D leases")
 coop.set_party_view(-1);coop.set_party_replay(false)
 check(coop._party_view==-1 and not coop._party_replay,"late arena/replay teardown stores state without accessing a detached tree")
 coop.free()
 # Avoid unrelated teardown APIs in this minimal Host.
 view_host.queue_free();await process_frame
 print("B89_RENDER_RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
