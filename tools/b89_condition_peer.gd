extends RefCounted
# Production WebSocket MultiplayerPeer against a private localhost relay.
static func open(tree: SceneTree,role: String,work: String) -> MultiplayerPeer:
 var peer:=preload("res://net/relay_peer.gd").new(OS.get_environment("SRS_CONDITION_RELAY_URL"),"b89-condition-fixture")
 var room_file:=work+"/relay-room"
 if role=="host":
  peer.room_ready.connect(func(code: String):FileAccess.open(room_file,FileAccess.WRITE).store_string(code))
  tree.check(peer.start_host()==OK,"production WebSocket room connection opens")
 else:
  var end:=Time.get_ticks_msec()+10000
  while not FileAccess.file_exists(room_file) and Time.get_ticks_msec()<end:await tree.process_frame
  tree.check(FileAccess.file_exists(room_file),"private relay host publishes an actual room code")
  var code:=FileAccess.get_file_as_string(room_file)
  tree.check(peer.start_join(code)==OK,"production WebSocket guest joins the private room")
 return peer
