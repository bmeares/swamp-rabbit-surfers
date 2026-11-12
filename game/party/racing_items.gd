extends RefCounted
# Host-selected Cup supplies. Speed now comes from power stacks and the sprint
# meter, so crates hold only the three that still matter at those speeds: the
# Trail Popper (knocks a power stack loose), the Bubble (blocks it) and, for a
# genuine trailer, the Jetpack (per-race cap; reversing cannot qualify).
const NAMES:={"bubble":"Bubble guard","confetti":"Trail Popper","jetpack":"Jetpack"}
const JET_SECONDS:=4.0
const JET_DISTANCE:=112.0
const JET_COOLDOWN:=22.0

static func active(row: Dictionary,elapsed: float) -> bool:
 return float(row.get("finish",-1))<0 and float(row.get("race",{}).get("jetpack_until",0))>elapsed

static func leader_gap(roster: Dictionary,id: String) -> float:
 var own:=float(roster.get(id,{}).get("race",{}).get("progress",0));var leading:=own
 for row: Dictionary in roster.values():leading=maxf(leading,float(row.get("race",{}).get("progress",0)))
 return maxf(0,leading-own)

static func eligible(roster: Dictionary,id: String,length: float,elapsed: float,laps:=2) -> bool:
 if roster.size()<3 or not roster.has(id):return false
 var row: Dictionary=roster[id];var race: Dictionary=row.get("race",{})
 var progress:=float(race.get("progress",0));var behind:=0
 for other: Dictionary in roster.values():
  if float(other.get("race",{}).get("progress",0))>progress+1:behind+=1
 return float(row.get("finish",-1))<0 and bool(race.get("tracked",false)) and not bool(race.get("pending",false)) and behind>=ceili(float(roster.size())*.5) and progress>45 and length*laps-progress>130 and leader_gap(roster,id)>=35 and progress>=float(race.get("furthest",progress))-8 and elapsed>=float(race.get("jetpack_ready",0)) and int(race.get("jetpacks_used",0))<2

static func pool(roster: Dictionary,id: String,length: float,elapsed: float,laps:=2) -> Array:
 var choices: Array=["confetti","bubble","confetti","bubble","confetti"]
 # The leader mostly draws defence; a trailer mostly draws Poppers.
 if leader_gap(roster,id)<4:choices=["bubble","bubble","confetti"]
 elif leader_gap(roster,id)>22:choices=["confetti","confetti","bubble"]
 if eligible(roster,id,length,elapsed,laps):choices.append("jetpack")
 return choices

static func choose(roster: Dictionary,id: String,length: float,elapsed: float,sequence: int,laps:=2) -> String:
 var choices:=pool(roster,id,length,elapsed,laps)
 return str(choices[posmod(sequence+posmod(id.hash(),choices.size()),choices.size())])
