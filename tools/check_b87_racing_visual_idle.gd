extends "res://../tools/check_b87_racing_progress.gd"
const VENUE=preload("res://party/racing_venue.gd")

func check(value: bool,label: String):
 checks+=1;print("RACE87_VISUAL_IDLE ","PASS " if value else "FAIL ",label)
 if not value:failures+=1

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 reset()
 var venue:=VENUE.new();venue.game=game;owner.main.add_child(venue);venue.build();game._venue=venue
 venue.sync_visuals()
 check(not venue._sparks.visible and venue._spark_rows.all(func(row):return row.is_empty()),"idle spark pool stays hidden without changing bounded storage")
 owner.state.roster["1"].shield=3.0;owner.state.roster["1"].boost=0.0
 owner.actors["1"].position=Vector3(3,2,4)
 venue.sync_visuals()
 # Since 2.56.0 the start / return protection is quiet: the world bubble shows only for an activated bubble item
 # (racing_venue.bubble_visible: shield and race.bubble_until).
 check(not venue._effects[0].get_node("Shield").visible,"passive start / return protection draws no world bubble")
 owner.state.roster["1"].boost=1.0
 var race_row: Dictionary=owner.state.roster["1"].get_or_add("race",{})
 race_row.bubble_until=float(owner.state.get("elapsed",0))+3.0
 owner.state.racing.shots=[{"at":Vector3(2,3,4),"forward":Vector3.FORWARD,"age":.1}]
 venue.sync_visuals()
 check(venue._effects[0].get_node("Shield").visible and venue._effects[0].get_node("Tailwind").visible and venue._effects[0].global_position==owner.actors["1"].global_position,"idle spark return still updates shield, boost and rider transforms")
 check(venue._shots[0].visible and venue._shots[0].position==Vector3(2,3,4),"idle spark return still updates traveling projectiles")
 owner.state.roster["1"].shield=0.0;owner.state.roster["1"].boost=0.0;owner.state.racing.shots=[]
 venue.sync_visuals()
 check(not venue._effects[0].get_node("Shield").visible and not venue._effects[0].get_node("Tailwind").visible and not venue._shots[0].visible,"idle updates also clear expired held effects and projectiles")
 owner.state.elapsed=10.0;game._event("tag","2",owner.actors["2"].position,.8,"1");venue.sync_visuals()
 var first_seq: int=owner.state.racing.event_seq
 check(venue._sparks.visible and venue._spark_rows[first_seq%8].time==10.0,"a new tag event reactivates the existing spark pool")
 owner.state.elapsed=10.25;venue.sync_visuals()
 check(venue._sparks.visible and venue._spark_rows[first_seq%8].time==10.0,"a repeated snapshot advances the burst without replaying it")
 owner.state.elapsed=10.56;venue.sync_visuals()
 check(not venue._sparks.visible,"the completed burst hides the pool after its authored lifetime")
 owner.state.elapsed=10.6;game._event("guard","2",Vector3(4,1,5),.8,"1");venue.sync_visuals()
 var second_seq: int=owner.state.racing.event_seq
 check(venue._sparks.visible and venue._spark_rows[second_seq%8].time==10.6 and venue._spark_rows[second_seq%8].color==Color("89d7f2"),"a later shield block reactivates sparks with the correct color and location")
 owner.state.elapsed=11.2;venue.sync_visuals()
 check(not venue._sparks.visible and venue._sparks.multimesh.instance_count==48 and venue._spark_rows.size()==8,"repeated expiry preserves the fixed 48-piece pool without allocations")
 game._venue=null;owner.main.free();game=null;await process_frame
 print("RACE87_VISUAL_IDLE_RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
