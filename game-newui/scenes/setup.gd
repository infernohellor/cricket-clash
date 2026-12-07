extends ScreenBase
## "Set the stage." Game settings + key assignment (original setup screen).

var _teams: W.Stepper
var _size: W.Stepper
var _size_seg: W.Segmented
var _purse: SpinBox
var _purse_note: Label
var _req_boxes := {}
var _req_status: Label
var _team_summary: GridContainer
var _overs: W.Segmented
var _mode_btn: FancyButton
var _mode_note: Label
var _keys_grid: GridContainer
var _key_error: Label
var _pool_summary: Label
var _pool_warning: Label
var _enter: FancyButton
var _listening = null   # {team, kind, button}

func _build() -> void:
	Game.state.screen = "setup"
	set_header("BACK TO HOME", "res://scenes/main_menu.tscn", "⚙  GAME CONFIGURATION", "Set the stage.", "One keyboard. All the action. Make it your auction.")
	var row := W.hbox(22)
	row.set_meta("stagger", true)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	row.add_child(_settings_panel())
	row.add_child(_keys_panel())
	Game.state_changed.connect(_refresh)
	_refresh()

# ------------------------------------------------------------------ panel 01
func _settings_panel() -> Control:
	var pnl := W.panel("Game settings", "Configure your season", "01")
	var p: PanelContainer = pnl[0]
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = 1.15
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pnl[1].add_child(scroll)
	var v := W.vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var c := Game.cfg()
	_teams = W.Stepper.new(c.teamCount)
	_teams.step.connect(func(d): Game.configure_count(Game.cfg().teamCount + d))
	v.add_child(W.setting_row("Number of teams", "Gather 2 to 6 players", _teams))
	v.add_child(W.divider())
	_purse = SpinBox.new()
	_purse.min_value = 1; _purse.max_value = 1300; _purse.step = 0.5
	_purse.suffix = "crore"
	_purse.custom_minimum_size = Vector2(190, 46)
	_purse.get_line_edit().add_theme_font_size_override("font_size", 20)
	_purse.value_changed.connect(func(val): Game.set_purse_crore(val))
	v.add_child(W.setting_row("Starting purse", "₹ crore per franchise", _purse))
	v.add_child(W.divider())
	var sz := W.hbox(14)
	_size = W.Stepper.new(c.squadSize)
	_size.step.connect(func(d): Game.configure_size(Game.cfg().squadSize + d))
	sz.add_child(_size)
	_size_seg = W.Segmented.new(Game.SIZE_OPTIONS, Game.SIZE_OPTIONS.find(c.squadSize))
	_size_seg.picked.connect(func(i): Game.configure_size(Game.SIZE_OPTIONS[i]))
	sz.add_child(_size_seg)
	v.add_child(W.setting_row("Squad size", "Players on each team", sz))
	# role requirements
	var req := W.vbox(8)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.03), 12, Color(1, 1, 1, 0.06), 1))
	box.add_child(W.margin(req, 16))
	v.add_child(box)
	var req_title := UITheme.label("", 14, UITheme.GOLD, UITheme.display)
	req_title.name = "ReqTitle"
	req.add_child(req_title)
	var rr := W.hbox(14)
	req.add_child(rr)
	for role in CricketRules.ROLES:
		var cell := W.vbox(4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(UITheme.label(("Wicketkeepers" if role == "Wicketkeeper" else role + "s").to_upper(), 13, UITheme.ROLE_COLORS[role], UITheme.display))
		var sb := SpinBox.new()
		sb.min_value = 0; sb.max_value = 25
		sb.custom_minimum_size = Vector2(110, 44)
		sb.get_line_edit().add_theme_font_size_override("font_size", 20)
		sb.value_changed.connect(func(val): Game.set_requirement(role, int(val)))
		cell.add_child(sb)
		_req_boxes[role] = sb
		rr.add_child(cell)
	_req_status = UITheme.label("", 15, UITheme.GREEN)
	req.add_child(_req_status)
	_team_summary = GridContainer.new()
	_team_summary.columns = 2
	_team_summary.add_theme_constant_override("h_separation", 24)
	_team_summary.add_theme_constant_override("v_separation", 4)
	req.add_child(_team_summary)
	v.add_child(W.divider())
	_overs = W.Segmented.new(["5 OVERS", "10 OVERS", "20 OVERS"], [5, 10, 20].find(c.overs))
	_overs.picked.connect(func(i): Game.cfg().overs = [5, 10, 20][i])
	v.add_child(W.setting_row("Match format", "Overs per innings", _overs))
	v.add_child(W.divider())
	_mode_btn = FancyButton.make("NORMAL MODE · ON")
	_mode_btn.custom_minimum_size.x = 240
	_mode_btn.pressed.connect(func():
		if not Game.toggle_scout_mode(): W.toast(self, "Mode is locked after tournament setup.", UITheme.RED)
		else:
			AudioManager.play("card_reveal" if Game.cfg().scoutMode else "ui_confirm")
			FX.pop(_mode_btn, 1.15))
	var mode_row := W.setting_row("Optional special mode", "", _mode_btn)
	_mode_note = mode_row.get_child(0).get_child(1)
	v.add_child(mode_row)
	_purse_note = UITheme.label("", 16, UITheme.SILVER)
	_purse_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	var note_box := PanelContainer.new()
	note_box.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.GOLD, 0.07), 10, Color(UITheme.GOLD, 0.25), 1))
	note_box.add_child(W.margin(_purse_note, 14))
	v.add_child(note_box)
	return p

