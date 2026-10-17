extends RefCounted
# Easy / Medium / Hard: three / four / four lanes, with authored dense Hard cues.
func run(s) -> void:
 var track=load("res://ui/concert_track.gd")
 var source: Array=s.raw("res://data/concert_chart.json").notes
 if s.broke("chart"): source=source.slice(0,4)
 var authored:={}
 for note in source: authored[float(note.t)]=true
 var sizes:=[]
 for tier in 3:
  var lanes: int=[3,4,4][tier]
  var chart: Array=track.chart_for(source,lanes,tier==2)
  sizes.append(chart.size())
  var counts:=[]; counts.resize(lanes); counts.fill(0)
  var slots:=true; var sync:=true; var gaps:=true; var holds:=true
  for i in chart.size():
   var slot: int=track.slot_for(chart[i])
   if slot<0 or slot>=lanes: slots=false
   else: counts[slot]+=1
   if not authored.has(float(chart[i].t)): sync=false
   if i>0 and float(chart[i].t)-float(chart[i-1].t)<([1.2,.6,track.BEAT*.47][tier]-.0001): gaps=false
   if chart[i].has("hold") and i+1<chart.size() and float(chart[i].t)+float(chart[i].hold)>float(chart[i+1].t)-.3: holds=false
  s.check(chart.size()>100 and slots and counts.min()>=chart.size()/(lanes*3), "tier %d: %d inputs, all lanes used, balanced %s" % [tier,lanes,str(counts)])
  s.check(sync and gaps and holds,"tier %d: every cue follows an authored musical onset, readable gaps and releasable holds" % tier)
 s.check(sizes[0]<sizes[1] and sizes[1]<sizes[2],"Easy / Medium / Hard note density rises without speeding up the music: %s" % str(sizes))
