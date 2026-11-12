extends "res://party/competition.gd"
# Staged-human Party used by check_party.gd and its extenders (split out in b93, see check_party.gd).
# These lifecycle assertions use only their explicitly staged human riders.
# NPC behavior has dedicated checks; normal Party still fills empty seats.
func start_round(kind: String, course := "falls", config := {}, continuing := false) -> bool:
 var options: Dictionary=config.duplicate(true)
 if not options.has("participants"):
  options.participants=[]
  for id in _human_riders():
   var tuning: Dictionary=loadouts.get(id,normalized_config(options))
   options.participants.append({"type":"human","id":id,"vehicle":tuning.vehicle,"build":tuning.build})
  while options.participants.size()<6: options.participants.append({"type":"open"})
 return super.start_round(kind,course,options,continuing)
