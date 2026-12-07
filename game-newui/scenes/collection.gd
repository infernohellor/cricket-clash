extends ScreenBase
## Player Collection: every player in the game as a card. Search, filter by
## role and tier, sort; click a card to see it large with strengths and
## weaknesses; pick two to compare them side by side.

static var return_to := "res://scenes/main_menu.tscn"

const SORTS := [["OVERALL", "overall"], ["BATTING", "batting"], ["BOWLING", "bowling"], ["FIELDING", "fielding"], ["BASE PRICE", "price"], ["NAME", "name"]]
const TIERS := ["ALL TIERS", "STAR LOTS", "SUPERSTAR", "ELITE", "PROFESSIONAL", "EMERGING"]
const ROLES := ["ALL", "BAT", "WK", "AR", "BOWL"]
const ROLE_OF := {"BAT": "Batter", "WK": "Wicketkeeper", "AR": "All-rounder", "BOWL": "Bowler"}
const COMPARE := [["OVERALL", "overall"], ["BATTING", "batting"], ["BOWLING", "bowling"], ["FIELDING", "fielding"], ["TIMING", "timing"], ["POWER", "power"],
	["TECHNIQUE", "technique"], ["VS PACE", "againstPace"], ["VS SPIN", "againstSpin"], ["PRESSURE", "pressureHandling"], ["ACCURACY", "accuracy"],
	["VARIATION", "variation"], ["CONTROL", "control"], ["PACE", "pace"], ["SPIN", "spin"]]
const TILE := Vector2(124, 166)

var _all: Array
var _search: LineEdit
var _role := 0
var _tier: OptionButton
var _sort: OptionButton
var _grid: HFlowContainer
var _count: Label
var _detail: VBoxContainer
var _picked: Dictionary = {}
var _compare: Array = []
var _tiles := {}               # id -> tile control
var _tray: HBoxContainer
var _cmp_btn: FancyButton
var _overlay: Control

func _build() -> void:
	_all = PlayerDB.all()
	set_header("BACK", return_to, "PLAYER COLLECTION · %d PLAYERS" % _all.size(), "Player collection.",
		"Every cricketer in the game. Click a card for the details, add two to compare them.")
	var bar := W.hbox(12)
	_search = W.line_edit("", "Search players", 30)
	_search.custom_minimum_size.x = 300
	_search.text_changed.connect(func(_t): _fill())
	bar.add_child(_search)
	var seg := W.Segmented.new(ROLES, 0)
	seg.picked.connect(func(i): _role = i; _fill())
	bar.add_child(seg)
	_tier = W.option(TIERS, 0)
	_tier.item_selected.connect(func(_i): _fill())
	bar.add_child(_tier)
	_sort = W.option(SORTS.map(func(x): return "SORT · " + x[0]), 0)
	_sort.custom_minimum_size.x = 230
	_sort.item_selected.connect(func(_i): _fill())
	bar.add_child(_sort)
	bar.add_child(W.spacer())
	_count = UITheme.label("", 16, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2))
	_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(_count)
	body.add_child(bar)

	var split := W.hbox(20)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for m in ["left", "top", "right", "bottom"]: pad.add_theme_constant_override("margin_" + m, 8)
	scroll.add_child(pad)
	_grid = HFlowContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	pad.add_child(_grid)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = 650
	var sb := UITheme.box(Color(0.06, 0.05, 0.065, 0.92), 6, UITheme.EDGE, 1, 16)
	sb.border_width_top = 3
	sb.border_color = UITheme.GOLD
	side.add_theme_stylebox_override("panel", sb)
	split.add_child(side)
	var sv := W.vbox(14)
	side.add_child(W.margin(sv, 22))
	_detail = W.vbox(12)
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sv.add_child(_detail)
	sv.add_child(W.divider())
	sv.add_child(UITheme.label("COMPARE", 15, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 3)))
	var tray_row := W.hbox(12)
	_tray = W.hbox(10)
	_tray.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tray_row.add_child(_tray)
	_cmp_btn = W.small_button("COMPARE  →", _open_compare, true)
	tray_row.add_child(_cmp_btn)
	sv.add_child(tray_row)
	_fill()
	var first: Array = _visible()
	if first.size(): _pick(first[0], false)
	_refresh_tray()

