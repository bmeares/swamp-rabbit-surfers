extends "res://../tools/check_b85_racing_bots.gd"
# Reuse the actual rider/clock fixture; all geometry/rules come from current source.
# --all-vehicles, --mixed-room and --course=... select the same meaningful matrix.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("RACE87_CPU ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