# ------------------------------------------------------------------ panel 02
func _keys_panel() -> Control:
	var pnl := W.panel("Key assignment", "Every player gets a bid and pass key", "02", UITheme.CYAN)
	var p: PanelContainer = pnl[0]
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = pnl[1]
	_keys_grid = GridContainer.new()
	_keys_grid.columns = 2
	_keys_grid.add_theme_constant_override("h_separation", 14)
	_keys_grid.add_theme_constant_override("v_separation", 14)
	v.add_child(_keys_grid)
	var hint := UITheme.label("Select BID or PASS, then press a unique letter or number. Defaults: Q/A · W/S · E/D · R/F · U/J · I/K.", 15, UITheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(hint)
	_key_error = UITheme.label("", 15, UITheme.RED)
	_key_error.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_key_error)
	var btns := W.hbox(12)
	btns.add_child(W.small_button("RESET TO DEFAULT", func(): Game.reset_keys(); _key_error.text = ""; AudioManager.play("ui_confirm")))
	btns.add_child(W.small_button("TEST CONTROLS", func(): Router.go("res://scenes/controls.tscn")))
	v.add_child(btns)
	v.add_child(W.spacer(false))
	var sum := PanelContainer.new()
	sum.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.03), 12, Color(1, 1, 1, 0.06), 1))
	var sv := W.vbox(4)
	sum.add_child(W.margin(sv, 16))
	sv.add_child(UITheme.label("AUCTION POOL SUMMARY", 14, UITheme.GOLD, UITheme.display))
	_pool_summary = UITheme.label("", 15, UITheme.SILVER)
	sv.add_child(_pool_summary)
	_pool_warning = UITheme.label("", 15, Color("ff9b5e"))
	sv.add_child(_pool_warning)
	v.add_child(sum)
	_enter = FancyButton.make("ENTER THE AUCTION  →", true)
	_enter.custom_minimum_size.y = 64
	_enter.add_theme_font_size_override("font_size", 24)
	_enter.pressed.connect(_begin_auction)
	v.add_child(_enter)
	return p

func _key_card(i: int) -> Control:
	var c := Game.cfg()
	var f: Dictionary = Game.seat_franchise(i)
	var col := Color(f.color)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UITheme.box(Color(col, 0.08), 14, Color(col, 0.45), 1)
	sb.border_width_left = 4
	p.add_theme_stylebox_override("panel", sb)
	var h := W.hbox(12)
	p.add_child(W.margin(h, 12))
	var left := W.vbox(2)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := W.hbox(8)
	top.add_child(W.crest(f.abbreviation, col, 34))
	top.add_child(UITheme.label("PLAYER %d" % (i + 1), 19, UITheme.TEXT, UITheme.display))
	left.add_child(top)
	left.add_child(UITheme.label(f.name, 13, UITheme.MUTED))
	h.add_child(left)
	for kind in 2:
		var kc := W.keycap(c.keyMap[i][kind], "BID" if kind == 0 else "PASS")
		kc.custom_minimum_size = Vector2(80, 76)
		kc.pressed.connect(_listen.bind(i, kind, kc))
		h.add_child(kc)
	return p

