extends NetSession
## The game's one online session (see NetSession) plus the small
## "ONLINE · ROOM KX7Q" badge shown on every screen while connected.

## The deployed relay (relay/ folder, `npx wrangler deploy`). Empty = not set up yet.
const DEFAULT_RELAY := "wss://cricket-clash-relay.cricket-clash-relay.workers.dev"
const WARN := Color("ff9f43")

var _badge: Button
var _banner: PanelContainer
var _banner_text: Label
var _banner_btn: Button
var _flash_id := 0
var _flashing := false

func relay_url() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--relay="): return a.substr(8)
	return DEFAULT_RELAY

func has_relay() -> bool:
	return relay_url() != ""

## The player's rejoin token, made once and kept in settings.
func token() -> String:
	if Settings.net_token == "":
		Settings.net_token = NetSession.new_token()
		Settings.save()
	return Settings.net_token

func host_game(who: String) -> void:
	host(relay_url(), who, token())

func join_game(room: String, who: String) -> void:
	join(relay_url(), room, who, token())

## Host: open the saved online game again (the autosave must be loaded).
func resume_game(who: String) -> void:
	resume(relay_url(), who, token())

const RESUMABLE := ["scout-distribution", "auction", "completion", "squads", "comparison", "fixtures", "lineup", "toss", "field", "match", "results", "gazette", "hq", "finale"]
## The online game in this laptop's autosave that its host can open again:
## {code, players, hostName, screen, name} or {} when there is none.
static func saved_online_game() -> Dictionary:
	if not SaveManager.has_slot(SaveManager.AUTOSAVE): return {}
	var st := SaveManager.load_state(SaveManager.AUTOSAVE)
	var o = st.get("online")
	if not (o is Dictionary) or o.is_empty() or not String(st.get("screen", "")) in RESUMABLE: return {}
	if String(st.get("tournamentId", "")) == "": return {}
	var out: Dictionary = o.duplicate(true)
	out.screen = String(st.screen)
	out.name = String(st.get("tournamentName", ""))
	out.teams = st.get("teams", []).size()
	return out

## Names of the people in the running game who are not connected right now.
func away_names() -> Array:
	var out := []
	if not lobby.get("started", false): return out
	for p in lobby.get("players", []):
		if not p.online and p.fid != "": out.append(String(p.name))
	return out

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UITheme.fonts()
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_badge = Button.new()
	_badge.focus_mode = Control.FOCUS_NONE
	_badge.add_theme_font_override("font", UITheme.display)
	_badge.add_theme_font_size_override("font_size", 15)
	_badge.add_theme_color_override("font_color", UITheme.TEXT)
	_badge.add_theme_color_override("font_hover_color", UITheme.GOLD_LIGHT)
	_badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_badge.visible = false
	_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_badge.offset_right = -24
	_badge.offset_top = 14
	_badge.pressed.connect(_open_lobby)
	layer.add_child(_badge)
	_build_banner(layer)
	player_dropped.connect(func(p): _flash("%s  (%s)  LOST CONNECTION  ·  They can rejoin with room code %s" % [String(p.name).to_upper(), _team_abbr(p.fid), code], WARN, 6.0))
	player_back.connect(func(p): _flash("%s  (%s)  IS BACK" % [String(p.name).to_upper(), _team_abbr(p.fid)], UITheme.GREEN, 3.5))
	lobby_changed.connect(_refresh_banner)
	status_changed.connect(_refresh_banner)
	Router.scene_changed.connect(func(_p): _refresh_banner())
	lobby_changed.connect(_refresh_badge)
	status_changed.connect(_refresh_badge)
	Game.state_changed.connect(func(): if is_host() and not lobby.get("started", true): sync_from_game.call_deferred())
	Router.scene_changed.connect(func(_p): _refresh_badge())
	Router.scene_changed.connect(_host_moved)
	game_event.connect(_follow_host)
	ended.connect(_on_session_ended)

