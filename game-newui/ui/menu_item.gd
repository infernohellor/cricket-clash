class_name MenuItem
extends Button
## One row of a game menu: index, big title, short hint. It draws itself; the
## Button text stays set (but invisible) so focus, keyboard, tests and the
## pressed signal behave like any other button. Mouse-over moves the focus,
## so the keyboard and the mouse share one highlighted row.

var index_text := ""
var title := ""
var hint := ""
var primary := false
var _hover := 0.0: set = _set_h
var _reveal := 1.0: set = _set_r
var _flash := 0.0: set = _set_f
var _tw: Tween

static func make(idx: String, title_: String, hint_ := "", primary_ := false) -> MenuItem:
	var m := MenuItem.new()
	m.index_text = idx
	m.title = title_
	m.hint = hint_
	m.primary = primary_
	m.text = title_
	m.custom_minimum_size = Vector2(640, 62)
	return m

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
		add_theme_color_override(c, Color.TRANSPARENT)
	mouse_entered.connect(func(): if not disabled and not has_focus(): grab_focus())
	focus_entered.connect(_highlight.bind(true))
	focus_exited.connect(_highlight.bind(false))
	button_down.connect(func():
		AudioManager.play("ui_click")
		_flash = 1.0
		create_tween().tween_property(self, "_flash", 0.0, 0.35))

## Slide-and-fade entrance drawn inside the row (safe inside containers).
func appear(delay: float) -> void:
	_reveal = 0.0
	create_tween().tween_property(self, "_reveal", 1.0, 0.45 / FX.spd()).set_delay(delay / FX.spd()).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _highlight(on: bool) -> void:
	if disabled: return
	if on: AudioManager.play("ui_hover")
	if _tw: _tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "_hover", 1.0 if on else 0.0, 0.22 if on else 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _set_h(v: float) -> void: _hover = v; queue_redraw()
func _set_r(v: float) -> void: _reveal = v; queue_redraw()
func _set_f(v: float) -> void: _flash = v; queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	var a := _reveal
	var off := -48.0 * (1.0 - _reveal)
	var hv := _hover
	draw_rect(Rect2(off, h - 1, w, 1), Color(1, 1, 1, 0.08 * a))
	if hv > 0.0:
		var fw := w * hv
		var c0 := Color(UITheme.GOLD, 0.92 * a)
		var c1 := Color(UITheme.GOLD, 0.0)
		draw_polygon(PackedVector2Array([Vector2(off, 0), Vector2(off + fw, 0), Vector2(off + fw, h - 1), Vector2(off, h - 1)]),
			PackedColorArray([c0, c1, c1, c0]))
	if _flash > 0.0:
		draw_rect(Rect2(off, 0, w, h), Color(1.5, 0.55, 0.6, 0.35 * _flash))
	var bar := maxf(hv, 0.9 if primary else 0.0)
	if bar > 0.0:
		draw_rect(Rect2(off, 0, 4, h - 1), Color(1.6, 0.35, 0.42, bar * a))
	var dim := 0.4 if disabled else 1.0
	var x := off + 24.0 + 12.0 * hv
	var hf := UITheme.heading(700)
	var base := h / 2.0 + 33 * 0.707 / 2.0
	draw_string(UITheme.heading(600), Vector2(x, h / 2.0 + 17 * 0.707 / 2.0), index_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17,
		Color(UITheme.MUTED.lerp(UITheme.TEXT, hv), a * dim))
	var tc := UITheme.TEXT.lerp(Color.WHITE, hv)
	if primary and hv < 0.5: tc = Color.WHITE
	draw_string(hf, Vector2(x + 50, base), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 33, Color(tc, a * dim))
	if hint != "":
		draw_string(UITheme.body, Vector2(off, h / 2.0 + 5.5), hint, HORIZONTAL_ALIGNMENT_RIGHT, w - 64, 15,
			Color(UITheme.TEXT, (0.42 + 0.48 * hv) * a * dim))
	if hv > 0.01:
		var cx := off + w - 34 + 8 * hv
		var cy := h / 2.0
		draw_polyline(PackedVector2Array([Vector2(cx - 6, cy - 10), Vector2(cx + 4, cy), Vector2(cx - 6, cy + 10)]), Color(1, 1, 1, hv * a), 3.0, true)
