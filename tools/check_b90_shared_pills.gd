extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 var original: Node=main.coop
 var actual: Node=load("res://coop/coop.gd").new();actual.main=main;main.add_child(actual);actual.set_process(false);actual.set_physics_process(false)
 actual.members=original.members.duplicate();actual._party_view=1
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"}]
 for kind in ["greenville_race","soccer"]:
  check(party.start_round(kind,"unity",{"format":"practice","arena_camera":"shared","participants":crew}),kind+" starts")
  freeze();party.state.phase="playing";actual._party_view=1
  actual._tick_pills()
  check(is_instance_valid(actual._pill_layer) and actual._pill_layer.visible==(kind!="greenville_race"),kind+" shared legacy status visibility respects the mode's HUD owner")
  party.stop_round()
 actual.members.clear();main.coop=original;actual.main=null;actual.free()
 await clear();quit(int(failures>0))
