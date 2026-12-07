extends ScreenBase
## Online lobby. The room code, a seat for each franchise in the host's setup,
## who is here and who is ready. The host changes settings and starts; players
## pick a team and press READY.

var _seats: GridContainer
var _players: VBoxContainer
var _settings: Label
var _code_label: Label
var _problem: Label
var _start: FancyButton
var _ready_btn: FancyButton
var _host_bar: Control
var _started_panel: Control
var _leaving := false

func _resumed() -> bool:
	return bool(Net.lobby.get("resumed", false))

func _build() -> void:
	var hosting := Net.is_host()
	var tag := "✦  PLAY TOGETHER · %s" % ("YOU ARE HOSTING" if hosting else "HOSTED BY %s" % String(Net.lobby.get("hostName", "")).to_upper())
	if _resumed():
		set_header("LEAVE GAME", "", tag + " · RESUMING A SAVED GAME", "Welcome back.",
			"Everyone rejoins with this room code and gets their own team back. The game carries on from where it was saved.")
	else:
		set_header("LEAVE GAME", "", tag, "Pick your team.", "Click a franchise to take it. Everyone needs a team before the auction starts.")
	var row := W.hbox(26)
	row.set_meta("stagger", true)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)

	var left := W.vbox(16)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.7
	row.add_child(left)
	_seats = GridContainer.new()
	_seats.columns = 3
	_seats.add_theme_constant_override("h_separation", 16)
	_seats.add_theme_constant_override("v_separation", 16)
	left.add_child(_seats)
	_settings = UITheme.label("", 17, UITheme.SILVER, UITheme.display)
	_settings.autowrap_mode = TextServer.AUTOWRAP_WORD
	left.add_child(_settings)

	var right := W.panel("Room code", "Friends join from PLAY TOGETHER → JOIN.", "", UITheme.CYAN)
	var rp: PanelContainer = right[0]
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rp)
	var v: VBoxContainer = right[1]
	_code_label = UITheme.label(Net.code, 96, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_code_label)
	v.add_child(W.divider())
	v.add_child(UITheme.label("PLAYERS", 16, UITheme.GOLD, UITheme.display))
	_players = W.vbox(8)
	v.add_child(_players)
	v.add_child(W.spacer(false))
	_problem = UITheme.label("", 16, UITheme.MUTED)
	_problem.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_problem)
	if hosting:
		_host_bar = W.vbox(10)
		if not _resumed(): _host_bar.add_child(W.small_button("GAME SETTINGS", _open_settings))
		_start = FancyButton.make("CONTINUE THE GAME  →" if _resumed() else "START THE AUCTION  →", true)
		_start.custom_minimum_size.y = 64
		_start.pressed.connect(_start_game)
		_host_bar.add_child(_start)
		v.add_child(_host_bar)
	else:
		_ready_btn = FancyButton.make("I'M READY", true)
		_ready_btn.custom_minimum_size.y = 64
		_ready_btn.pressed.connect(_toggle_ready)
		v.add_child(_ready_btn)

	Net.lobby_changed.connect(_refresh)
	Net.status_changed.connect(_refresh)
	Net.ended.connect(_on_ended)
	Net.started.connect(_on_started)
	if hosting: Net.sync_from_game()
	_refresh()

# ------------------------------------------------------------------ view
func _refresh() -> void:
	if not is_inside_tree() or _leaving: return
	var L: Dictionary = Net.lobby
	if L.is_empty(): return
	var me = Net.me()
	var mine: String = me.fid if me != null else ""
	for c in _seats.get_children(): c.queue_free()
	for fid in L.get("seats", []): _seats.add_child(_seat_card(fid, mine))
	_seats.columns = 3 if L.seats.size() > 4 else 2
	for c in _players.get_children(): c.queue_free()
	for p in L.get("players", []): _players.add_child(_player_row(p))
	var s: Dictionary = L.get("settings", {})
	if not s.is_empty():
		_settings.text = "%d TEAMS  ·  SQUADS OF %d  ·  %s PURSE  ·  %d OVERS  ·  %d PLAYERS IN THE POOL%s" % [s.teams, s.squadSize,
			CricketRules.format_currency(int(s.purse)), s.overs, s.pool, "  ·  SCOUT MODE" if s.scoutMode else ""]
	_problem.remove_theme_color_override("font_color")
	if Net.status == "reconnecting":
		_problem.text = "Connection lost. Reconnecting…"
		_problem.add_theme_color_override("font_color", Net.WARN)
	elif Net.is_client() and not L.get("hostOnline", true):
		_problem.text = "The host has disconnected. Waiting for them to come back…"
		_problem.add_theme_color_override("font_color", Net.WARN)
	elif _resumed():
		_resumed_text(me, mine)
	elif Net.is_host():
		var why := Net.start_problem()
		_problem.text = why if why != "" else "Everyone is ready."
		if why == "": _problem.add_theme_color_override("font_color", UITheme.GREEN)
		_start.disabled = why != "" or Net.status != "lobby"
	else:
		var is_ready: bool = me != null and me.ready
		_ready_btn.disabled = mine == "" or Net.status != "lobby"
		_ready_btn.text = "NOT READY" if is_ready else "I'M READY"
		_problem.text = "Pick a team first." if mine == "" else ("Waiting for %s to start the auction." % L.get("hostName", "the host") if is_ready else "Press I'M READY when you're set.")
	if L.get("started", false) and Net.is_client() and not _resumed(): _show_started()