# ------------------------------------------------------------------ list
func _visible() -> Array:
	var q := _search.text.strip_edges().to_lower()
	var tier := _tier.selected
	var out := _all.filter(func(p):
		if q != "" and not String(p.name).to_lower().contains(q): return false
		if _role > 0 and p.role != ROLE_OF[ROLES[_role]]: return false
		if tier == 1 and not p.f1: return false
		if tier >= 2 and PlayerDB.category(p) != TIERS[tier]: return false
		return true)
	var key: String = SORTS[_sort.selected][1]
	if key == "name": out.sort_custom(func(a, b): return String(a.name) < String(b.name))
	else: out.sort_custom(func(a, b): return float(a[key]) > float(b[key]) if float(a[key]) != float(b[key]) else String(a.name) < String(b.name))
	return out

func _fill() -> void:
	for c in _grid.get_children(): c.queue_free()
	_tiles.clear()
	var list := _visible()
	_count.text = "%d SHOWN" % list.size()
	if list.is_empty():
		_grid.add_child(UITheme.label("No players match these filters.", 18, UITheme.MUTED))
		return
	for i in list.size():
		var t := _tile(list[i])
		_grid.add_child(t)
		# fade in a few rows at a time (fade, not slide: the flow container places them)
		t.modulate.a = 0.0
		t.create_tween().tween_property(t, "modulate:a", 1.0, 0.25 / FX.spd()).set_delay(minf(i, 30) * 0.012 / FX.spd())

func _tile(p: Dictionary) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = TILE
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	holder.tooltip_text = "%s · %s · OVR %d" % [p.name, p.role, int(p.overall)]
	var t := SquadView.player_tile(p, TILE, false)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in t.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(t)
	var ring := Control.new()
	ring.size = TILE
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.draw.connect(func():
		var on: bool = _picked.get("id", "") == p.id
		var cmp := _compare.any(func(x): return x.id == p.id)
		if on: ring.draw_style_box(UITheme.box(Color.TRANSPARENT, 5, Color(1.6, 0.35, 0.42), 3), Rect2(Vector2(-3, -3), TILE + Vector2(6, 6)))
		if cmp:
			ring.draw_circle(Vector2(TILE.x - 14, 14), 11, UITheme.GOLD)
			ring.draw_string(UITheme.heading(700), Vector2(TILE.x - 25, 20), "VS", HORIZONTAL_ALIGNMENT_CENTER, 22, 13, Color.WHITE))
	holder.add_child(ring)
	holder.pivot_offset = TILE / 2
	holder.mouse_entered.connect(func():
		AudioManager.play("ui_hover")
		holder.z_index = 2
		holder.create_tween().tween_property(holder, "scale", Vector2(1.07, 1.07), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	holder.mouse_exited.connect(func():
		holder.z_index = 0
		holder.create_tween().tween_property(holder, "scale", Vector2.ONE, 0.14))
	holder.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT: _pick(p)
			elif e.button_index == MOUSE_BUTTON_RIGHT: _toggle_compare(p))
	_tiles[p.id] = ring
	return holder

func _redraw_rings() -> void:
	for r in _tiles.values():
		if is_instance_valid(r): r.queue_redraw()

# ------------------------------------------------------------------ detail
func _pick(p: Dictionary, sound := true) -> void:
	if sound: AudioManager.play("card_reveal")
	_picked = p
	_redraw_rings()
	for c in _detail.get_children(): c.queue_free()
	var top := W.hbox(18)
	var card := PlayerCard.create(p)
	card.interactive = false
	var hold := Control.new()        # plain holder: the card animates its own position
	hold.custom_minimum_size = PlayerCard.SIZE
	hold.add_child(card)
	top.add_child(hold)
	card.animate_in(0.0, Vector2(0, 30))
	var info := W.vbox(6)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rar := UITheme.rarity(p)
	info.add_child(W.tag(("STAR LOT · " if p.f1 else "") + rar.name, rar.a, 14))
	var nm := UITheme.label(String(p.name).to_upper(), 30, Color.WHITE, UITheme.heading(700))
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	info.add_child(nm)
	info.add_child(UITheme.label("%s · %s" % [p.role, p.style], 16, UITheme.SILVER))
	info.add_child(UITheme.label(String(p.bowl), 15, UITheme.MUTED))
	info.add_child(UITheme.label("BASE PRICE  " + CricketRules.format_currency(int(p.price)), 18, UITheme.TEXT, UITheme.heading(700)))
	var traits := CardInspector.job_traits(p)
	info.add_child(UITheme.label("STRENGTHS", 14, UITheme.GREEN, UITheme.spaced(UITheme.heading(700), 2)))
	for t in traits.slice(0, 3): info.add_child(_trait_row(t[0], t[1], UITheme.GREEN))
	info.add_child(UITheme.label("WEAKNESSES", 14, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 2)))
	var weak := traits.filter(func(t): return t[1] < 78).slice(-2)
	weak.reverse()
	if weak.is_empty(): info.add_child(UITheme.label("None for the role", 15, UITheme.MUTED))
	for t in weak: info.add_child(_trait_row(t[0], t[1], UITheme.GOLD_LIGHT))
	top.add_child(info)
	_detail.add_child(top)
	var btns := W.hbox(10)
	btns.add_child(W.small_button("FULL CARD", func(): CardInspector.open(self, p)))
	var in_cmp := _compare.any(func(x): return x.id == p.id)
	btns.add_child(W.small_button("REMOVE FROM COMPARE" if in_cmp else "ADD TO COMPARE", func(): _toggle_compare(p)))
	var sales := Career.sales_of(p.name)
	if sales.size():
		btns.add_child(UITheme.label("BOUGHT %d× IN YOUR AUCTIONS" % sales.size(), 14, UITheme.SILVER, UITheme.display))
	_detail.add_child(btns)

