extends Node3D
# Crisp, rounded world signage. The small UI texture redraws only when its prompt changes.
var viewport: SubViewport
var title_label: Label
var key_label: Label
var verb_label: Label
var badge: PanelContainer
var row: HBoxContainer
var last_prompt := ""
func configure(title: String):
 viewport=SubViewport.new()
 viewport.size=Vector2i(640,184)
 viewport.disable_3d=true
 viewport.transparent_bg=true
 viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
 add_child(viewport)
 var card:=PanelContainer.new()
 card.size=Vector2(640,184)
 var backing:=StyleBoxFlat.new()
 backing.bg_color=Color("273d47")
 backing.border_color=Color("b98d50")
 backing.set_border_width_all(5)
 backing.set_corner_radius_all(28)
 backing.content_margin_left=28
 backing.content_margin_right=28
 backing.content_margin_top=14
 backing.content_margin_bottom=14
 card.add_theme_stylebox_override("panel",backing)
 viewport.add_child(card)
 var col:=VBoxContainer.new()
 col.alignment=BoxContainer.ALIGNMENT_CENTER
 col.add_theme_constant_override("separation",3)
 card.add_child(col)
 title_label=Label.new()
 title_label.text=title
 title_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 title_label.add_theme_color_override("font_color",Color("f5eacb"))
 title_label.add_theme_font_size_override("font_size",43)
 col.add_child(title_label)
 row=HBoxContainer.new()
 row.alignment=BoxContainer.ALIGNMENT_CENTER
 row.add_theme_constant_override("separation",15)
 col.add_child(row)
 badge=PanelContainer.new()
 badge.custom_minimum_size=Vector2(56,56)
 row.add_child(badge)
 key_label=Label.new()
 key_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
 key_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
 key_label.add_theme_color_override("font_color",Color("273d47"))
 key_label.add_theme_font_size_override("font_size",37)
 badge.add_child(key_label)
 verb_label=Label.new()
 verb_label.add_theme_color_override("font_color",Color("e8c547"))
 verb_label.add_theme_font_size_override("font_size",37)
 row.add_child(verb_label)
 var plaque:=MeshInstance3D.new()
 var quad:=QuadMesh.new()
 quad.size=Vector2(2.5,.72)
 plaque.mesh=quad
 var mat:=StandardMaterial3D.new()
 mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 mat.albedo_texture=viewport.get_texture()
 mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
 mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR
 plaque.material_override=mat
 plaque.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 plaque.visibility_range_end=26
 plaque.visibility_range_end_margin=6
 plaque.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
 add_child(plaque)
func prompt(key: String, verb: String, reachable: bool, pad: bool):
 var next: String="%s|%s|%s|%s" % [key,verb,reachable,pad]
 if next==last_prompt: return
 last_prompt=next
 key_label.text=key
 badge.visible=not key.is_empty()
 verb_label.text=verb
 row.visible=reachable
 var shape:=StyleBoxFlat.new()
 shape.bg_color=Color("e8c547")
 shape.set_corner_radius_all(28 if pad else 9)
 shape.content_margin_left=10
 shape.content_margin_right=10
 badge.add_theme_stylebox_override("panel",shape)
 viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
