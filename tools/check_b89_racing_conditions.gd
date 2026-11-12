extends "res://../tools/check_b87_racing_net.gd"
# SRS-CHECK: peer - run by tools/check_b89_network_conditions.py --suite=racing
# Real-time 30 Hz version of the complete three-course owned-movement/RPC
# suite. The external proxy can now delay packets in ordinary wall-clock time.
# Route positions are fixture-authored; this is transport/rules evidence.
func network_time_scale() -> float:return 1.0
func network_step() -> float:return 1.0/30.0
func create_peer() -> MultiplayerPeer:
 if OS.get_environment("SRS_CONDITION_RELAY_URL")=="":return await super.create_peer()
 return await preload("res://../tools/b89_condition_peer.gd").open(self,role,work)
func run():
 Engine.physics_ticks_per_second=30
 await super.run()
