class_name FieldEditor
extends HBoxContainer
## Interactive top-down field (original components/field-setup-screen.tsx):
## drag markers (or select + arrow keys, Shift = 5), Attacking / Balanced /
## Defensive presets, undo (12 steps), reset, and the powerplay rule that
## only two fielders may stand outside the 30-yard circle.

signal confirmed(positions: Array)

var team: Dictionary            # ordered bowling team
var keeper = null
var positions: Array = []
var confirm_text := "CONFIRM FIELD & START MATCH  →"
var _roster: Array = []
var _undo: Array = []
var _preset := "Balanced"
var _sel := ""
var _drag := ""
var _board: _Board
var _side: VBoxContainer
var _foot: VBoxContainer      # undo / reset / confirm: always visible, never scrolled
var confirm_btn: FancyButton
var _notice: Label
var _count: Label
var _preset_bar: HBoxContainer

func setup(p_team: Dictionary, p_keeper, initial: Array) -> FieldEditor:
	team = p_team
	keeper = p_keeper
	_roster = team.squad.slice(0, 11)
	if initial.size() == _roster.size() and initial.all(func(p): return _roster.any(func(r): return r.name == p.player)):
		positions = initial.duplicate(true)
		_preset = "Custom"
	else:
		positions = MatchFlow.field_positions(_roster, keeper, "Balanced")
	return self

