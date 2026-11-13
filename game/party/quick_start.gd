extends RefCounted
# Build a fresh local session from remembered preferences. Live controller seats
# supply identities; saved or remote IDs can never create an unattended human.
const SEATS=preload("res://coop/seat_limits.gd")
const SETTINGS=preload("res://party/session_config.gd")
const PROFILES=preload("res://party/profiles.gd")

static func selection(human_ids: Array, saved: Dictionary={}, profiles: Dictionary={}) -> Dictionary:
 var remembered: Dictionary=SETTINGS.read_saved() if saved.is_empty() else saved
 var looks: Dictionary=PROFILES.read_saved() if profiles.is_empty() else profiles
 var config: Dictionary=remembered.get("config",{"format":"cup"}).duplicate(true)
 config.warmup=false
 var crew: Array=SETTINGS.clean_crew(remembered.get("crew",[]))
 var people: Array=crew.filter(func(row):return row.type=="human")
 var cpus: Array=crew.filter(func(row):return row.type=="bot")
 var cards: Array=[]
 var ids: Array=[]
 for id in human_ids:
  if SEATS.local_id(str(id)) and str(id) not in ids:ids.append(str(id))
 if ids.is_empty():ids.append("1")
 for index in ids.size():
  var id: String=ids[index]
  var profile: Dictionary=looks.get(id,{})
  var prefs: Dictionary=people[index] if index<people.size() else {}
  cards.append({"type":"human","id":id,"name":PROFILES.clean(profile.get("name",""),"Player %d" % (index+1)),"appearance":profile.get("appearance",{}),"vehicle":profile.get("vehicle",prefs.get("vehicle","bike")),"build":profile.get("build",prefs.get("build","balanced"))})
 # Solo always has someone to play with. Connected friends replace spare CPUs.
 var cpu_count:=mini(SEATS.MAX_PLAYERS-cards.size(),maxi(1 if cards.size()==1 else 0,cpus.size()))
 for index in cpu_count:
  var seat:=cards.size()+1
  var id: String="bot%d" % seat
  var profile: Dictionary=looks.get(id,{})
  var prefs: Dictionary=cpus[index] if index<cpus.size() else {}
  cards.append({"type":"bot","id":id,"name":PROFILES.clean(profile.get("name",""),preload("res://party/party_bots.gd").NAMES[seat-1]),"appearance":profile.get("appearance",{}),"vehicle":prefs.get("vehicle","bike"),"build":prefs.get("build","balanced"),"difficulty":prefs.get("difficulty","normal")})
 config.participants=cards
 return {"kind":remembered.get("kind","soccer"),"course":remembered.get("course","unity"),"config":config}