const AUCTION := "res://scenes/auction.tscn"
const ONLINE := "res://scenes/online.tscn"
const LOBBY := "res://scenes/lobby.tscn"
const SCOUT := "res://scenes/scout_distribution.tscn"

## Host: tell the players where we are (they follow the match screens).
## The auction screen sends its own events.
func _host_moved(path: String) -> void:
	if not is_host() or not lobby.get("started", false) or path == AUCTION: return
	sync_extra = {}
	var tid := String(Game.state.get("tournamentId", ""))
	send_event("goto", {path = path, eds = Career.editions(tid) if tid != "" else []})

## Player: follow the host. The auction and the match screens (from the
## pre-match analysis to the last ball) are shared; everything else - the
## hub, the Gazette, squads - each laptop browses on its own.
func _follow_host(e: String, p: Dictionary) -> void:
	if not is_client(): return
	var here := Router.current_path
	var path := String(p.get("path", ""))
	var in_match: bool = Game.state.get("activeMatch") is Dictionary and not (Game.state.activeMatch as Dictionary).is_empty()
	# the host is back in the lobby (opening a saved game again): wait there
	if (e == "goto" or e == "sync") and path == LOBBY:
		if here != LOBBY: _go(LOBBY)
		return
	# Scout Mode: everyone opens their secret card before the auction
	var sc = Game.state.get("scout")
	if e in ["goto", "sync", "scout"] and sc is Dictionary and sc.get("enabled", false)             and (sc.get("assignments", []) as Array).size() and not sc.get("distributionComplete", false):
		if here != SCOUT: _go(SCOUT)
		return
	if Game.state.get("screen", "") == "auction" or path == AUCTION:
		if here != AUCTION: _go(AUCTION)
		return
	if e != "goto" and e != "sync": return
	if path in MatchNet.FLOW and in_match:
		# a rejoin reloads the screen so it shows the game as it is now
		if here != path or e == "sync": _go(path)
		return
	var scene := get_tree().current_scene
	var stays: bool = scene != null and scene.has_method("net_stay") and scene.net_stay()
	if here in MatchNet.FLOW and not stays: _go(MatchNet.HUB)
	elif here in [ONLINE, LOBBY, ""] and Game.state.get("teams", []).size(): _go(MatchNet.HUB)

var _want := ""
## Change screen; if a screen change is still running, try again shortly
## (only the latest wish counts).
func _go(path: String) -> void:
	_want = path
	if Router._busy:
		get_tree().create_timer(0.25).timeout.connect(func(): if _want == path: _go(path))
		return
	_want = ""
	Router.go(path)

## Player: the host closed the game (or we lost it) while playing. The
## auction and the lobby say so themselves; any other screen goes back to
## Play Together.
func _on_session_ended(reason: String) -> void:
	if not ended_in_game: return
	var here := Router.current_path
	if here in [AUCTION, ONLINE, LOBBY]: return
	var scene := get_tree().current_scene
	if scene is Control: W.toast(scene, NetSession.reason_text(reason), UITheme.RED, 3.0, true)
	get_tree().create_timer(1.8).timeout.connect(func(): if Router.current_path == here: Router.go(ONLINE))

