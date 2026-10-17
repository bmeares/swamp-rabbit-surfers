extends Node3D
# Permanent warm work lights: the bridge blocks the sun even at midday.
# Kept outside the night-only lamp pool so every graphics tier lights the approach.
func _ready():
 name="BridgeWorkLights"
 for offset in [Vector3(-1.6,2.8,-3.5),Vector3(1.6,2.8,3.5)]:
  var light:=OmniLight3D.new()
  light.position=offset; light.light_color=Color("ffe2b7")
  light.light_energy=2.8; light.omni_range=11.0; light.omni_attenuation=1.1
  light.shadow_enabled=false
  add_child(light)
