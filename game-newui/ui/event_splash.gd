class_name EventSplash
extends Control
## Full-screen TV graphic for a big moment: slanted bars in team colours sweep
## across, the word lands, the player's picture slides in, and it all sweeps
## away. Never blocks input and removes itself.

var word := "SIX"
var line1 := ""
var line2 := ""
var main := UITheme.GOLD
var second := UITheme.NAVY
var player := ""
var speed := 1.0
var hold := 1.0
var _t := 0.0
var _tex: Texture2D
var _pl: Dictionary = {}

## Seconds it stays on screen at this speed.
static func length(p_speed: float, p_hold := 1.0) -> float:
	return (0.75 + p_hold) / maxf(1.0, p_speed)

static func show_on(parent: Control, opts: Dictionary) -> EventSplash:
	var e := EventSplash.new()
	for k in opts: e.set(k, opts[k])
	e.mouse_filter = Control.MOUSE_FILTER_IGNORE
	e.z_index = 40
	e.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(e)
	return e

func _ready() -> void:
	if player != "":
		_tex = PlayerDB.portrait(player)
		for p in PlayerDB.all():
			if p.name == player: _pl = p

func _process(d: float) -> void:
	_t += d * maxf(1.0, speed)
	if _t >= 0.75 + hold:
		queue_free()
		return
	queue_redraw()

static func _out(x: float) -> float: return 1.0 - pow(1.0 - clampf(x, 0, 1), 3.0)

## A slanted band between two x positions.
func _band(x0: float, x1: float, col: Color, y0 := 0.0, y1 := -1.0) -> void:
	if y1 < 0: y1 = size.y
	var slant := 0.36
	if x1 - x0 < 1.0: return
	draw_colored_polygon(PackedVector2Array([Vector2(x0 + (size.y - y0) * slant, y0), Vector2(x1 + (size.y - y0) * slant, y0), Vector2(x1 + (size.y - y1) * slant, y1), Vector2(x0 + (size.y - y1) * slant, y1)]), col)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var enter := _out(_t / 0.36)
	var leave := clampf((_t - 0.42 - hold) / 0.33, 0, 1)
	leave = leave * leave
	var pad := h * 0.4
	var full := w + pad * 2.0
	var x0 := -pad - h * 0.36 + full * leave
	var x1 := -pad - h * 0.36 + full * enter
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.02, 0.05, 0.5 * enter * (1.0 - leave)))
	# the band across the middle
	var y0 := h * 0.28
	var y1 := h * 0.74
	_band(x0, x1, Color(second.darkened(0.35), 1.0), y0, y1)
	_band(x0, x1, Color(main, 1.0), y0 - 14, y0 - 4)
	_band(x0, x1, Color(main, 1.0), y1 + 4, y1 + 14)
	for i in 5:      # moving speed stripes inside the band
		var sx := fmod(_t * 900.0 + i * full / 5.0, full) - pad
		if sx > x0 and sx + 90 < x1: _band(sx, sx + 90, Color(main, 0.10), y0, y1)
	if enter < 0.6 or leave > 0.9: return
	var a := clampf((_t - 0.2) / 0.15, 0, 1) * (1.0 - leave)
	# player picture on the left
	var px := w * 0.1 + (1.0 - _out((_t - 0.18) / 0.4)) * -160.0 + leave * w * 0.6
	var tx := w * 0.12
	if player != "":
		var ph := (y1 - y0) * 1.18
		var pw := ph * 0.78
		var r := Rect2(px, y1 - ph, pw, ph)
		draw_style_box(UITheme.box(Color(main.darkened(0.45), a), 14, Color(main.lightened(0.2), a), 4, 14), r)
		var inner := r.grow(-8)
		if _tex:
			var ts := _tex.get_size()
			var sc := maxf(inner.size.x / ts.x, inner.size.y / ts.y)
			var src := inner.size / sc
			draw_texture_rect_region(_tex, inner, Rect2(Vector2((ts.x - src.x) / 2, 0), src), Color(1, 1, 1, a))
		else:
			draw_string(UITheme.weight("res://assets/fonts/Oswald.ttf", 700), Vector2(inner.position.x, inner.get_center().y + 50), PlayerDB.initials(player), HORIZONTAL_ALIGNMENT_CENTER, inner.size.x, 130, Color(main.lightened(0.5), a))
		tx = px + pw + w * 0.03
	var f := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	var punch := 1.0 + 0.5 * (1.0 - _out((_t - 0.2) / 0.28))
	var fs := int(h * 0.24)
	var room := w - tx - w * 0.06
	var ww := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if ww > room: fs = int(fs * room / ww)
	var base := Vector2(tx + leave * w * 0.5, y0 + (y1 - y0) * 0.56)
	draw_set_transform(base, 0, Vector2.ONE * punch)
	draw_string_outline(f, Vector2.ZERO, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 18, Color(0, 0, 0, 0.55 * a))
	draw_string(f, Vector2.ZERO, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(main.lightened(0.35), a))
	draw_set_transform(Vector2.ZERO)
	var lx := base.x + 4
	draw_string(f, Vector2(lx, y0 + (y1 - y0) * 0.76), line1, HORIZONTAL_ALIGNMENT_LEFT, room, int(h * 0.05), Color(1, 1, 1, a))
	draw_string(UITheme.display, Vector2(lx, y0 + (y1 - y0) * 0.92), line2, HORIZONTAL_ALIGNMENT_LEFT, room, int(h * 0.034), Color(0.85, 0.9, 1, a))
