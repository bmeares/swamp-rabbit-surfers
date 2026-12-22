extends RefCounted
## This screen is bundled even before the first content download. Keep its
## dependencies separate from the full game controller and menu scripts.
const P = preload("res://ui/palette.gd")
const TYPE = preload("res://ui/ui_fonts.gd")
const ICONS = preload("res://ui/icons.gd")
const FALLS = preload("res://ui/loading/falls_park.png")

static func _flat(bg:Color, radius:int, rim:Color, border:int) -> StyleBoxFlat:
	var panel:=StyleBoxFlat.new()
	panel.bg_color=bg
	panel.border_color=rim
	panel.set_corner_radius_all(radius)
	panel.set_border_width_all(border)
	return panel

static func setup(update: Node, shade: ColorRect, card: PanelContainer, heading: Label, close: Button):
	var panel:Control=update.panel
	var view:=panel.get_viewport().get_visible_rect().size
	var dp:=clampf(minf(view.x/860.,view.y/672.),.63,1.15)
	var landscape:=TextureRect.new()
	landscape.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	landscape.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	landscape.texture=FALLS
	landscape.mouse_filter=Control.MOUSE_FILTER_IGNORE
	landscape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(landscape)
	panel.move_child(landscape,0)
	shade.color=Color(P.INK,.15)
	var paper:=P.cover(dp,25.,30)
	paper.bg_color=P.PAPER
	paper.border_color=P.PAPER
	card.add_theme_stylebox_override("panel",paper)
	card.custom_minimum_size.x=minf(view.x-38*dp,607.*dp)
	var content:VBoxContainer=heading.get_parent()
	content.add_theme_constant_override("separation",roundi(12*dp))
	var bike:=TextureRect.new()
	bike.texture=ICONS.texture("bike",94,P.MOSS,P.PERSIMMON)
	bike.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bike.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	bike.custom_minimum_size.y=53.*dp
	content.add_child(bike)
	content.move_child(bike,0)
	heading.text="Swamp Rabbit Surfers"
	heading.add_theme_color_override("font_color",P.INK)
	heading.add_theme_font_override("font",TYPE.title())
	heading.add_theme_font_size_override("font_size",roundi(minf(36.*dp,(card.custom_minimum_size.x-54.*dp)/12.5)))
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var label:Label=update.status_label
	label.add_theme_color_override("font_color",P.WALNUT)
	label.add_theme_font_override("font",TYPE.body())
	label.add_theme_font_size_override("font_size",roundi(20.*dp))
	label.add_theme_constant_override("line_spacing",2)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size.y=54.*dp
	var meter:ProgressBar=update.progress
	meter.show_percentage=false
	meter.custom_minimum_size.y=11.*dp
	meter.add_theme_stylebox_override("background",_flat(P.OAT,6,P.OAT,0))
	meter.add_theme_stylebox_override("fill",_flat(P.MOSS,6,P.MOSS,0))
	for button:Button in [update.primary,update.cancel_button,close]:
		button.custom_minimum_size.y=50.*dp
		button.add_theme_font_override("font",TYPE.bold())
		button.add_theme_font_size_override("font_size",roundi(20.*dp))
		for mode in ["normal","hover","pressed"]:
			var bg:=P.HONEY if button==update.primary else P.PAPER
			button.add_theme_stylebox_override(mode,_flat(bg if mode=="normal" else P.GOLD,14,P.OAT if button!=update.primary else P.HONEY,2))
		button.add_theme_stylebox_override("focus",_flat(Color.TRANSPARENT,14,P.MOSS,3))
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
			button.add_theme_color_override(key,P.INK)
	close.name="CloseGame"
	close.text="Close game"

static func refresh(update: Node):
	var close:Button=update.panel.find_child("CloseGame",true,false)
	if not is_instance_valid(close):return
	var main:Button=update.primary
	var cancel:Button=update.cancel_button
	var status:Label=update.status_label
	main.visible=not update.ready_to_restart and not update.checking
	update.progress.visible=update.phase=="download"
	close.visible=not update.checking
	cancel.visible=update.checking and update.phase!="verify"
	var pick:Button=main if main.visible else (close if close.visible else cancel)
	if update.ready_to_restart:
		status.text="Greenville is ready! Close and reopen the game to start riding."
	elif update.phase=="manifest":
		status.text="Checking for your first ride…"
	elif update.phase=="download":
		status.text="Downloading the city…"
	elif not update.manifest.is_empty() and update.artifact.has("bytes") and str(update.status).begins_with("Version "):
		status.text="Download the streets, trails and people of Greenville once. After that you can ride offline."
		main.text="Download Greenville · %.0f MB" % (float(update.artifact.bytes)/1048576.)
	if pick.visible and not pick.disabled:
		pick.grab_focus()