func _trait_row(label: String, v: int, col: Color) -> Control:
	var h := W.hbox(8)
	var l := UITheme.label(label.to_upper(), 14, UITheme.TEXT, UITheme.display)
	l.custom_minimum_size.x = 112
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 100
	bar.value = v
	bar.custom_minimum_size = Vector2(0, 6)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UITheme.box(col, 3))
	h.add_child(bar)
	h.add_child(UITheme.label(str(v), 16, col, UITheme.heading(700)))
	return h

# ------------------------------------------------------------------ compare
func _toggle_compare(p: Dictionary) -> void:
	var i := -1
	for k in _compare.size():
		if _compare[k].id == p.id: i = k
	if i >= 0: _compare.remove_at(i)
	else:
		if _compare.size() >= 2: _compare.remove_at(0)
		_compare.append(p)
	AudioManager.play("ui_click")
	_refresh_tray()
	_redraw_rings()
	if not _picked.is_empty() and _picked.id == p.id: _pick(p, false)

func _refresh_tray() -> void:
	for c in _tray.get_children(): c.queue_free()
	for k in 2:
		if k < _compare.size():
			var p: Dictionary = _compare[k]
			var chip := W.tag(String(p.name).to_upper() + "  ✕", UITheme.TEXT, 14)
			chip.mouse_filter = Control.MOUSE_FILTER_STOP
			chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			chip.tooltip_text = "Remove"
			chip.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _toggle_compare(p))
			_tray.add_child(chip)
		else:
			_tray.add_child(UITheme.label("Pick a player" if k == 0 else "+ one more", 15, UITheme.MUTED))
	_cmp_btn.disabled = _compare.size() < 2