func _refresh_badge() -> void:
	if _badge == null: return
	var on_lobby := Router.current_path == "res://scenes/lobby.tscn"
	# the match screen shows the room in its own live strip (the badge would
	# cover its buttons)
	_badge.visible = online() and not on_lobby and Router.current_path != "res://scenes/match.tscn"
	if not _badge.visible: return
	var n := 0
	for p in lobby.get("players", []):
		if p.online: n += 1
	var txt := "●  ONLINE · ROOM %s · %d IN" % [code, n]
	var away := away_names().size()
	if away > 0: txt += " · %d AWAY" % away
	var col := UITheme.GREEN if away == 0 else UITheme.GREEN.lerp(WARN, 0.6)
	if status == "reconnecting":
		txt = "●  RECONNECTING… · ROOM %s" % code
		col = WARN
	elif is_client() and not lobby.get("hostOnline", true):
		txt = "●  HOST DISCONNECTED · ROOM %s" % code
		col = WARN
	elif not lobby.get("started", false):
		txt += "  ·  OPEN LOBBY"
	_badge.text = txt
	for st in ["normal", "hover", "pressed"]:
		var sb := UITheme.box(Color(0.04, 0.048, 0.065, 0.9) if st == "normal" else Color(0.063, 0.075, 0.103, 0.95), 20, Color(col, 0.7 if st == "normal" else 1.0), 1)
		sb.content_margin_left = 20; sb.content_margin_right = 20
		sb.content_margin_top = 7; sb.content_margin_bottom = 7
		_badge.add_theme_stylebox_override(st, sb)
	_badge.add_theme_color_override("font_color", col.lerp(UITheme.TEXT, 0.35))
	_badge.reset_size()

func _open_lobby() -> void:
	if online() and not lobby.get("started", false): Router.go("res://scenes/lobby.tscn")

# ------------------------------------------------------------------ drop / return banner
func _build_banner(layer: CanvasLayer) -> void:
	_banner = PanelContainer.new()
	_banner.visible = false
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 10
	_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_banner)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.add_child(h)
	_banner_text = UITheme.label("", 17, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 650))
	_banner_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(_banner_text)
	_banner_btn = W.small_button("LEAVE GAME", _banner_leave)
	_banner_btn.custom_minimum_size = Vector2(0, 32)
	_banner_btn.add_theme_font_size_override("font_size", 14)
	h.add_child(_banner_btn)

static func _team_abbr(fid: String) -> String:
	return Franchises.get_by_id(fid).abbreviation if fid != "" else "NO TEAM"

func _style_banner(col: Color) -> void:
	var sb := UITheme.box(Color(0.045, 0.05, 0.068, 0.97), 14, col, 2, 16)
	sb.border_width_left = 8
	sb.content_margin_left = 24; sb.content_margin_right = 18
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	_banner.add_theme_stylebox_override("panel", sb)

func _show_banner(text: String, col: Color, button: bool) -> void:
	_banner_text.text = text
	_banner_btn.visible = button
	# the match screen has its controls in the top strip: sit just under it
	_banner.offset_top = 84 if Router.current_path == "res://scenes/match.tscn" else 10
	_style_banner(col)
	_banner.visible = true
	_banner.reset_size()

## A short message: someone dropped or came back.
func _flash(text: String, col: Color, seconds: float) -> void:
	if Router.current_path == LOBBY: return   # the lobby lists everyone itself
	_flash_id += 1
	var id := _flash_id
	_flashing = true
	_show_banner("●  " + text, col, false)
	get_tree().create_timer(seconds).timeout.connect(func():
		if id != _flash_id: return
		_flashing = false
		_refresh_banner())

## What must stay on screen: this laptop is reconnecting, or (players) the
## host is gone.
func _refresh_banner() -> void:
	if _banner == null: return
	var started: bool = online() and lobby.get("started", false)
	var here := Router.current_path
	if not started or here in [LOBBY, ONLINE]:
		if not _flashing or here == LOBBY: _banner.visible = false
		return
	if status == "reconnecting":
		_flash_id += 1
		_flashing = false
		_show_banner("●  CONNECTION LOST  ·  Reconnecting to room %s…" % code, WARN, false)
	elif is_client() and not lobby.get("hostOnline", true):
		_flash_id += 1
		_flashing = false
		_show_banner("●  THE HOST HAS DISCONNECTED  ·  The game waits for them to come back.", WARN, true)
	elif not _flashing:
		_banner.visible = false

func _banner_leave() -> void:
	leave()
	_banner.visible = false
	Router.go(ONLINE)
