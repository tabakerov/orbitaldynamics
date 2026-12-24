class_name FlightTheme
extends RefCounted

## Shared palette and cached UI resources for menus, overlays and instruments.
const INK := Color("090f19")
const PANEL := Color("101c2a")
const LINE := Color("304557")
const TEXT := Color("e6edf1")
const MUTED := Color("8fa7b7")
const CYAN := Color("8fdad9")
const AMBER := Color("efb978")
static var _theme: Theme

static func panel(fill: Color = PANEL, border: Color = LINE, radius: int = 4) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	return style

static func get_theme() -> Theme:
	if _theme:
		return _theme
	_theme = Theme.new()
	_theme.default_font_size = 22
	_theme.set_color("font_color", "Label", TEXT)
	_theme.set_color("font_color", "Button", TEXT)
	_theme.set_color("font_hover_color", "Button", Color.WHITE)
	_theme.set_color("font_focus_color", "Button", AMBER)
	_theme.set_color("font_pressed_color", "Button", INK)
	_theme.set_stylebox("normal", "Button", panel(Color("111e2b")))
	_theme.set_stylebox("hover", "Button", panel(Color("203445"), CYAN))
	_theme.set_stylebox("pressed", "Button", panel(CYAN, CYAN))
	var focus := panel(Color.TRANSPARENT, AMBER)
	focus.set_border_width_all(2)
	_theme.set_stylebox("focus", "Button", focus)
	_theme.set_stylebox("panel", "Panel", panel())
	_theme.set_stylebox("panel", "PanelContainer", panel())
	_theme.set_stylebox("background", "ProgressBar", gauge_style(Color("07111c"), LINE))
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
	var style := panel(fill, border, 2)
	# Text padding must not impose a false minimum width on low fuel values.
	style.content_margin_left = 0.0
	style.content_margin_right = 0.0
	style.content_margin_top = 0.0
	style.content_margin_bottom = 0.0
	return style
