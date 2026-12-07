extends ScreenBase
## "Play together." Choose a name, then host a room or join one by its code.

var _name: LineEdit
var _code: LineEdit
var _host_btn: FancyButton
var _join_btn: FancyButton
var _status: Label
var _busy := false
var _resume_btn: FancyButton
var _saved := {}

func _build() -> void:
	set_header("BACK TO HOME", "res://scenes/main_menu.tscn", "✦  PLAY TOGETHER", "Play together.", "Everyone plays on their own laptop. One person hosts, the others join with the room code.")
	var name_row := W.hbox(16)
	name_row.add_child(UITheme.label("YOUR NAME", 20, UITheme.GOLD, UITheme.display))
	_name = W.line_edit(Settings.player_name, "Type your name", 18)
	_name.custom_minimum_size.x = 420
	_name.text_changed.connect(func(_t): _refresh())
	name_row.add_child(_name)
	body.add_child(name_row)

	_saved = Net.saved_online_game()
	if not _saved.is_empty(): body.add_child(_resume_panel())

	var row := W.hbox(26)
	row.set_meta("stagger", true)
	body.add_child(row)

	var h := W.panel("Host a game", "Your laptop runs the game. You choose the settings.", "1")
	h[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(h[0])
	for line in ["You get a four-letter room code to share.", "Pick the teams, purse, overs and player pool as usual.", "Start the auction when everyone has a team and is ready."]:
		h[1].add_child(_bullet(line))
	h[1].add_child(W.spacer(false))
	_host_btn = FancyButton.make("HOST A GAME  →", true)
	_host_btn.custom_minimum_size.y = 64
	_host_btn.pressed.connect(_host)
	h[1].add_child(_host_btn)

	var j := W.panel("Join a game", "Type the code shown on the host's screen.", "2", UITheme.CYAN)
	j[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(j[0])
	_code = W.line_edit(Settings.last_room, "ROOM CODE", 4)
	_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code.add_theme_font_override("font", UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	_code.add_theme_font_size_override("font_size", 56)
	_code.custom_minimum_size.y = 96
	_code.text_changed.connect(func(t):
		var up := ""
		for ch in t.to_upper():
			if ch >= "A" and ch <= "Z": up += ch
		if up != t:
			_code.text = up
			_code.caret_column = up.length()
		_refresh())
	_code.text_submitted.connect(func(_t): if not _join_btn.disabled: _join())
	j[1].add_child(_code)
	j[1].add_child(W.spacer(false))
	_join_btn = FancyButton.make("JOIN GAME  →", true)
	_join_btn.custom_minimum_size.y = 64
	_join_btn.pressed.connect(_join)
	j[1].add_child(_join_btn)

	_status = UITheme.label("", 19, UITheme.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	body.add_child(_status)
	if not Net.has_relay():
		_status.text = "Online play isn't connected to the online service yet."
		_status.add_theme_color_override("font_color", UITheme.RED)

	Net.status_changed.connect(_on_status)
	Net.ended.connect(_on_ended)
	_refresh()
	if Net.online(): _status.text = "You're already in room %s. Leave it from the lobby first." % Net.code
	elif Net.last_end_reason != "":
		_status.text = NetSession.reason_text(Net.last_end_reason)
		_status.add_theme_color_override("font_color", UITheme.RED)
		Net.last_end_reason = ""

## The host's saved online game: open it again in the same room.
func _resume_panel() -> Control:
	var names := []
	for p in _saved.get("players", []):
		if not p.get("host", false): names.append("%s (%s)" % [p.name, Franchises.get_by_id(String(p.fid)).abbreviation])
	var where := {"auction": "the auction", "fixtures": "the season hub", "match": "a match", "lineup": "the lineups", "toss": "the toss",
		"field": "the field setup", "comparison": "the match preview", "gazette": "the Gazette", "results": "a result", "finale": "the final"}
	var pnl := W.panel("Resume your online game", "%s · ROOM %s · STOPPED AT %s" % [String(_saved.get("name", "")).to_upper(), _saved.get("code", ""),
		String(where.get(_saved.get("screen", ""), "the season")).to_upper()], "↻", UITheme.GOLD)
	var h := W.hbox(26)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pnl[1].add_child(h)
	var t := UITheme.label("With %s. Open the room again: everyone joins with the same code and gets their own team back." % (", ".join(names) if names.size() else "your friends"), 18, Color(UITheme.TEXT, 0.85))
	t.autowrap_mode = TextServer.AUTOWRAP_WORD
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	_resume_btn = FancyButton.make("RESUME ONLINE  →", true)
	_resume_btn.custom_minimum_size = Vector2(340, 64)
	_resume_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_resume_btn.pressed.connect(_resume)
	h.add_child(_resume_btn)
	return pnl[0]

func _resume() -> void:
	if not Game.load_slot(SaveManager.AUTOSAVE): return
	_busy = true
	_status.remove_theme_color_override("font_color")
	_status.text = "Opening room %s again…" % _saved.get("code", "")
	_refresh()
	Net.resume_game(_remember_name())

func _bullet(t: String) -> Control:
	var r := W.hbox(10)
	r.add_child(UITheme.label("•", 18, UITheme.GOLD))
	var l := UITheme.label(t, 17, Color(UITheme.TEXT, 0.85))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(l)
	return r

func _refresh() -> void:
	var has_name := _name.text.strip_edges() != ""
	var ok := Net.has_relay() and not _busy and not Net.online() and has_name
	_host_btn.disabled = not ok
	if _resume_btn != null: _resume_btn.disabled = not ok
	_join_btn.disabled = not ok or _code.text.length() != 4

func _remember_name() -> String:
	var n := _name.text.strip_edges()
	if n != Settings.player_name:
		Settings.player_name = n
		Settings.save()
	return n

func _host() -> void:
	_busy = true
	_status.remove_theme_color_override("font_color")
	_status.text = "Creating a room…"
	_refresh()
	Net.host_game(_remember_name())

func _join() -> void:
	_busy = true
	_status.remove_theme_color_override("font_color")
	_status.text = "Joining room %s…" % _code.text
	_refresh()
	Net.join_game(_code.text, _remember_name())

func _on_status() -> void:
	if Net.status == "lobby" and _busy:
		_busy = false
		if Net.is_host() and not Net.lobby.get("resumed", false): Game.prepare_new_season(["real"])
		if Net.is_client() and Net.code != Settings.last_room:
			Settings.last_room = Net.code
			Settings.save()
		AudioManager.play("card_reveal")
		Router.go("res://scenes/lobby.tscn")

func _on_ended(reason: String) -> void:
	_busy = false
	Net.last_end_reason = ""
	_status.text = NetSession.reason_text(reason)
	_status.add_theme_color_override("font_color", UITheme.RED)
	AudioManager.play("bid_blocked")
	FX.shake(_status, 8, 0.25)
	_refresh()
