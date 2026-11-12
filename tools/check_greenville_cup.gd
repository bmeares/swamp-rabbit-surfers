extends SceneTree
const CUP=preload("res://party/greenville_cup.gd")
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("GREENVILLE_CUP ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for size in range(1,7):
  for humans in range(1,size+1):
   var roster: Dictionary={}
   for index in humans: roster[str(index+1)]={"bot":false}
   for index in range(size-humans): roster["bot%d" % (index+1)]={"bot":true}
   var teams:=CUP.assign(roster); var counts: Array=[0,0]; var people: Array=[0,0]
   for id in teams:
    counts[teams[id]]+=1
    if not roster[id].bot: people[teams[id]]+=1
   check(teams.size()==size and absi(counts[0]-counts[1])<=1 and absi(people[0]-people[1])<=1,"%d seats / %d humans get balanced deterministic teams" % [size,humans])
   var reverse: Dictionary={}; var ids: Array=roster.keys(); ids.reverse()
   for id in ids: reverse[id]=roster[id]
   check(CUP.assign(reverse,teams)==teams,"round reorder cannot swap %d-seat teams" % size)
 var original: Dictionary={"1":{},"2":{},"bot1":{"bot":true},"bot2":{"bot":true}}
 var teams:=CUP.assign(original); var copy:=teams.duplicate(true)
 var left:=original.duplicate(true); left.erase("1")
 var departed:=CUP.assign(left,teams)
 check(departed==teams and teams==copy,"departures preserve identity history and never mutate caller map")
 var joined:=left.duplicate(true); joined["3"]={}
 var newcomers:=CUP.assign(joined,departed)
 check(newcomers["3"]==teams["1"] and newcomers["2"]==teams["2"],"new arrival fills smaller team without moving existing riders")
 var returned:=CUP.assign(original,newcomers)
 check(returned["1"]==teams["1"] and returned["3"]==newcomers["3"],"rejoining rider keeps original Cup team")
 var cleaned:=CUP.assign({"1":{},"2":{}},{"1":true,"2":1,"bad":7})
 check(cleaned["1"]==0 and cleaned["2"]==1 and not cleaned.has("bad"),"boolean and invalid existing teams are rejected")
 var tie:=CUP.result([4,4]); var win:=CUP.result([7,3]); var loss:=CUP.result([-5,-1])
 check(tie.valid and tie.tie and tie.winner==-1 and tie.points==[1,1],"tied event awards one point to each team")
 check(win.points==[3,0] and loss.points==[0,3],"higher event metric earns exactly three Cup points")
 check(not CUP.result([NAN,2]).valid and not CUP.result([true,2]).valid and not CUP.result([1]).valid,"nonfinite and malformed metrics cannot score")
 var cup:=CUP.fresh(teams); var fresh:=cup.duplicate(true)
 cup=CUP.award(cup,"trail_sprint",[10,5])
 check(fresh.events.is_empty() and fresh.totals==[0,0] and cup.totals==[3,0],"event award creates independent session state")
 check(CUP.award(cup,"trail_sprint",[0,100])==cup,"replayed event id cannot count twice or rewrite result")
 cup=CUP.award(cup,"soccer",[2,2]); cup=CUP.award(cup,"baseball",[0,8]); cup=CUP.award(cup,"shootout",[3,3]); cup=CUP.award(cup,"duck_derby",[5,5])
 check(cup.complete and cup.events.size()==5 and cup.totals==[7,7],"five events finish the Cup with consistent team totals (finale counts double)")
 check(cup.events[4].points==[2,2] and cup.events[3].points==[1,1] and cup.events[2].points==[0,3] and CUP.weight(4)==2 and CUP.weight(3)==1 and CUP.weight(CUP.MAX_EVENTS-1)==2,"only the last event (the Duck Derby) is the double-points finale")
 var comeback:=CUP.fresh(teams)
 for event in ["a","b","c","c2"]: comeback=CUP.award(comeback,event,[3,1] if event in ["a","b"] else [0,4] if event=="c" else [2,2])
 check(comeback.totals==[7,4] and CUP.finale_next(comeback),"a 7-4 lead after four events is announced as a live finale")
 comeback=CUP.award(comeback,"d",[0,9])
 check(comeback.totals==[7,10] and CUP.champions(comeback)==[1],"winning the double finale overturns a one-event deficit")
 check(CUP.champions(cup)==[0,1] and CUP.standings(cup)[0].place==1 and CUP.standings(cup)[1].place==1,"tied Cup remains a shared win without random tiebreak")
 check(CUP.award(cup,"extra",[999,0])==cup,"completed Cup cannot grow a sixth event")
 var corrupt:=cup.duplicate(true); corrupt.totals=[9999,-9999]; corrupt.events[0].points=[500,0]; corrupt.events[0].winner=1
 check(CUP.normalized(corrupt)==cup,"totals and winners are recomputed from bounded event metrics")
 var ledger:=CUP.standings(cup)
 check(ledger.size()==2 and ledger.all(func(row): return row.played==5 and row.wins==1 and row.ties==3 and row.losses==1),"standings contain exactly two coherent team rows")
 check(CUP.aggregate({"a":{"team":0,"points":4},"b":{"team":0,"points":3},"c":{"team":1,"points":5},"d":{"team":true,"points":100}})==[7.0,5.0],"module aggregate sums only valid assigned team metrics")
 var huge: Dictionary={}
 for index in 80: huge[str(index)]=index%2
 var bounded:=CUP.assign({"active":{}},huge)
 check(bounded.size()<=32 and bounded.has("active"),"Cup assignment history stays bounded and retains active seats")
 var binary:=var_to_bytes(cup)
 check(binary.size()<4096 and bytes_to_var(binary)==cup,"Cup snapshot is small plain Variant data")
 print("GREENVILLE_CUP_RESULT failures=",failures); quit(failures)