func _listen(team: int, kind: int, btn: Button) -> void:
	if _listening:
		_listening.button.set_meta("listening", false)
		_listening.button.queue_redraw()
	_listening = {team = team, kind = kind, button = btn}
	btn.set_meta("listening", true)
	btn.queue_redraw()
	_key_error.text = ""
	AudioManager.play("ui_click")

func _input(e: InputEvent) -> void:
	if _listening == null or not (e is InputEventKey) or not e.pressed or e.echo: return
	get_viewport().set_input_as_handled()
	var b: Button = _listening.button
	if e.keycode == KEY_ESCAPE:
		b.set_meta("listening", false); b.queue_redraw(); _listening = null
		return
	var ch := String.chr(e.unicode) if e.unicode > 31 else OS.get_keycode_string(e.keycode).to_lower()
	var err := Game.assign_key(_listening.team, _listening.kind, ch)
	if err != "":
		_key_error.text = err
		AudioManager.play("bid_blocked")
		FX.shake(b, 6, 0.25)
		return
	b.set_meta("listening", false)
	b.set_meta("key", ch.to_lower())
	W.keycap_flash(b)
	AudioManager.play("bid")
	_listening = null

# ------------------------------------------------------------------ refresh / actions
func _refresh() -> void:
	var c := Game.cfg()
	_teams.set_value(c.teamCount)
	_size.set_value(c.squadSize)
	_size_seg.set_selected(Game.SIZE_OPTIONS.find(c.squadSize))
	_purse.set_value_no_signal(c.purse / 100.0)
	_overs.set_selected([5, 10, 20].find(c.overs))
	for role in CricketRules.ROLES:
		_req_boxes[role].max_value = c.squadSize
		_req_boxes[role].set_value_no_signal(c.requirements[role])
	(find_child("ReqTitle", true, false) as Label).text = "SQUAD ROLE REQUIREMENTS · %d PLAYERS" % c.squadSize
	var ok := Game.requirements_valid()
	_req_status.text = "✓  Requirements match the squad size." if ok else "Role counts must total %d. Current total: %d." % [c.squadSize, Game.requirements_total()]
	_req_status.add_theme_color_override("font_color", UITheme.GREEN if ok else UITheme.RED)
	for ch in _team_summary.get_children(): ch.queue_free()
	var r: Dictionary = c.requirements
	var line := "%d bat · %d WK · %d AR · %d bowl" % [r.Batter, r.Wicketkeeper, r["All-rounder"], r.Bowler]
	for i in c.teamCount:
		var l := UITheme.label("TEAM %d · %s   %s" % [i + 1, Game.seat_franchise(i).abbreviation, line], 13, UITheme.MUTED, UITheme.display)
		_team_summary.add_child(l)
	var scout: bool = c.scoutMode
	_mode_btn.text = "SCOUT MODE · ON" if scout else "NORMAL MODE · ON"
	_mode_btn.primary = false
	_mode_btn.add_theme_color_override("font_color", UITheme.GOLD_LIGHT if scout else UITheme.TEXT)
	_mode_btn.disabled = Game.state.tournamentId != ""
	_mode_note.text = ("Scout Mode replaces Smart Spending for this tournament." if scout else "Normal Mode keeps the existing Smart Spending system.") + (" Selection is locked after tournament setup; start a new tournament to change modes." if Game.state.tournamentId != "" else "")
	_purse_note.text = "💰  Every franchise starts with the configured purse of %s. No real money is used." % CricketRules.format_currency(c.purse)
	# key cards (rebuild when the team count changes)
	if _keys_grid.get_child_count() != c.teamCount:
		for ch in _keys_grid.get_children(): ch.queue_free()
		for i in c.teamCount: _keys_grid.add_child(_key_card(i))
	var total := PlayerDB.all().size()
	_pool_summary.text = "%d available players · %d teams × %d slots = %d required players" % [total, c.teamCount, c.squadSize, c.teamCount * c.squadSize]
	_pool_warning.text = ("Pool is short by %d players; some squads may remain incomplete." % (c.teamCount * c.squadSize - total)) if total < c.teamCount * c.squadSize else ""
	_enter.disabled = not (Game.key_assignments_valid(c.keyMap, c.teamCount) and ok)

func _begin_auction() -> void:
	if not Game.requirements_valid():
		_key_error.text = "Role requirements must add up to the squad size."
		return
	Router.go("res://scenes/pool_builder.tscn")

func _back() -> void:
	if _listening: return
	Router.go("res://scenes/main_menu.tscn")
