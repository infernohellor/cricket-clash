extends ScreenBase
## "Pick your side." IPL franchise draft + local player names.

var _grid: GridContainer
var _cards := {}
var _names_box: VBoxContainer
var _count_label: Label
var _start: FancyButton
var _error: Label

func _build() -> void:
	Game.state.screen = "franchises"
	set_header("BACK TO GAME SETTINGS", "res://scenes/setup.tscn", "🛡  IPL FRANCHISE DRAFT", "Pick your side.", "Select two to six IPL franchises, then give each local player their seat.")
	var row := W.hbox(22)
	row.set_meta("stagger", true)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_stretch_ratio = 1.6
	_grid.add_theme_constant_override("h_separation", 16)
	_grid.add_theme_constant_override("v_separation", 16)
	row.add_child(_grid)
	for f in Franchises.LIST: _grid.add_child(_franchise_card(f))
	var pnl := W.panel("Local players", "", "", UITheme.CYAN)
	var p: PanelContainer = pnl[0]
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(p)
	var v: VBoxContainer = pnl[1]
	_count_label = UITheme.label("", 15, UITheme.MUTED)
	v.add_child(_count_label)
	_names_box = W.vbox(10)
	v.add_child(_names_box)
	v.add_child(W.spacer(false))
	_error = UITheme.label("", 15, UITheme.RED)
	_error.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_error)
	var btns := W.vbox(10)
	btns.add_child(W.small_button("ADJUST GAME SETTINGS", func(): Router.go("res://scenes/setup.tscn")))
	_start = FancyButton.make("", true)
	_start.custom_minimum_size.y = 64
	_start.add_theme_font_size_override("font_size", 23)
	_start.pressed.connect(_launch)
	btns.add_child(_start)
	v.add_child(btns)
	_refresh(true)

func _franchise_card(f: Dictionary) -> Control:
	var col := Color(f.color)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 330)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := W.vbox(10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(W.margin(v, 16))
	var crest_holder := CenterContainer.new()
	crest_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cr := W.crest(f.abbreviation, col, 104)
	crest_holder.add_child(cr)
	v.add_child(crest_holder)
	var n := UITheme.label(f.name.to_upper(), 19, UITheme.TEXT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(n)
	v.add_child(UITheme.label(f.city.to_upper(), 12, UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	var status := UITheme.label("", 14, col.lightened(0.3), UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(status)
	p.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _toggle(f.id))
	p.mouse_entered.connect(func():
		AudioManager.play("ui_hover")
		p.pivot_offset = p.size / 2
		p.create_tween().tween_property(p, "scale", Vector2(1.04, 1.04), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))
	p.mouse_exited.connect(func(): p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.18))
	_cards[f.id] = {panel = p, status = status, color = col, crest = cr}
	return p

func _toggle(id: String) -> void:
	var ids: Array = Game.cfg().franchiseIds
	var before := ids.size()
	var was := ids.has(id)
	Game.toggle_franchise(id)
	if ids.size() == before:
		W.toast(self, "Choose between two and six IPL franchises.", UITheme.RED)
		AudioManager.play("bid_blocked")
		FX.shake(_cards[id].panel, 8, 0.25)
		return
	AudioManager.play("ui_back" if was else "card_reveal")
	if not was:
		var c: Dictionary = _cards[id]
		FX.burst(self, c.panel.get_global_rect().get_center(), c.color * 1.6, 50, "sparks")
		FX.pop(c.crest, 1.3, 0.45)
	_refresh(true)

func _refresh(rebuild_names := false) -> void:
	var c := Game.cfg()
	var ids: Array = c.franchiseIds
	for id in _cards:
		var info: Dictionary = _cards[id]
		var idx := ids.find(id)
		var on := idx >= 0
		info.status.text = ("PLAYER %d · SELECTED" % (idx + 1)) if on else "TAP TO SELECT"
		var sb := UITheme.box(Color(info.color, 0.16) if on else Color(0.049, 0.059, 0.08, 0.8), 18, info.color * 1.25 if on else Color(1, 1, 1, 0.08), 3 if on else 1, 16 if on else 8)
		info.panel.add_theme_stylebox_override("panel", sb)
		info.panel.modulate = Color.WHITE if on or ids.size() < 6 else Color(1, 1, 1, 0.55)
	_count_label.text = "%d of 6 franchise slots selected" % ids.size()
	if rebuild_names:
		for ch in _names_box.get_children(): ch.queue_free()
		for i in ids.size():
			var f := Franchises.get_by_id(ids[i])
			var r := W.hbox(12)
			r.add_child(W.crest(f.abbreviation, Color(f.color), 40))
			var t := W.vbox(2)
			t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			t.add_child(UITheme.label(f.name, 14, UITheme.MUTED, UITheme.display))
			var e := W.line_edit(c.participants[i], "Player %d" % (i + 1), 24)
			var idx := i
			e.text_changed.connect(func(txt): Game.cfg().participants[idx] = txt)
			t.add_child(e)
			r.add_child(t)
			var keys: Array = c.keyMap[i] if i < c.keyMap.size() else ["?", "?"]
			r.add_child(UITheme.label("%s / %s" % [keys[0].to_upper(), keys[1].to_upper()], 18, UITheme.GOLD, UITheme.display))
			_names_box.add_child(r)
	_start.text = ("DISTRIBUTE INTELLIGENCE  →" if c.scoutMode else "START FRANCHISE AUCTION  →")
	if Net.is_host(): _start.text = "BACK TO THE LOBBY  →"
	var keys_ok := Game.key_assignments_valid(c.keyMap, ids.size())
	_start.disabled = ids.size() < 2 or ids.size() > 6 or not keys_ok
	_error.text = "" if keys_ok else "Resolve duplicate or unusable keys before starting."

func _launch() -> void:
	if Net.is_host() and not Net.lobby.get("started", false):
		Net.sync_from_game()
		Router.go("res://scenes/lobby.tscn")
		return
	var r := Game.launch_season()
	if r.error != "":
		_error.text = r.error
		return
	Router.go(r.path)
