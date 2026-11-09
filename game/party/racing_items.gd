extends RefCounted
# Host-selected Cup supplies. Jetpack is a rare chance for a genuine trailer,
# with a per-race cap; reversing far behind earned progress cannot qualify.
const NAMES:={"tailwind":"Tailwind","bubble":"Bubble guard","confetti":"Trail Popper","snack":"Picnic snack","jetpack":"Jetpack"}
const JET_SECONDS:=4.0
const JET_DISTANCE:=112.0
const JET_COOLDOWN:=22.0

static func active(row: Dictionary,elapsed: float) -> bool:
 return float(row.get("finish",-1))<0 and float(row.get("race",{}).get("jetpack_until",0))>elapsed

static func leader_gap(roster: Dictionary,id: String) -> float:
 var own:=float(roster.get(id,{}).get("race",{}).get("progress",0));var leading:=own
 for row: Dictionary in roster.values():leading=maxf(leading,float(row.get("race",{}).get("progress",0)))
 return maxf(0,leading-own)

static func eligible(roster: Dictionary,id: String,length: float,elapsed: float) -> bool:
 if roster.size()<3 or not roster.has(id):return false
 var row: Dictionary=roster[id];var race: Dictionary=row.get("race",{})
 var progress:=float(race.get("progress",0));var behind:=0
 for other: Dictionary in roster.values():
  if float(other.get("race",{}).get("progress",0))>progress+1:behind+=1
 return float(row.get("finish",-1))<0 and bool(race.get("tracked",false)) and not bool(race.get("pending",false)) and behind>=ceili(float(roster.size())*.5) and progress>45 and length*2-progress>130 and leader_gap(roster,id)>=35 and progress>=float(race.get("furthest",progress))-8 and elapsed>=float(race.get("jetpack_ready",0)) and int(race.get("jetpacks_used",0))<2

static func pool(roster: Dictionary,id: String,length: float,elapsed: float) -> Array:
 var choices: Array=["tailwind","bubble","confetti","snack","bubble","tailwind","confetti","snack"]
 if leader_gap(roster,id)>22:choices=["tailwind","tailwind","confetti","snack","bubble","tailwind","confetti","snack"]
 if eligible(roster,id,length,elapsed):choices.append("jetpack")
 return choices

static func choose(roster: Dictionary,id: String,length: float,elapsed: float,sequence: int) -> String:
 var choices:=pool(roster,id,length,elapsed)
 return str(choices[posmod(sequence+posmod(id.hash(),choices.size()),choices.size())])
