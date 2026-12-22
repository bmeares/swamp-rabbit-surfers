extends VBoxContainer
# The editor's real-model carousel. Per-seat input remains owned by lobby_seats;
# callers may cycle/set this widget without taking another controller's focus.
const RULES=preload("res://party/vehicle_rules.gd")
const STATS=preload("res://party/vehicle_stats.gd")
var selected:="bike"
var changed:=Callable()
var previews: Node
var preview: TextureRect
var previous: Button
var next: Button
var heading: Label
var detail: Label
var stats: Control

func setup(renderer: Node,dp: float,initial_vehicle: String,callback:=Callable()):
 name="VehiclePicker";previews=renderer;changed=callback
 size_flags_horizontal=Control.SIZE_EXPAND_FILL
 add_theme_constant_override("separation",roundi(5*dp))
 var carousel:=HBoxContainer.new();carousel.name="VehicleCarousel";carousel.add_theme_constant_override("separation",roundi(5*dp));add_child(carousel)
 previous=Button.new();previous.name="PreviousVehicle";preload("res://ui/arrow_button.gd").fit(previous,Vector2i.LEFT,"Previous vehicle",dp,true);previous.custom_minimum_size=Vector2(44,80)*dp;carousel.add_child(previous)
 preview=TextureRect.new();preview.name="Preview";preview.custom_minimum_size=Vector2(160,120)*dp
 preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
 preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL;preview.mouse_filter=Control.MOUSE_FILTER_IGNORE;carousel.add_child(preview)
 next=Button.new();next.name="NextVehicle";preload("res://ui/arrow_button.gd").fit(next,Vector2i.RIGHT,"Next vehicle",dp,true);next.custom_minimum_size=Vector2(44,80)*dp;carousel.add_child(next)
 heading=Label.new();heading.name="VehicleName";heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;heading.theme_type_variation="Heading";heading.add_theme_font_size_override("font_size",roundi(22*dp));add_child(heading)
 stats=STATS.new();add_child(stats);stats.setup(initial_vehicle,dp,false)
 detail=Label.new();detail.name="VehiclePerk";detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;detail.add_theme_font_size_override("font_size",roundi(15*dp));detail.add_theme_color_override("font_color",Color("cfe3d8"));add_child(detail)
 previous.pressed.connect(func():cycle(-1));next.pressed.connect(func():cycle(1))
 set_vehicle(initial_vehicle)

static func stat_line(vehicle_id: String) -> String:
 var profile: Dictionary=RULES.race_profile(vehicle_id)
 return "%d mph · %d air %s" % [roundi(float(profile.speed)*2.23694),int(profile.hops),"hop" if int(profile.hops)==1 else "hops"]

func vehicle() -> String:return selected

func set_vehicle(vehicle_id: String,notify:=false):
 selected=str(RULES.race_profile(vehicle_id).vehicle)
 var profile: Dictionary=RULES.race_profile(selected)
 if is_instance_valid(preview):
  heading.text=str(profile.name)
  detail.text=str(profile.perk)
  previous.tooltip_text="Previous vehicle · "+str(profile.name);next.tooltip_text="Next vehicle · "+str(profile.name)
  stats.set_vehicle(selected)
  if is_instance_valid(previews):previews.request(preview,selected)
 if notify and changed.is_valid():changed.call(selected)

func cycle(direction: int):
 set_vehicle(RULES.RACE_CHOICES[posmod(RULES.RACE_CHOICES.find(selected)+direction,RULES.RACE_CHOICES.size())],true)
