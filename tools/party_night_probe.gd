extends RefCounted
# Shared by check_b93_party_night.gd and check_b93_party_night_net.gd: what a rider and the Party
# state may legitimately carry while one kind runs. Anything else is a leak from an earlier event.
const KINDS=preload("res://party/game_kinds.gd")
# Generic rider helpers every game shares (physical ragdoll, dive/bonk poses, kick pose).
const SHARED_NODES:=["PartyBodyPhysics","PartyBonkPose","PartyDivePose","PartyMuscleTargets","PartyRagdollContacts","PartyKickPose"]
# Rider metas owned by one game: a live flag from another game is a leak.
const KIND_METAS:={"shootout":["foam_saved_pitch"],"duck_derby":["duck_derby_game","duck_derby_faced","duck_derby_thrown","duck_steer_flip","duck_cam","duck_body"],"greenville_race":["party_race_game"],"baseball":["launch_round"]}
# party_stats flags owned by one game.
const KIND_STATS:={"platform_climb":["bounce","bounce_bump","bounce_steer_accel"],"duck_derby":["duck_derby"],"greenville_race":["racing","race_vehicle","hop_scale","sprint_mult","wall_ride","flight_float"]}

static func signature(rider: Node) -> Dictionary:
 var nodes: Array=[];var metas: Array=[]
 for child in rider.get_children():
  if str(child.name).begins_with("Party") and not child.is_queued_for_deletion(): nodes.append(str(child.name))
 for key in rider.get_meta_list(): metas.append(str(key))
 nodes.sort();metas.sort()
 var visual: Variant=rider.get("visual")
 return {"nodes":nodes,"metas":metas,"layer":int(rider.collision_layer),"mask":int(rider.collision_mask),"visible":rider.visible,"visual_metas":Array(visual.get_meta_list()).map(func(key):return str(key)) if visual is Node3D else [],"mode":str(rider.mode),"allowed":rider.allowed.duplicate(),"hops":int(rider.air_hops_max),"locked":bool(rider.party_locked),"stats":rider.party_stats.keys(),"scale":rider.scale}

## Rider and state carry-over while `kind` runs. `original` maps id -> signature taken before Party started
## (collision layers are compared against it); `local_only` checks only riders this peer owns.
static func leaks(party: Node,kind: String,original: Dictionary={},local_only:=false) -> Array:
 var found: Array=[]
 var riders: Dictionary=party._riders()
 var own_nodes: Array=KINDS.of(kind).rider_nodes
 for id in party.state.roster:
  var rider: Node=riders.get(id)
  if not is_instance_valid(rider): found.append([id,"missing rider"]);continue
  if local_only and not rider.is_multiplayer_authority(): continue
  var sig:=signature(rider)
  for node_name: String in sig.nodes:
   if node_name not in SHARED_NODES and node_name not in own_nodes: found.append([id,"node",node_name])
  for other: String in KIND_METAS:
   if other==kind: continue
   for key: String in KIND_METAS[other]:
    if key in sig.metas: found.append([id,"meta",key])
  for other: String in KIND_STATS:
   if other==kind: continue
   for key: String in KIND_STATS[other]:
    if key in sig.stats and key not in KIND_STATS.get(kind,[]): found.append([id,"party_stats",key])
  if not sig.visible: found.append([id,"rider hidden"])
  # The physical ragdoll legitimately hides the animated visual while it draws its jointed copy;
  # only the Derby's own hide marker is a carry-over.
  if "duck_derby_hidden" in sig.visual_metas and kind!="duck_derby": found.append([id,"visual meta","duck_derby_hidden"])
  if sig.layer==0: found.append([id,"collision layer 0"])
  # Foam Tag adds its deck layer to the mask; the Cup moves racers onto the leased track's own layer.
  if original.has(id) and kind not in ["shootout","greenville_race"] and sig.mask!=int(original[id].mask): found.append([id,"collision mask",sig.mask,original[id].mask])
  if original.has(id) and kind!="greenville_race" and sig.layer!=int(original[id].layer): found.append([id,"collision layer",sig.layer,original[id].layer])
  if rider.get_meta("party_waiting",false): found.append([id,"still waiting/spectating"])
  if bool(party.state.roster[id].get("eliminated",false)): found.append([id,"eliminated at event start"])
  if float(party.state.roster[id].get("finish",-1))>=0: found.append([id,"finished at event start"])
  if rider.is_multiplayer_authority() and float(rider.knock_t)>0: found.append([id,"knocked at event start",rider.knock_t])
  if (rider.scale-Vector3.ONE).length()>.01: found.append([id,"scale",rider.scale])
 for other: String in KINDS.kinds():
  var key: String=str(KINDS.of(other).state)
  if key!="" and key!=str(KINDS.of(kind).state) and party.state.has(key): found.append(["state",key])
 var worlds: Array=party.get_children().filter(func(node):return str(node.name).begins_with("PartyCourse") and not node.is_queued_for_deletion())
 if worlds.size()!=1: found.append(["worlds",worlds.size()])
 var pools: Array=party.find_children("ComicFX*","",true,false).filter(func(node):return not node.is_queued_for_deletion())
 if pools.size()>1: found.append(["comic_fx pools",pools.size()])
 return found

## After Return: every seat is as it was before Party (nodes, layers, movement mode, hops, flags, metas).
static func unrestored(party: Node,riders: Array,original: Dictionary) -> Array:
 var bad: Array=[]
 for rider in riders:
  if not is_instance_valid(rider): continue
  var id: String=party._id(rider)
  if not original.has(id): continue
  var now:=signature(rider)
  for key in ["nodes","layer","mask","visible","mode","allowed","hops"]:
   if now[key]!=original[id][key]: bad.append([id,key,now[key],original[id][key]])
  if not rider.party_stats.is_empty() or rider.party_locked: bad.append([id,"party flags",rider.party_stats,rider.party_locked])
  for key: String in now.metas:
   # Not Party state: the first-person visual's label owners and the Audio autoload's fall-sound debounce stamp.
   if key not in original[id].metas and key not in ["party_label_owners","fall_sound_at"]: bad.append([id,"meta",key])
 return bad
