class_name UITheme
extends RefCounted
## The game's visual identity, built in code so every Control shares it.
## Palette (v0.9 "Clash" identity): obsidian / graphite with crimson for
## action and selection, platinum and steel for type. The GOLD* names are kept
## as the accent role so every screen picks the new colours up.

const BG := Color("090b10")
const NAVY := Color("151922")
const NAVY_2 := Color("1d222d")
const PANEL := Color(0.075, 0.086, 0.114, 0.88)
const LINE := Color(1, 1, 1, 0.08)
const EDGE := Color(1, 1, 1, 0.11)      # quiet panel edge
const GOLD := Color("c72d3b")        # crimson: actions, selection, highlights
const GOLD_LIGHT := Color("f04452")  # signal red: hover, emphasis
const GOLD_DEEP := Color("8a1f29")
const SILVER := Color("c4c9d4")
const TEXT := Color("e8eaf0")        # platinum
const MUTED := Color("777f8e")       # steel
const GREEN := Color("3fcb7e")
const RED := Color("f04452")
const AMBER := Color("f2c14e")      # "good, not great" / caution: never the brand crimson
const CYAN := Color("7fb2d9")
const PURPLE := Color("a98be0")

const ROLE_COLORS := {"Batter": Color("4cc9f0"), "Wicketkeeper": Color("37d67a"), "All-rounder": Color("a66bff"), "Bowler": Color("ff7a45")}
const ROLE_SHORT := {"Batter": "BAT", "Wicketkeeper": "WK", "All-rounder": "AR", "Bowler": "BOWL"}

const HEADING := "res://assets/fonts/Rajdhani-%s.ttf"
static var display: Font   # Rajdhani: headlines, numbers
static var body: Font      # Inter
static var serif: Font     # Playfair: Gazette
static var typewriter: Font  # Special Elite: Scout dossiers
static var _theme: Theme

static func fonts() -> void:
	if display: return
	display = heading(600)
	body = _variable("res://assets/fonts/Inter.ttf", 450)
	serif = _variable("res://assets/fonts/Playfair.ttf", 700)
	typewriter = load("res://assets/fonts/SpecialElite.ttf")
	typewriter.fallbacks = [icons()]

static func _variable(path: String, weight: int) -> Font:
	var base: FontFile = load(path)
	var v := FontVariation.new()
	v.base_font = base
	v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	# Playfair's default figures are old-style ("10" reads like "1o")
	v.fallbacks = [icons()]
	if path.contains("Playfair"): v.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
	return v

## Rajdhani comes as one file per weight.
static func heading(w := 600) -> Font:
	var f := "Regular" if w < 480 else ("Medium" if w < 560 else ("SemiBold" if w < 660 else "Bold"))
	var font: FontFile = load(HEADING % f)
	if font.fallbacks.is_empty(): font.fallbacks = [icons()]
	return font

## The game's own icons (from v0.7): one-colour glyphs that take the text's
## colour, used as "" etc. inside any string.
static var _icons: Font
static func icons() -> Font:
	if _icons == null: _icons = load("res://assets/fonts/ClashIcons.ttf")
	return _icons

static var _weights := {}
static func weight(font_path: String, w: int) -> Font:
	if font_path.contains("Oswald"): return heading(w)   # old display face -> Rajdhani
	var k := "%s#%d" % [font_path, w]
	if not _weights.has(k): _weights[k] = _variable(font_path, w)
	return _weights[k]

static func box(bg: Color, radius := 14, border := Color.TRANSPARENT, border_w := 0, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	# Sharper, esports-style corners; round badges and pills (radius >= 20) stay round.
	if radius < 20: radius = mini(radius, 8)
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(border_w)
	s.anti_aliasing = true
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, shadow * 0.4)
	return s

