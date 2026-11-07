extends RefCounted
# Centerlines copied from the prepared Greenville trail/street data. These are
# existing paths, not a raised raceway. Ground height is resolved by the host.
# Unity Park North → Linky Stone → RiverPlace → Falls Park: ~2,018m.
# Start along the actual first bridge deck: all six rows face its open bank
# landing instead of extrapolating sideways through its truss.
# Source: world.json trail4[3:],6,7,reverse10,reverse17,25,26,trail28[:30].
# At the north Falls slab, the timing vertex sits 1m inside its actual top,
# rather than on the exact imported triangle boundary at(-16,-3.8).
const TRAIL := [Vector2(-1388.3507,-1006.1206),Vector2(-1396.3,-999.2),Vector2(-1397.3,-996.9),Vector2(-1397.1,-994.3),Vector2(-1374.3,-968.6),Vector2(-1363.4,-957.2),Vector2(-1350.9,-944.0),Vector2(-1346.6,-939.4),Vector2(-1308.6,-899.1),Vector2(-1233.4,-824.8),Vector2(-1188.2,-781.4),Vector2(-1180.6,-772.8),Vector2(-1177.7,-768.8),Vector2(-1174.5,-762.7),Vector2(-1166.7,-751.1),Vector2(-1155.9,-738.9),Vector2(-1142.1,-726.2),Vector2(-1134.6,-720.4),Vector2(-1117.2,-708.7),Vector2(-1102.0,-696.3),Vector2(-1073.2,-668.7),Vector2(-1058.1,-654.5),Vector2(-1053.1,-648.6),Vector2(-1048.5,-642.4),Vector2(-1044.5,-635.7),Vector2(-1041.0,-628.7),Vector2(-1038.2,-621.5),Vector2(-1035.9,-614.1),Vector2(-1030.6,-589.5),Vector2(-1027.5,-579.6),Vector2(-1023.2,-568.7),Vector2(-1016.4,-555.9),Vector2(-1008.2,-543.1),Vector2(-999.6,-531.8),Vector2(-994.6,-526.1),Vector2(-984.5,-516.5),Vector2(-972.8,-507.3),Vector2(-953.9,-495.5),Vector2(-947.5,-492.4),Vector2(-934.1,-487.0),Vector2(-927.4,-484.7),Vector2(-913.9,-481.3),Vector2(-906.8,-480.1),Vector2(-887.4,-478.3),Vector2(-866.5,-477.8),Vector2(-852.7,-476.4),Vector2(-843.8,-475.0),Vector2(-830.7,-469.2),Vector2(-729.7,-408.7),Vector2(-687.7,-383.4),Vector2(-668.4,-372.7),Vector2(-628.9,-352.2),Vector2(-588.9,-333.3),Vector2(-570.1,-325.3),Vector2(-547.4,-316.9),Vector2(-527.5,-310.9),Vector2(-509.3,-306.3),Vector2(-489.2,-302.9),Vector2(-468.8,-301.1),Vector2(-448.4,-301.1),Vector2(-433.1,-302.9),Vector2(-412.2,-306.8),Vector2(-392.7,-311.7),Vector2(-383.2,-314.8),Vector2(-347.1,-327.9),Vector2(-339.3,-330.3),Vector2(-331.3,-332.0),Vector2(-315.2,-334.4),Vector2(-305.2,-336.7),Vector2(-295.5,-340.4),Vector2(-285.3,-346.4),Vector2(-274.7,-355.2),Vector2(-247.6,-393.5),Vector2(-222.9,-377.9),Vector2(-219.0,-374.9),Vector2(-215.6,-371.5),Vector2(-209.3,-364.1),Vector2(-204.7,-355.7),Vector2(-200.9,-351.3),Vector2(-196.5,-344.9),Vector2(-192.5,-336.3),Vector2(-173.9,-312.5),Vector2(-166.5,-287.8),Vector2(-166.0,-281.5),Vector2(-166.5,-278.3),Vector2(-146.1,-231.0),Vector2(-142.5,-219.4),Vector2(-135.4,-201.0),Vector2(-130.0,-181.9),Vector2(-116.0,-151.4),Vector2(-103.6,-126.4),Vector2(-90.5,-103.9),Vector2(-75.8,-86.6),Vector2(-66.5,-72.6),Vector2(-60.5,-65.9),Vector2(-58.1,-62.2),Vector2(-54.0,-54.4),Vector2(-52.1,-46.2),Vector2(-49.2,-38.2),Vector2(-28.7,-16.8),Vector2(-25.1,-14.0),Vector2(-18.7,-7.4),Vector2(-15.66,-2.87),Vector2(-12.6,5.5),Vector2(-7.8,12.1),Vector2(-4.3,19.4),Vector2(-4.1,27.6),Vector2(-4.7,31.7),Vector2(-7.0,39.6),Vector2(-10.7,46.9),Vector2(-13.2,50.3),Vector2(-20.9,58.4),Vector2(-23.1,62.6),Vector2(-25.1,66.9)]
const MARKET := [Vector2(193.2,-579),Vector2(178.8,-540.5),Vector2(165,-503.5),Vector2(153.9,-474.1),Vector2(149.2,-461.6),Vector2(135.9,-426.2)]
const STOP_INDICES := [0,2,5]
const STOP_NAMES := ["Market depot","Produce stand","Flower stand"]
static func start_xz(kind: String) -> Vector2: return TRAIL[0] if kind=="trail_sprint" else MARKET[0]
static func sampled(raw: Array,spacing:=9.0) -> Array[Vector2]:
 var out: Array[Vector2]=[]
 if raw.is_empty(): return out
 out.append(raw[0])
 for i in range(raw.size()-1):
  var a: Vector2=raw[i];var b: Vector2=raw[i+1]
  var count:=maxi(1,ceili(a.distance_to(b)/spacing))
  for step in range(1,count+1): out.append(a.lerp(b,float(step)/count))
 return out