func _seat_card(fid: String, mine: String) -> Control:
	var f := Franchises.get_by_id(fid)
	var col := Color(f.color)
	var holder = Net.seat_owner(fid)
	var is_mine := fid == mine
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(0, 150)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UITheme.box(Color(col, 0.18) if holder != null else Color(0.049, 0.059, 0.08, 0.82), 18,
		UITheme.GOLD_LIGHT if is_mine else (col * 1.2 if holder != null else Color(1, 1, 1, 0.1)), 3 if is_mine else 1, 12)
	sb.border_width_left = 6
	p.add_theme_stylebox_override("panel", sb)
	var h := W.hbox(16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(W.margin(h, 18))
	h.add_child(W.crest(f.abbreviation, col, 70))
	var t := W.vbox(4)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := UITheme.label(f.name.to_upper(), 18, UITheme.TEXT, UITheme.display)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD
	t.add_child(nm)
	var take_over := _resumed() and Net.is_client() and mine == ""
	if holder == null:
		t.add_child(UITheme.label("OPEN · CLICK TO TAKE" if take_over or not _resumed() else "NOBODY", 15, UITheme.MUTED, UITheme.display))
	else:
		var who: String = ("YOU" if is_mine else String(holder.name).to_upper())
		t.add_child(UITheme.label(who, 24, UITheme.GOLD_LIGHT if is_mine else UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		var state := "OFFLINE" if not holder.online else ("HOST" if holder.host else ("READY" if holder.ready else "NOT READY"))
		if _resumed():
			state = "HOST" if holder.host else ("BACK IN" if holder.online else ("NOT BACK YET · CLICK TO TAKE OVER" if take_over else "NOT BACK YET"))
		var sc := UITheme.MUTED if not holder.online else (UITheme.GREEN if holder.ready or holder.host else Net.WARN)
		t.add_child(UITheme.label(state, 14, sc, UITheme.display))
	h.add_child(t)
	var can_take: bool = holder == null and not Net.lobby.get("started", false)
	if _resumed(): can_take = Net.is_client() and mine == "" and (holder == null or not holder.online)
	if _resumed() and is_mine: is_mine = false   # no standing up in a game already played
	if can_take or is_mine:
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.tooltip_text = "Stand up from this team" if is_mine else "Take this team"
		p.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				AudioManager.play("ui_back" if is_mine else "card_reveal")
				Net.ask_claim("" if is_mine else fid))
	return p

func _player_row(pl: Dictionary) -> Control:
	var r := W.hbox(10)
	var dot := UITheme.label("●", 14, UITheme.GREEN if pl.online else UITheme.MUTED)
	r.add_child(dot)
	var nm := UITheme.label(String(pl.name) + ("  (you)" if pl.token == Net.my_token else ""), 19, UITheme.TEXT if pl.online else UITheme.MUTED, UITheme.weight("res://assets/fonts/Inter.ttf", 650))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	r.add_child(nm)
	var team := "—"
	if pl.fid != "": team = Franchises.get_by_id(pl.fid).abbreviation
	r.add_child(UITheme.label(team, 16, UITheme.SILVER, UITheme.display))
	var tag := "HOST" if pl.host else ("OFFLINE" if not pl.online else ("READY" if pl.ready else "WAITING"))
	if _resumed() and not pl.host: tag = ("BACK IN" if pl.fid != "" else "NO TEAM") if pl.online else "NOT BACK"
	var tc := UITheme.GOLD if pl.host else (UITheme.MUTED if not pl.online else (UITheme.GREEN if pl.ready else UITheme.MUTED))
	var tl := UITheme.label(tag, 14, tc, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT)
	tl.custom_minimum_size.x = 84
	r.add_child(tl)
	if Net.is_host() and not pl.host and not Net.lobby.get("started", false):
		var k := W.small_button("REMOVE", func(): Net.kick(pl.token))
		k.custom_minimum_size = Vector2(0, 34)
		k.add_theme_font_size_override("font_size", 13)
		r.add_child(k)
	return r

## Resumed game: who is back, and what happens next.
func _resumed_text(me, mine: String) -> void:
	var seats: Array = Net.lobby.get("seats", [])
	var back := 0
	var missing := []
	for fid in seats:
		var o = Net.seat_owner(fid)
		if o != null and o.online: back += 1
		elif o != null: missing.append(String(o.name))
	if Net.is_host():
		_start.disabled = Net.status != "lobby"
		if missing.is_empty():
			_problem.text = "Everyone is back. Continue when you're ready."
			_problem.add_theme_color_override("font_color", UITheme.GREEN)
		else:
			_problem.text = "%d of %d teams are back. Waiting for %s. You can also continue now: they can rejoin later, and you can decide for them when it's their turn." % [back, seats.size(), ", ".join(missing)]
	else:
		_ready_btn.visible = false
		if mine == "":
			_problem.text = "This game is being resumed. Click a team whose player isn't back (marked NOT BACK YET) to play it from this laptop."
		else:
			_problem.text = "You're back in as %s. Waiting for %s to continue the game." % [Franchises.get_by_id(mine).name, Net.lobby.get("hostName", "the host")]
			_problem.add_theme_color_override("font_color", UITheme.GREEN)

func _show_started() -> void:
	if _started_panel != null: return
	_started_panel = Control.new()
	_started_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_started_panel.z_index = 30
	add_child(_started_panel)
	FX.frosted(_started_panel)
	var pnl := W.panel("The auction has started", "HOSTED BY %s" % String(Net.lobby.get("hostName", "")).to_upper())
	var p: PanelContainer = pnl[0]
	p.custom_minimum_size = Vector2(760, 0)
	_started_panel.add_child(p)
	var msg := UITheme.label("Taking you to the game… You play for your own team from this laptop.", 19, Color(UITheme.TEXT, 0.85))
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD
	pnl[1].add_child(msg)
	var me = Net.me()
	if me != null and me.fid != "":
		pnl[1].add_child(UITheme.label("YOUR TEAM: %s" % Franchises.get_by_id(me.fid).name.to_upper(), 20, UITheme.GOLD_LIGHT, UITheme.display))
	pnl[1].add_child(W.small_button("LEAVE GAME", _leave))
	await get_tree().process_frame
	p.position = (Vector2(1920, 1080) - p.size) / 2

# ------------------------------------------------------------------ actions
func _toggle_ready() -> void:
	var me = Net.me()
	if me == null: return
	AudioManager.play("ui_click")
	Net.ask_ready(not me.ready)

func _open_settings() -> void:
	Router.go("res://scenes/setup.tscn")

func _start_game() -> void:
	if _resumed():
		Net.continue_resumed()
		AudioManager.play("hammer")
		Router.go(Router.SCREENS.get(String(Game.state.get("screen", "")), MatchNet.HUB))
		return
	var why := Net.start_problem()
	if why != "":
		W.toast(self, why, UITheme.RED)
		return
	Net.apply_names_to_game()
	var r := Game.launch_season()
	if r.error != "":
		W.toast(self, r.error, UITheme.RED)
		return
	Net.announce_start()
	Router.go(r.path)

func _on_started() -> void:
	if Net.is_client(): _refresh()

func _on_ended(reason: String) -> void:
	if _leaving: return
	_leaving = true
	W.toast(self, NetSession.reason_text(reason), UITheme.RED, 3.0)
	await get_tree().create_timer(1.6).timeout
	Router.go("res://scenes/online.tscn")

func _back() -> void:
	_leave()

func _leave() -> void:
	_leaving = true
	Net.leave()
	AudioManager.play("ui_back")
	Router.go("res://scenes/online.tscn")