static func get_theme() -> Theme:
	if _theme: return _theme
	fonts()
	var t := Theme.new()
	t.default_font = body
	t.default_font_size = 18
	t.set_color("font_color", "Label", TEXT)
	# Buttons: dark glass with gold edge, brightening on hover.
	var pad := func(s: StyleBoxFlat) -> StyleBoxFlat:
		s.content_margin_left = 22; s.content_margin_right = 22; s.content_margin_top = 10; s.content_margin_bottom = 10
		return s
	t.set_stylebox("normal", "Button", pad.call(box(Color(0.1, 0.115, 0.15, 0.92), 6, Color(1, 1, 1, 0.14), 1)))
	t.set_stylebox("hover", "Button", pad.call(box(Color(0.16, 0.1, 0.12, 0.96), 6, GOLD_LIGHT, 2, 8)))
	t.set_stylebox("pressed", "Button", pad.call(box(Color(GOLD_DEEP, 0.95), 6, GOLD_LIGHT, 2)))
	t.set_stylebox("disabled", "Button", pad.call(box(Color(0.07, 0.08, 0.1, 0.7), 6, Color(1, 1, 1, 0.06), 1)))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, 6, Color(GOLD_LIGHT, 0.8), 2))
	t.set_font("font", "Button", display)
	t.set_font_size("font_size", "Button", 20)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", TEXT)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.5))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 16, LINE, 1, 12))
	t.set_stylebox("panel", "Panel", box(PANEL, 16, LINE, 1))
	# Inputs
	var field := box(Color(0.03, 0.05, 0.1, 0.9), 8, Color(1, 1, 1, 0.12), 1)
	field.content_margin_left = 12; field.content_margin_right = 12; field.content_margin_top = 8; field.content_margin_bottom = 8
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, 8, GOLD, 2))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", GOLD)
	t.set_stylebox("normal", "OptionButton", field)
	t.set_stylebox("hover", "OptionButton", box(Color(0.06, 0.09, 0.17, 0.95), 8, GOLD, 1))
	t.set_stylebox("pressed", "OptionButton", field)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.05, 0.08, 0.15, 0.98), 10, Color(GOLD, 0.4), 1, 10))
	t.set_color("font_hover_color", "PopupMenu", GOLD_LIGHT)
	t.set_stylebox("hover", "PopupMenu", box(Color(GOLD, 0.15), 6))
	# Sliders / progress
	var track := box(Color(1, 1, 1, 0.12), 4)
	track.content_margin_top = 3; track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", box(GOLD, 4))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD_LIGHT, 4))
	t.set_stylebox("background", "ProgressBar", box(Color(1, 1, 1, 0.07), 6))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, 6))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", GOLD_LIGHT)
	# Scroll bars: thin and quiet
	t.set_stylebox("scroll", "VScrollBar", box(Color(1, 1, 1, 0.03), 4))
	t.set_stylebox("grabber", "VScrollBar", box(Color(GOLD, 0.35), 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(GOLD, 4))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.04, 0.06, 0.12, 0.97), 8, Color(GOLD, 0.5), 1))
	_theme = t
	return t

## Same face with extra tracking (eyebrows, small caps labels).
static var _spaced := {}
static func spaced(f: Font, px := 3) -> Font:
	var k := "%d#%d" % [f.get_instance_id(), px]
	if not _spaced.has(k):
		var v := FontVariation.new()
		v.base_font = f
		v.spacing_glyph = px
		_spaced[k] = v
	return _spaced[k]

## Label helper with font, size and colour in one call.
static func label(text: String, size := 18, color := TEXT, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	fonts()
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_override("font", font if font else body)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

## Rarity tier from the original auction categories.
static func rarity(p: Dictionary) -> Dictionary:
	if p.get("f1", false): return {id = "icon", name = "ICON", a = Color("ffe39a"), b = Color("b07a17"), glow = Color("ffd36b")}
	match PlayerDB.category(p):
		"SUPERSTAR": return {id = "legend", name = "SUPERSTAR", a = Color("f3b941"), b = Color("7a4d0a"), glow = Color("f3b941")}
		"ELITE": return {id = "elite", name = "ELITE", a = Color("b58cff"), b = Color("3b1d78"), glow = Color("a66bff")}
		"PROFESSIONAL": return {id = "pro", name = "PROFESSIONAL", a = Color("8fd3ff"), b = Color("1b3f6b"), glow = Color("4cc9f0")}
	return {id = "emerging", name = "EMERGING", a = Color("d9a27a"), b = Color("4a2a17"), glow = Color("d9a27a")}
