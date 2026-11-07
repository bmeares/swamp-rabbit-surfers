extends RigidBody3D
# Host-simulated toy. Clients keep an inert collision/visual proxy of the same body.
var toybox: Node
var prop_id := ""
var _data: Dictionary = {}
var data: Dictionary:
 get:
  var row: Dictionary=toybox.prop_state(prop_id) if is_instance_valid(toybox) else {}
  return row.get("data",_data)
 set(value):
  _data=value
  if is_instance_valid(toybox):
   var row: Dictionary=toybox.prop_state(prop_id)
   if not row.is_empty(): row.data=value
var _impact_ready := 0.0
var _incoming_history: Array[Vector3]=[]
func clear_impacts(): _incoming_history.clear(); _impact_ready=0
func _integrate_forces(state: PhysicsDirectBodyState3D):
 if not is_instance_valid(toybox) or not toybox.authoritative(): return
 if not state.linear_velocity.is_finite(): state.linear_velocity=Vector3.ZERO
 if not state.angular_velocity.is_finite(): state.angular_velocity=Vector3.ZERO
 state.linear_velocity=state.linear_velocity.limit_length(28.0)
 state.angular_velocity=state.angular_velocity.limit_length(18.0)
 _incoming_history.push_front(state.linear_velocity)
 if _incoming_history.size()>4: _incoming_history.pop_back()
 _impact_ready=maxf(0,_impact_ready-state.step)
 if _impact_ready>0: return
 for index in state.get_contact_count():
  var other: Object=state.get_contact_collider_object(index)
  var speed: float=(state.get_contact_local_velocity_at_position(index)-state.get_contact_collider_velocity_at_position(index)).length()
  var impulse: float=state.get_contact_impulse(index).length()/maxf(.1,mass)
  # CCD may stop a body one frame before the contact manifold appears; solved
  # velocities and impulses can then be almost zero. Keep four incoming samples.
  var normal: Vector3=state.get_contact_local_normal(index) # Reported in world space, even as a ball rotates.
  var incoming:=0.0
  for previous in _incoming_history: incoming=maxf(incoming,absf((previous-state.get_contact_collider_velocity_at_position(index)).dot(normal)))
  var hit_speed:=maxf(maxf(speed,impulse),incoming)
  if prop_id=="soccer_ball": hit_speed=maxf(absf(state.get_contact_impulse(index).dot(normal))/maxf(.1,mass),incoming) # Rolling tangential speed is not a bounce.
  if hit_speed<2.5: continue
  _impact_ready=.12
  toybox.call_deferred("prop_impact",prop_id,other.get_instance_id() if is_instance_valid(other) else 0,minf(28,hit_speed),get_instance_id())
  break
