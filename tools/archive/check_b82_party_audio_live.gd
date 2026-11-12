extends "res://../tools/check_b81_party_ui.gd"
# ARCHIVED b93: live companion of check_b82_party_audio.gd (archived b93): benchmarks the legacy cue payload (Trail Sprint route, ring / pickup cues) through that script; see check_party_audio, check_b93_party_audio
# Paired before/after observer measurements on actual six-player module state.
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 var old=load("res://../build/b82-qa/party-audio/audio-before.gd").new()
 var current=load("res://party/audio.gd").new()
 var benchmark: Script=load("res://../tools/check_b82_party_audio.gd")
 var report: Array=[]
 for kind in ["soccer","baseball"]: # b93: trail_sprint is unreachable (dropped from this loop)
  check(party.start_round(kind,"unity",{"format":"practice","participants":crew}),"actual audio state starts "+kind)
  freeze();party.state.phase="playing";party._prepare();await frames(3)
  var ids: Array=party.state.roster.keys()
  var before: Dictionary=benchmark.timed(old,party.state,ids)
  var after: Dictionary=benchmark.timed(current,party.state,ids)
  report.append({"kind":kind,"before":before,"after":after})
  print("PARTY_AUDIO82_LIVE ",JSON.stringify(report.back()))
  check(float(after.mean_us)<float(before.mean_us) and int(after.history_bytes)<int(before.history_bytes)/2,"actual "+kind+" observer CPU and history shrink")
  party.stop_round();await frames(3)
 old.free();current.free();await clear()
 FileAccess.open(ProjectSettings.globalize_path("res://../build/checks/b82-party-audio-live.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("PARTY_AUDIO82_LIVE_RESULT checks=",checks," failures=",failures);quit(failures)
