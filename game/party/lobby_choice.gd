extends HBoxContainer
# Explicit left/right choices keep their label and current value visible.
var selector: OptionButton
var value: Button
var previous: Button
var next: Button

func setup(source: OptionButton, density: float):
 selector=source
 name=str(source.name)+"Picker"
 size_flags_horizontal=Control.SIZE_EXPAND_FILL
 add_theme_constant_override("separation",roundi(5*density))
 previous=Button.new();previous.name="Previous";preload("res://ui/arrow_button.gd").fit(previous,Vector2i.LEFT,"Previous option",density,true)
 previous.custom_minimum_size=Vector2(46,46)*density;add_child(previous)
 value=Button.new();value.name="Value";value.size_flags_horizontal=Control.SIZE_EXPAND_FILL
 value.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;value.custom_minimum_size.y=44*density
 add_child(value)
 next=Button.new();next.name="Next";preload("res://ui/arrow_button.gd").fit(next,Vector2i.RIGHT,"Next option",density,true)
 next.custom_minimum_size=Vector2(46,46)*density;add_child(next)
 previous.pressed.connect(func():step(-1))
 next.pressed.connect(func():step(1))
 value.pressed.connect(func():step(1))
 source.item_selected.connect(func(_index):refresh())
 refresh()

func step(direction: int):
 if selector.disabled or selector.item_count==0:return
 selector.select(posmod(selector.selected+direction,selector.item_count))
 selector.item_selected.emit(selector.selected)

func refresh():
 value.text=selector.get_item_text(selector.selected) if selector.selected>=0 else "Choose"
 previous.disabled=selector.disabled;next.disabled=selector.disabled;value.disabled=selector.disabled
 previous.tooltip_text="Previous · "+value.text;next.tooltip_text="Next · "+value.text
