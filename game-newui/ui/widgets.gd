class_name W
extends RefCounted
## Small reusable UI building blocks, all in the game's style.

static func vbox(sep := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v

static func hbox(sep := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h

static func spacer(expand_h := true) -> Control:
	var c := Control.new()
	if expand_h: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else: c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func margin(child: Control, all := 20) -> MarginContainer:
	var m := MarginContainer.new()
	for s in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + s, all)
	m.add_child(child)
	return m

## Glass panel with an optional numbered badge + title + subtitle.
## Returns [panel, content_vbox].
static func panel(title := "", subtitle := "", number := "", accent := UITheme.GOLD) -> Array:
	var p := PanelContainer.new()
	var sb := UITheme.box(Color(0.049, 0.059, 0.08, 0.82), 18, Color(1, 1, 1, 0.07), 1, 20)
	sb.border_width_top = 2
	sb.border_color = Color(accent, 0.35)
	p.add_theme_stylebox_override("panel", sb)
	var v := vbox(14)
	p.add_child(margin(v, 26))
	if title != "":
		var head := hbox(14)
		var bar := ColorRect.new()
		bar.color = accent
		bar.custom_minimum_size = Vector2(4, 0)
		if number == "": head.add_child(bar)
		if number != "":
			var badge := UITheme.label(number, 18, Color.WHITE, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
			badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			badge.custom_minimum_size = Vector2(44, 44)
			badge.add_theme_stylebox_override("normal", UITheme.box(accent, 22))
			head.add_child(badge)
		var tv := vbox(0)
		tv.add_child(UITheme.label(title.to_upper(), 26, UITheme.TEXT, UITheme.heading(700)))
		if subtitle != "": tv.add_child(UITheme.label(subtitle, 15, UITheme.MUTED))
		head.add_child(tv)
		v.add_child(head)
	return [p, v]

## Label + description on the left, control on the right.
static func setting_row(title: String, desc: String, control: Control) -> HBoxContainer:
	var h := hbox(16)
	var t := vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UITheme.label(title, 19, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 650)))
	var d := UITheme.label(desc, 14, UITheme.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	t.add_child(d)
	h.add_child(t)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(control)
	return h

static func divider() -> ColorRect:
	var r := ColorRect.new()
	r.custom_minimum_size.y = 1
	r.color = Color(1, 1, 1, 0.07)
	return r

static func small_button(text: String, cb: Callable, primary := false) -> FancyButton:
	var b := FancyButton.make(text, primary)
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(cb)
	return b

## Text-link style back button: "← BACK TO HOME"
static func back_link(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = "←  " + text
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UITheme.display)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", UITheme.MUTED)
	b.add_theme_color_override("font_hover_color", UITheme.GOLD_LIGHT)
	for s in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(func(): AudioManager.play("ui_back"); cb.call())
	return b

static func tag(text: String, color: Color, size := 13) -> Label:
	var l := UITheme.label(text, size, color, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
	var sb := UITheme.box(Color(color, 0.14), 6, Color(color, 0.6), 1)
	sb.content_margin_left = 10; sb.content_margin_right = 10; sb.content_margin_top = 2; sb.content_margin_bottom = 2
	l.add_theme_stylebox_override("normal", sb)
	l.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l

static func line_edit(text: String, placeholder := "", max_len := 0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	if max_len > 0: e.max_length = max_len
	e.add_theme_font_size_override("font_size", 18)
	e.custom_minimum_size.y = 46
	return e

static func option(items: Array, selected_index := 0) -> OptionButton:
	var o := OptionButton.new()
	for it in items: o.add_item(str(it))
	o.select(selected_index)
	o.custom_minimum_size = Vector2(180, 46)
	o.add_theme_font_override("font", UITheme.display)
	o.add_theme_font_size_override("font_size", 17)
	o.get_popup().add_theme_font_size_override("font_size", 17)
	o.item_selected.connect(func(_i): AudioManager.play("ui_click"))
	return o

## Franchise crest: a shield in the team colour with the abbreviation.
static func crest(abbr: String, color: Color, size := 64.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(size, size * 1.12)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var w := size; var h := size * 1.12
		var pts := PackedVector2Array([Vector2(w * 0.08, h * 0.08), Vector2(w * 0.5, 0), Vector2(w * 0.92, h * 0.08), Vector2(w * 0.92, h * 0.5), Vector2(w * 0.5, h), Vector2(w * 0.08, h * 0.5)])
		c.draw_colored_polygon(pts, color.darkened(0.35))
		var inner := PackedVector2Array()
		for p in pts: inner.append(Vector2(w / 2, h / 2) + (p - Vector2(w / 2, h / 2)) * 0.84)
		c.draw_colored_polygon(inner, color)
		var shine := PackedVector2Array([inner[0], inner[1], inner[2], Vector2(w * 0.5, h * 0.42)])
		c.draw_colored_polygon(shine, Color(1, 1, 1, 0.12))
		var outline := pts.duplicate(); outline.append(pts[0])
		c.draw_polyline(outline, Color(1.25, 0.4, 0.47), 2.0, true)
		var fs := int(size * (0.34 if abbr.length() <= 3 else 0.27))
		var txt_col := Color.BLACK if color.get_luminance() > 0.55 else Color.WHITE
		c.draw_string(UITheme.display, Vector2(0, h * 0.52 + fs * 0.35), abbr, HORIZONTAL_ALIGNMENT_CENTER, w, fs, txt_col))
	return c

## +/- stepper. on_change(new_value) is asked to apply; display refreshed via set_value.
class Stepper extends HBoxContainer:
	var value := 0
	var _label: Label
	signal step(delta: int)
	func _init(v: int) -> void:
		value = v
		add_theme_constant_override("separation", 6)
		var minus := _btn("−", -1)
		add_child(minus)
		_label = UITheme.label(str(v), 30, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
		_label.custom_minimum_size = Vector2(64, 0)
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_label)
		add_child(_btn("+", 1))
	func _btn(t: String, d: int) -> Button:
		var b := FancyButton.make(t)
		b.custom_minimum_size = Vector2(48, 48)
		b.add_theme_font_size_override("font_size", 26)
		b.pressed.connect(func(): step.emit(d))
		return b
	func set_value(v: int) -> void:
		if v != value:
			value = v
			_label.text = str(v)
			FX.pop(_label, 1.3, 0.3)

## Row of mutually exclusive pill buttons. Emits picked(index).
class Segmented extends HBoxContainer:
	signal picked(index: int)
	var _buttons: Array[Button] = []
	var selected := -1
	func _init(items: Array, sel := 0) -> void:
		add_theme_constant_override("separation", 6)
		for i in items.size():
			var b := Button.new()
			b.text = str(items[i])
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(64, 42)
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.add_theme_font_size_override("font_size", 17)
			var on := UITheme.box(UITheme.GOLD, 10, UITheme.GOLD_LIGHT, 1)
			on.content_margin_left = 18; on.content_margin_right = 18; on.content_margin_top = 8; on.content_margin_bottom = 8
			b.add_theme_stylebox_override("pressed", on)
			b.add_theme_stylebox_override("hover_pressed", on)
			b.add_theme_color_override("font_pressed_color", Color.WHITE)
			b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
			b.pressed.connect(func(): AudioManager.play("ui_click"); set_selected(i); picked.emit(i))
			add_child(b)
			_buttons.append(b)
		set_selected(sel)
	func set_selected(i: int) -> void:
		selected = i
		for k in _buttons.size(): _buttons[k].set_pressed_no_signal(k == i)

## Pop-up toast message at the bottom of `parent`.
static func toast(parent: Control, text: String, color := UITheme.GOLD, seconds := 2.6, top := false) -> void:
	if parent.has_meta("toast"):
		var old = parent.get_meta("toast")
		if is_instance_valid(old): old.queue_free()
	var l := UITheme.label(text, 18, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 600), HORIZONTAL_ALIGNMENT_CENTER)
	var sb := UITheme.box(Color(0.041, 0.049, 0.067, 0.95), 12, color, 1, 14)
	sb.content_margin_left = 26; sb.content_margin_right = 26; sb.content_margin_top = 12; sb.content_margin_bottom = 12
	l.add_theme_stylebox_override("normal", sb)
	l.z_index = 60
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	parent.set_meta("toast", l)
	var max_w := parent.size.x - 80
	if UITheme.body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 52 > max_w:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.custom_minimum_size.x = max_w
	await parent.get_tree().process_frame
	if not is_instance_valid(l): return
	l.size = l.get_combined_minimum_size()
	l.position = Vector2((parent.size.x - l.size.x) / 2, 14.0 if top else parent.size.y - l.size.y - 46)
	FX.slide_in(l, Vector2(0, -30 if top else 30), 0.0, 0.35)
	await parent.get_tree().create_timer(seconds).timeout
	if is_instance_valid(l):
		var t := l.create_tween()
		t.tween_property(l, "modulate:a", 0.0, 0.3)
		t.finished.connect(l.queue_free)

## Keyboard key-cap button (for BID / PASS keys).
static func keycap(key: String, caption: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(92, 82)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = ""
	b.set_meta("key", key)
	b.set_meta("caption", caption)
	b.set_meta("listening", false)
	b.set_meta("flash", 0.0)
	for s in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.draw.connect(func():
		var listening: bool = b.get_meta("listening")
		var flash: float = b.get_meta("flash")
		var hov := b.is_hovered()
		var r := Rect2(Vector2.ZERO, b.size)
		var edge := UITheme.GOLD_LIGHT if listening else (UITheme.GOLD if hov else Color(1, 1, 1, 0.16))
		b.draw_style_box(UITheme.box(Color(0.026, 0.031, 0.042), 12), r)
		var top := UITheme.box(Color(0.122, 0.146, 0.198).lerp(Color(0.85, 0.2, 0.26), flash), 11, edge, 2)
		b.draw_style_box(top, Rect2(Vector2(0, 0), b.size - Vector2(0, 6)))
		var k: String = b.get_meta("key")
		b.draw_string(UITheme.weight("res://assets/fonts/Oswald.ttf", 700), Vector2(0, b.size.y * 0.52), "?" if listening else k.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 34, UITheme.GOLD_LIGHT if listening else UITheme.TEXT)
		var cap: String = "PRESS KEY" if listening else b.get_meta("caption")
		b.draw_string(UITheme.display, Vector2(0, b.size.y - 15), cap, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 12, UITheme.GOLD if listening else UITheme.MUTED))
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)
	return b

static func keycap_flash(b: Button) -> void:
	b.set_meta("flash", 1.0)
	b.queue_redraw()
	var t := b.create_tween()
	t.tween_method(func(v): b.set_meta("flash", v); b.queue_redraw(), 1.0, 0.0, 0.5)
	FX.pop(b, 1.15, 0.3)
