extends RefCounted
const DISPLAY_FONT = preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")
## 菜单、游玩和弹窗共用视觉规则。
static func create_theme() -> Theme:
	var result := Theme.new()
	result.default_font = DISPLAY_FONT
	result.default_font_size = 18
	result.set_color("font_color", "Label", Color("dce5eb"))
	result.set_type_variation("PrimaryButton", "Button")
	for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var color: Color = Color("2b3e4c")
		if state in ["hover", "focus"]: color = Color("3b5668")
		elif state == "pressed": color = Color("20323f")
		elif state == "disabled": color = Color("1b2a35")
		result.set_stylebox(state, "Button", panel(color, 12))
		var accent: Color = Color("e9b969") if state == "normal" else Color("ffd38c")
		if state == "pressed": accent = Color("c79750")
		elif state == "disabled": accent = Color("3a4142")
		result.set_stylebox(state, "PrimaryButton", panel(accent, 12))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		result.set_color(state, "Button", Color("e5edf2"))
		result.set_color(state, "PrimaryButton", Color("17232b"))
	result.set_color("font_disabled_color", "Button", Color("758995"))
	result.set_stylebox("panel", "PanelContainer", panel(Color("182a37"), 16))
	return result

static func panel(color: Color, padding: int = 16) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = Color("354b5a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style
