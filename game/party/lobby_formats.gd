extends VBoxContainer
const P = preload("res://ui/palette.gd")
const F = preload("res://ui/ui_fonts.gd")
# The format selector is a visual choice; the hidden OptionButton remains the
# canonical value so saved sessions, network setup and accessibility share it.
const OPTIONS := [
 ["Party Games", "Five events in two teams", "soccer", "soccer · foam tag · bounce bump · fort fight · duck derby"],
 ["Greenville Cup", "Race through three city circuits", "greenville_race", "ride · hop · overtake"],
 ["Practice", "Play one event at your own pace", "platform_climb", "one event · instant rematches"]
]
var choice: OptionButton
var cards: Array[Button] = []
var density := 1.0
var strip: HBoxContainer
var compact_mode := false

func setup(selector: OptionButton, dp: float):
 name="FormatCards"
 choice=selector; density=dp
 add_theme_constant_override("separation",roundi(8*dp))
 for index in OPTIONS.size():
  var entry: Array=OPTIONS[index]
  var button:=Button.new();button.name="Format%d" % index
  button.toggle_mode=true;button.alignment=HORIZONTAL_ALIGNMENT_LEFT
  button.custom_minimum_size=Vector2(0,80)*dp
  button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
  add_child(button);cards.append(button)
  var layout:=HBoxContainer.new();layout.mouse_filter=Control.MOUSE_FILTER_IGNORE
  button.add_child(layout);layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
  layout.offset_left=8*dp;layout.offset_right=-10*dp;layout.offset_top=8*dp;layout.offset_bottom=-8*dp
  layout.add_theme_constant_override("separation",roundi(12*dp))
  var image:=TextureRect.new();image.name="Picture";image.mouse_filter=Control.MOUSE_FILTER_IGNORE
  image.custom_minimum_size=Vector2(98,60)*dp;image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
  image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
  image.texture=load("res://ui/party_previews/%s.png" % entry[2]);layout.add_child(image)
  var copy:=VBoxContainer.new();copy.name="Copy";copy.mouse_filter=Control.MOUSE_FILTER_IGNORE
  copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
  copy.add_theme_constant_override("separation",roundi(3*dp));layout.add_child(copy)
  for row in 2:
   var label:=Label.new();label.mouse_filter=Control.MOUSE_FILTER_IGNORE
   label.text=entry[row];label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
   label.add_theme_font_size_override("font_size",roundi((20 if row==0 else 14)*dp))
   label.add_theme_font_override("font",F.heading() if row==0 else F.body())
   copy.add_child(label)
  button.tooltip_text=entry[3]
  button.pressed.connect(func():
   choice.select(index);choice.item_selected.emit(index);refresh())
 choice.item_selected.connect(func(_value):refresh())
 refresh()

func refresh():
 for index in cards.size():
  var selected: bool=choice.selected==index
  cards[index].set_pressed_no_signal(selected)
  var style:=StyleBoxFlat.new()
  style.bg_color=P.HONEY if selected else P.LEATHER
  style.border_color=P.GOLD if selected else P.EDGE
  style.set_border_width_all(2 if selected else 1)
  style.set_corner_radius_all(roundi(14*density))
  for mode in ["normal","pressed","hover_pressed"]:
   cards[index].add_theme_stylebox_override(mode,style)
  var hover:=style.duplicate()
  hover.bg_color=P.GOLD if selected else P.LEATHER.lightened(.1)
  cards[index].add_theme_stylebox_override("hover",hover)
  var outline:=style.duplicate()
  outline.bg_color=Color.TRANSPARENT
  outline.border_color=P.PAPER
  outline.set_border_width_all(3)
  outline.set_expand_margin_all(2*density)
  cards[index].add_theme_stylebox_override("focus",outline)
  var copy:=cards[index].get_child(0).get_node("Copy")
  copy.get_child(0).add_theme_color_override("font_color",P.INK if selected else P.PAPER)
  copy.get_child(1).add_theme_color_override("font_color",P.WALNUT if selected else P.OAT)

func fit(compact: bool, wide: bool):
 if compact and wide:
  if not is_instance_valid(strip):
   strip=HBoxContainer.new();strip.name="FormatStrip";strip.add_theme_constant_override("separation",roundi(8*density));add_child(strip)
  for button in cards:
   if button.get_parent()!=strip:button.reparent(strip)
 else:
  for button in cards:
   if button.get_parent()!=self:button.reparent(self)
 if is_instance_valid(strip):strip.visible=compact and wide
 for button in cards:
  button.custom_minimum_size.y=(58 if compact else 80)*density
  var layout: HBoxContainer=button.get_child(0)
  var image: TextureRect=layout.get_node("Picture")
  image.custom_minimum_size=Vector2(48,40)*density if compact else Vector2(98,60)*density
  layout.get_node("Copy").get_child(1).visible=not compact
 compact_mode=compact