func _ready() -> void:
	add_theme_constant_override("separation", 22)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := W.vbox(8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(left)
	var top := W.hbox(10)
	_count = UITheme.label("", 14, UITheme.GOLD, UITheme.display)
	top.add_child(_count)
	top.add_child(W.spacer())
	_notice = UITheme.label("", 14, UITheme.RED, UITheme.display)
	top.add_child(_notice)
	left.add_child(top)
	_board = _Board.new()
	_board.ed = self
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board.custom_minimum_size = Vector2(700, 460)
	left.add_child(_board)
	left.add_child(UITheme.label("DRAG A MARKER · OR SELECT ONE AND USE THE ARROW KEYS (SHIFT = 5) · FIELDERS CANNOT CROSS THE ROPE", 12, UITheme.MUTED, UITheme.display))
	var col := W.vbox(12)
	col.custom_minimum_size.x = 420
	add_child(col)
	var side_scroll := ScrollContainer.new()
	side_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(side_scroll)
	_side = W.vbox(12)
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(_side)
	var pp := W.panel("Field presets", "Choose a shape, then adjust any player.", "")
	_preset_bar = W.hbox(8)
	pp[1].add_child(_preset_bar)
	_side.add_child(pp[0])
	_foot = W.vbox(10)
	col.add_child(_foot)
	_refresh()

func _refresh() -> void:
	var out := MatchFlow.outside_count(positions)
	_count.text = "POWERPLAY RESTRICTIONS · %d/%d OUTSIDE 30-YARD CIRCLE" % [out, MatchFlow.MAX_OUTSIDE]
	for c in _preset_bar.get_children(): c.queue_free()
	for p in ["Attacking", "Balanced", "Defensive"]:
		var b := W.small_button(p.to_upper(), func(): _apply_preset(p), _preset == p)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_preset_bar.add_child(b)
	# roster list
	while _side.get_child_count() > 1:
		var c := _side.get_child(1)
		_side.remove_child(c)
		c.queue_free()
	var rp := W.panel("Fielding XI", "%s · %d players" % [team.name, positions.size()], "")
	for i in positions.size():
		var pos: Dictionary = positions[i]
		var pl: Dictionary = _player(pos.player)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 46
		var on: bool = _sel == pos.player
		var col := Color(team.color)
		b.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.NAVY.lerp(col, 0.25 if on else 0.05), 0.95), 10, (col.lightened(0.4) * 1.2) if on else Color(1, 1, 1, 0.06), 2 if on else 1))
		b.add_theme_stylebox_override("hover", UITheme.box(Color(UITheme.NAVY.lerp(col, 0.15), 0.95), 10, col.lightened(0.3), 1))
		var h := W.hbox(10)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		h.offset_left = 10; h.offset_right = -12
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var n := UITheme.label(str(i + 1), 16, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
		n.custom_minimum_size.x = 26
		h.add_child(n)
		var v := W.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(UITheme.label(pos.player, 15, UITheme.TEXT, UITheme.display))
		v.add_child(UITheme.label("%s · %s" % [String(pos.role).to_upper(), _slot_name(pos)], 11, UITheme.MUTED))
		h.add_child(v)
		var f := UITheme.label(str(pl.get("fielding", pl.get("overall", 50))), 18, UITheme.SILVER, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		f.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(f)
		for c in h.get_children(): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for c in v.get_children(): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(h)
		b.pressed.connect(func(): _sel = "" if _sel == pos.player else pos.player; _refresh())
		rp[1].add_child(b)
	_side.add_child(rp[0])
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	var u := W.hbox(10)
	var ub := W.small_button("↶ UNDO", undo)
	ub.disabled = _undo.is_empty()
	ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	u.add_child(ub)
	var rb := W.small_button("⟲ RESET", func(): _apply_preset("Balanced"))
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	u.add_child(rb)
	_foot.add_child(u)
	var go := FancyButton.make(confirm_text, true, 400)
	confirm_btn = go
	go.pressed.connect(func():
		AudioManager.play("ui_confirm")
		confirmed.emit(positions.duplicate(true)))
	_foot.add_child(go)
	_board.queue_redraw()

func _player(n: String) -> Dictionary:
	for p in _roster:
		if p.name == n: return p
	return {}

func _slot_name(pos: Dictionary) -> String:
	var best := "CUSTOM"
	var d := 6.0
	for b in MatchFlow.FIELD_BASE:
		var dd := Vector2(pos.x - b[1], pos.y - b[2]).length()
		if dd < d: d = dd; best = b[0]
	if pos.role == "keeper": return "WICKETKEEPER"
	if pos.role == "bowler": return "BOWLER"
	return best

func _push_undo() -> void:
	_undo.append(positions.duplicate(true))
	if _undo.size() > 12: _undo.pop_front()

func undo() -> void:
	if _undo.is_empty(): return
	positions = _undo.pop_back()
	_preset = "Custom"
	AudioManager.play("ui_back", 1.1)
	_refresh()

func _apply_preset(p: String) -> void:
	_push_undo()
	positions = MatchFlow.field_positions(_roster, keeper, p)
	_preset = p
	_notice.text = ""
	AudioManager.play("tick", 1.0)
	_refresh()

## Move one marker. Returns false (and shows the notice) if it would break
## the powerplay restriction.
func move_marker(n: String, x: float, y: float) -> bool:
	var moved := positions.map(func(p):
		if p.player != n: return p
		var q: Dictionary = p.duplicate()
		q.x = clampf(x, 4, 96); q.y = clampf(y, 7, 93)
		return q)
	if MatchFlow.outside_count(moved) > MatchFlow.MAX_OUTSIDE:
		_notice.text = "Powerplay limit: only two fielders may stand outside the 30-yard circle."
		return false
	_notice.text = ""
	positions = moved
	_preset = "Custom"
	_board.queue_redraw()
	_count.text = "POWERPLAY RESTRICTIONS · %d/%d OUTSIDE 30-YARD CIRCLE" % [MatchFlow.outside_count(positions), MatchFlow.MAX_OUTSIDE]
	return true

func _unhandled_key_input(e: InputEvent) -> void:
	if _sel == "" or not e.pressed: return
	var step := 5.0 if e.shift_pressed else 1.0
	var d := Vector2.ZERO
	match e.keycode:
		KEY_LEFT: d.x = -step
		KEY_RIGHT: d.x = step
		KEY_UP: d.y = -step
		KEY_DOWN: d.y = step
		_: return
	for p in positions:
		if p.player == _sel:
			_push_undo()
			move_marker(_sel, p.x + d.x, p.y + d.y)
			break
	get_viewport().set_input_as_handled()

class _Board extends Control:
	var ed: FieldEditor
	var _hover := ""
	func _field_rect() -> Rect2:
		var w := size.x
		var h := w * 0.7
		if h > size.y:
			h = size.y; w = h / 0.7
		return Rect2((size - Vector2(w, h)) / 2, Vector2(w, h))
	func to_px(x: float, y: float) -> Vector2:
		var r := _field_rect()
		return r.position + Vector2(x / 100.0 * r.size.x, y / 100.0 * r.size.y)
	func to_field(p: Vector2) -> Vector2:
		var r := _field_rect()
		return Vector2((p.x - r.position.x) / r.size.x * 100.0, (p.y - r.position.y) / r.size.y * 100.0)
	func _hit(p: Vector2) -> String:
		var best := ""
		var bd := 30.0
		for pos in ed.positions:
			var d := to_px(pos.x, pos.y).distance_to(p)
			if d < bd: bd = d; best = pos.player
		return best
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				var h := _hit(e.position)
				if h != "":
					ed._push_undo()
					ed._drag = h
					ed._sel = h
					AudioManager.play("tick", 1.3)
					ed._refresh()
			elif ed._drag != "":
				ed._drag = ""
				AudioManager.play("tick", 0.9)
				ed._refresh()
		elif e is InputEventMouseMotion:
			if ed._drag != "":
				var f := to_field(e.position)
				ed.move_marker(ed._drag, f.x, f.y)
			else:
				var h := _hit(e.position)
				if h != _hover:
					_hover = h
					mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if h != "" else Control.CURSOR_ARROW
					queue_redraw()
	func _draw() -> void:
		var r := _field_rect()
		var c := r.get_center()
		var col := Color(ed.team.color)
		# grass with mowing stripes
		_ellipse(c, r.size.x * 0.472, r.size.y * 0.466, Color(0.09, 0.32, 0.16))
		for i in 12:
			if i % 2 == 0: continue
			var xa := r.position.x + r.size.x * (0.028 + i * 0.079)
			var xb := xa + r.size.x * 0.079
			_stripe(c, r.size.x * 0.472, r.size.y * 0.466, xa, xb, Color(0.11, 0.36, 0.18))
		_ellipse_line(c, r.size.x * 0.472, r.size.y * 0.466, Color(1, 1, 1, 0.85), 4)
		_ellipse_line(c, r.size.x * 0.205, r.size.y * 0.203, Color(1, 1, 1, 0.45), 2, true)
		# pitch + creases
		var pr := Rect2(c - Vector2(r.size.x * 0.047, r.size.y * 0.141), Vector2(r.size.x * 0.094, r.size.y * 0.283))
		draw_style_box(UITheme.box(Color(0.78, 0.68, 0.45), 6), pr)
		for yy in [pr.position.y + pr.size.y * 0.1, pr.end.y - pr.size.y * 0.1]:
			draw_line(Vector2(pr.position.x - 8, yy), Vector2(pr.end.x + 8, yy), Color.WHITE, 2)
		# markers
		var f := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
		for i in ed.positions.size():
			var pos: Dictionary = ed.positions[i]
			var p := to_px(pos.x, pos.y)
			var big: bool = pos.role != "fielder"
			var rad := 17.0 if big else 14.0
			var on: bool = ed._sel == pos.player or ed._drag == pos.player
			if on: draw_circle(p, rad + 9, Color(col.lightened(0.5), 0.35))
			elif _hover == pos.player: draw_circle(p, rad + 6, Color(1, 1, 1, 0.18))
			draw_circle(p + Vector2(0, 3), rad, Color(0, 0, 0, 0.35))
			draw_circle(p, rad, col)
			draw_arc(p, rad, 0, TAU, 32, Color.WHITE, 3, true)
			draw_string(f, p + Vector2(-rad, 6), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, rad * 2, 16, Color.WHITE)
			var tag: String = "WK" if pos.role == "keeper" else ("BOWL" if pos.role == "bowler" else String(pos.player).split(" ")[-1])
			draw_string(UITheme.display, p + Vector2(-60, rad + 18), tag, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color(1, 1, 1, 0.92))
			if MatchFlow.outside_circle(pos.x, pos.y): draw_circle(p + Vector2(rad * 0.75, -rad * 0.75), 5, UITheme.GOLD * 1.2)
	func _ellipse(c: Vector2, rx: float, ry: float, color: Color) -> void:
		var pts := PackedVector2Array()
		for i in 72: pts.append(c + Vector2(cos(TAU * i / 72.0) * rx, sin(TAU * i / 72.0) * ry))
		draw_colored_polygon(pts, color)
	func _ellipse_line(c: Vector2, rx: float, ry: float, color: Color, w: float, dashed := false) -> void:
		for i in 72:
			if dashed and i % 2 == 1: continue
			var a := c + Vector2(cos(TAU * i / 72.0) * rx, sin(TAU * i / 72.0) * ry)
			var b := c + Vector2(cos(TAU * (i + 1) / 72.0) * rx, sin(TAU * (i + 1) / 72.0) * ry)
			draw_line(a, b, color, w, true)
	func _stripe(c: Vector2, rx: float, ry: float, xa: float, xb: float, color: Color) -> void:
		xa = maxf(xa, c.x - rx * 0.995)
		xb = minf(xb, c.x + rx * 0.995)
		if xb - xa < 2: return
		var pts := PackedVector2Array()
		var n := 10
		for k in n + 1:
			var x := lerpf(xa, xb, k / float(n))
			var t := clampf((x - c.x) / rx, -1, 1)
			pts.append(Vector2(x, c.y - ry * sqrt(1 - t * t)))
		for k in n + 1:
			var x := lerpf(xb, xa, k / float(n))
			var t := clampf((x - c.x) / rx, -1, 1)
			pts.append(Vector2(x, c.y + ry * sqrt(1 - t * t)))
		if pts.size() >= 3: draw_colored_polygon(pts, color)
