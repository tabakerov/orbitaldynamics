class_name FlightTheme
extends RefCounted

## Shared palette and cached UI resources for menus, overlays and instruments.
const INK := Color("282440")
const PANEL := Color("424368")
const LINE := Color("807eaa")
const TEXT := Color("fff0d6")
const MUTED := Color("ded7ed")
const CYAN := Color("97ebd5")
const AMBER := Color("ffca66")
const CORAL := Color("f77660")
const CREAM := Color("ffe6bf")
static var _theme: Theme


static func panel(fill: Color = PANEL, border: Color = LINE, radius: int = 24) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(radius)
	style.corner_detail = 12
	style.shadow_size = 6
	style.shadow_offset = Vector2(0, 5)
	style.shadow_color = Color(0.1, 0.05, 0.16, 0.32)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 12.0
	style.content_margin_bottom = 12.0
	return style


static func key(color: Color, pressed: bool = false) -> StyleBoxFlat:
	var style := panel(color, color.darkened(0.28), 19)
	style.set_border_width_all(1)
	style.border_width_bottom = 3 if pressed else 8
	style.shadow_size = 3
	style.shadow_offset.y = 3
	style.content_margin_top = 10 if pressed else 5
	style.content_margin_bottom = 10
	return style


static func get_theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	var rounded := FontVariation.new()
	rounded.base_font = preload("res://assets/fonts/Nunito.ttf")
	rounded.variation_opentype = { "weight": 800 }
	_theme.default_font = rounded
	_theme.default_font_size = 24
	_theme.set_color("font_color", "Label", TEXT)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		_theme.set_color(state, "Button", INK)
	_theme.set_stylebox("normal", "Button", key(CREAM))
	_theme.set_stylebox("hover", "Button", key(Color("fff3db")))
	_theme.set_stylebox("pressed", "Button", key(AMBER, true))
	_theme.set_stylebox("focus", "Button", key(AMBER))
	_theme.set_stylebox("panel", "Panel", panel())
	_theme.set_stylebox("panel", "PanelContainer", panel())
	_theme.set_stylebox("background", "ProgressBar", gauge_style(INK, INK))
	_theme.set_stylebox("fill", "ProgressBar", gauge_style(CYAN, CYAN))
	return _theme


static func label(text: String, font_size: int, color: Color = TEXT) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", color)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func gauge_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := panel(fill, border, 9)
	style.set_border_width_all(0)
	style.shadow_size = 0
	# Text padding must not impose a false minimum width on low fuel values.
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style