func _open_compare() -> void:
	if _compare.size() < 2: return
	AudioManager.play("whoosh", 0.9, -4.0)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.z_index = 40
	add_child(_overlay)
	var dim := FX.frosted(_overlay)
	dim.create_tween().tween_method(func(v): FX.set_frost(dim, v), 0.0, 1.0, 0.25)
	var a: Dictionary = _compare[0]
	var b: Dictionary = _compare[1]
	# absolute placement: the cards slide in by position, which a container would undo
	var ca := PlayerCard.create(a)
	ca.interactive = false
	ca.position = Vector2(210, 150)
	_overlay.add_child(ca)
	var mid := W.vbox(6)
	mid.custom_minimum_size.x = 820
	mid.position = Vector2(550, 150)
	_overlay.add_child(mid)
	var names := W.hbox(10)
	var na := UITheme.label(String(a.name).to_upper(), 30, Color.WHITE, UITheme.heading(700))
	na.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(na)
	names.add_child(UITheme.label("VS", 30, UITheme.GOLD_LIGHT, UITheme.heading(700)))
	var nb := UITheme.label(String(b.name).to_upper(), 30, Color.WHITE, UITheme.heading(700), HORIZONTAL_ALIGNMENT_RIGHT)
	nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_child(nb)
	mid.add_child(names)
	var wa := 0
	var wb := 0
	var k := 0
	for st in COMPARE:
		if not a.has(st[1]) or not b.has(st[1]): continue
		var va := int(a[st[1]])
		var vb := int(b[st[1]])
		if va > vb: wa += 1
		elif vb > va: wb += 1
		mid.add_child(_cmp_row(st[0], va, vb, k))
		k += 1
	var verdict := "DEAD EVEN" if wa == wb else ("%s WINS %d OF %d" % [String((a if wa > wb else b).name).to_upper(), maxi(wa, wb), k])
	mid.add_child(UITheme.label(verdict, 20, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 2), HORIZONTAL_ALIGNMENT_CENTER))
	var close := W.small_button("CLOSE", _close_compare)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mid.add_child(close)
	var cb := PlayerCard.create(b)
	cb.interactive = false
	cb.position = Vector2(1410, 150)
	_overlay.add_child(cb)
	ca.animate_in(0.05, Vector2(-80, 0))
	cb.animate_in(0.1, Vector2(80, 0))
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: _close_compare())

func _cmp_row(label: String, va: int, vb: int, k: int) -> Control:
	var h := W.hbox(10)
	var ca := UITheme.GREEN if va > vb else UITheme.TEXT
	var cb := UITheme.GREEN if vb > va else UITheme.TEXT
	var la := UITheme.label(str(va), 20, ca, UITheme.heading(700), HORIZONTAL_ALIGNMENT_RIGHT)
	la.custom_minimum_size.x = 44
	h.add_child(la)
	var bars := Control.new()
	bars.custom_minimum_size = Vector2(620, 30)
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t := [0.0]
	bars.draw.connect(func():
		var w := bars.size.x
		var half := w / 2 - 70
		var y := 15.0
		bars.draw_rect(Rect2(0, y - 3, half, 6), Color(1, 1, 1, 0.07))
		bars.draw_rect(Rect2(w - half, y - 3, half, 6), Color(1, 1, 1, 0.07))
		var fa: float = half * va / 100.0 * t[0]
		var fb: float = half * vb / 100.0 * t[0]
		bars.draw_rect(Rect2(half - fa, y - 3, fa, 6), ca if va > vb else Color(UITheme.SILVER, 0.6))
		bars.draw_rect(Rect2(w - half, y - 3, fb, 6), cb if vb > va else Color(UITheme.SILVER, 0.6))
		bars.draw_string(UITheme.display, Vector2(half, y + 6), label, HORIZONTAL_ALIGNMENT_CENTER, w - half * 2, 15, UITheme.SILVER))
	h.add_child(bars)
	bars.create_tween().tween_method(func(v): t[0] = v; bars.queue_redraw(), 0.0, 1.0, 0.5 / FX.spd()).set_delay((0.15 + k * 0.03) / FX.spd())
	var lb := UITheme.label(str(vb), 20, cb, UITheme.heading(700))
	lb.custom_minimum_size.x = 44
	h.add_child(lb)
	return h

func _close_compare() -> void:
	if _overlay == null: return
	AudioManager.play("ui_back")
	var o := _overlay
	_overlay = null
	var tw := o.create_tween()
	tw.tween_property(o, "modulate:a", 0.0, 0.2)
	tw.finished.connect(o.queue_free)

func _back() -> void:
	if _overlay != null:
		_close_compare()
		return
	super._back()
