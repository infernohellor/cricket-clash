class_name FancyButton
extends Button
## Premium button: light sweep on hover, lift + glow, press squash, sounds.
## `primary` = solid gold call-to-action style.

var primary := false
var _sweep := -1.0
var _hover := 0.0
var _tw: Tween

static func make(text_: String, primary_ := false, min_width := 0) -> FancyButton:
	var b := FancyButton.new()
	b.text = text_
	b.primary = primary_
	b.custom_minimum_size = Vector2(min_width, 54)
	return b

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if primary:
		var n := UITheme.box(UITheme.GOLD, 6, UITheme.GOLD_LIGHT, 1, 10)
		var h := UITheme.box(UITheme.GOLD_LIGHT, 6, Color(1.7, 0.75, 0.8), 2, 16)
		var p := UITheme.box(UITheme.GOLD_DEEP, 6, UITheme.GOLD_LIGHT, 2)
		for s in [n, h, p]:
			s.content_margin_left = 30; s.content_margin_right = 30; s.content_margin_top = 12; s.content_margin_bottom = 12
		add_theme_stylebox_override("normal", n)
		add_theme_stylebox_override("hover", h)
		add_theme_stylebox_override("pressed", p)
		add_theme_color_override("font_color", UITheme.TEXT)
		add_theme_color_override("font_hover_color", Color.WHITE)
		add_theme_color_override("font_pressed_color", Color.WHITE)
		add_theme_font_size_override("font_size", 22)
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))
	focus_entered.connect(_on_hover.bind(true))
	focus_exited.connect(_on_hover.bind(false))
	button_down.connect(_on_down)
	button_up.connect(_on_up)
	resized.connect(func(): pivot_offset = size / 2)

func _on_hover(on: bool) -> void:
	if disabled: return
	if on: AudioManager.play("ui_hover")
	if _tw: _tw.kill()
	_tw = create_tween().set_parallel()
	_tw.tween_property(self, "scale", Vector2.ONE * (1.04 if on else 1.0), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "_hover", 1.0 if on else 0.0, 0.18)
	if on:
		_sweep = 0.0
		_tw.tween_property(self, "_sweep", 1.0, 0.55).set_trans(Tween.TRANS_SINE)

func _on_down() -> void:
	AudioManager.play("ui_click")
	var t := create_tween()
	t.tween_property(self, "scale", Vector2(0.95, 0.95), 0.06)

func _on_up() -> void:
	create_tween().tween_property(self, "scale", Vector2.ONE * (1.04 if _hover > 0.5 else 1.0), 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _process(_d: float) -> void:
	if _hover > 0.0 or (_sweep > 0.0 and _sweep < 1.0): queue_redraw()

func _draw() -> void:
	if _sweep > 0.0 and _sweep < 1.0:
		# diagonal light band sweeping left -> right
		var x := lerpf(-60, size.x + 60, _sweep)
		var pts := PackedVector2Array([Vector2(x - 20, size.y), Vector2(x + 10, 0), Vector2(x + 46, 0), Vector2(x + 16, size.y)])
		var c := Color(1.3, 1.3, 1.35, 0.2 * (1.0 - absf(_sweep - 0.5) * 1.6))
		draw_colored_polygon(_clip(pts), c)
	if _hover > 0.0 and not primary:
		draw_rect(Rect2(14, size.y - 3, (size.x - 28) * _hover, 2), Color(1.6, 0.45, 0.52, _hover))

func _clip(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts: out.append(Vector2(clampf(p.x, 4, size.x - 4), p.y))
	return out
