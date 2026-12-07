class_name MatchNet
extends RefCounted
## Online matches (Phase 3). The host's laptop runs every match screen; each
## player's laptop follows it and decides only for its own team: the lineup,
## the toss call and the bat/field choice, the field, the next bowler.
##
## Host -> players events (NetSession.send_event / send_light):
##   goto {path, eds}       the host moved to a screen (players follow match screens)
##   lineup_in {team}       a team has saved its match preparation
##   toss {call}            the coin is in the air (result already in the game)
##   ball {ev, st, ns, bw, pos, spd, cp}   one delivery (light: no game attached)
##   plan {next, cur}       the bowling side picked its next bowler
##   field {cp, team}       the bowling side moved its fielders
##   pause {on}, break {}, field2 {cp}, over {result, cp, eds}
## Players -> host acts: lineup {d}, toss {call}, innings {choice},
##   field {pos}, bowler {name}.

const FLOW := ["res://scenes/comparison.tscn", "res://scenes/lineup.tscn", "res://scenes/toss.tscn",
	"res://scenes/field_setup.tscn", "res://scenes/match.tscn"]
const HUB := "res://scenes/fixtures.tscn"
## The host may decide for a player who is offline, or who has not answered
## for this long.
const STEP_IN_S := 40.0

## "" offline (one laptop decides everything), else "host" or "client".
static func mode() -> String:
	if not Net.online() or not Net.lobby.get("started", false): return ""
	return Net.role

static func mine() -> int:
	return Net.my_team() if mode() != "" else -1

## May this laptop decide for team i?
static func can(i: int) -> bool:
	return mode() == "" or (i >= 0 and i == mine())

static func team_name(i: int) -> String:
	var t: Array = Game.state.get("teams", [])
	return String(t[i].name) if i >= 0 and i < t.size() else "the other team"

## "Asha (Mumbai Indians)" - who we are waiting for.
static func who(i: int) -> String:
	var t: Array = Game.state.get("teams", [])
	if i < 0 or i >= t.size(): return "the other team"
	var p := String(t[i].get("participant", ""))
	return "%s (%s)" % [p, t[i].name] if p != "" else String(t[i].name)

## Clean a field sent by a player: only real squad members, on the ground.
static func clean_field(team: Dictionary, pos) -> Array:
	if not pos is Array: return []
	var names := {}
	for p in team.get("squad", []): names[String(p.name)] = true
	var out := []
	for f in pos:
		if not f is Dictionary or not names.has(String(f.get("player", ""))): continue
		var x := clampf(float(f.get("x", 50)), 0, 100)
		var y := clampf(float(f.get("y", 50)), 0, 100)
		var c: Dictionary = f.duplicate()
		c.x = x; c.y = y
		out.append(c)
		if out.size() >= 11: break
	return out

## The "waiting for ..." card. On the host it grows a DECIDE FOR THEM button
## once that player is offline or has been quiet for STEP_IN_S.
static func waiting(text: String, team: int, step_in := Callable()) -> Control:
	var w := Waiting.new()
	w.text = text
	w.team = team
	w.step_in = step_in
	return w

class Waiting extends PanelContainer:
	var text := ""
	var team := -1
	var step_in := Callable()
	var _t := 0.0
	var _dots: Label
	var _btn: FancyButton
	func _ready() -> void:
		add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.068, 0.093, 0.94), 16, Color(UITheme.GOLD, 0.45), 1, 18))
		var v := W.vbox(10)
		add_child(W.margin(v, 22))
		var h := W.hbox(12)
		_dots = UITheme.label("●", 22, UITheme.GOLD_LIGHT, UITheme.heading(700))
		h.add_child(_dots)
		var l := UITheme.label(text, 22, UITheme.TEXT, UITheme.heading(700))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		v.add_child(h)
		var sub := "Each team decides on its own laptop." if MatchNet.mode() != "host" or not step_in.is_valid() else "Each team decides on its own laptop. If they've gone quiet, you can decide for them."
		v.add_child(UITheme.label(sub, 15, UITheme.MUTED))
		if MatchNet.mode() == "host" and step_in.is_valid():
			_btn = W.small_button("DECIDE FOR THEM", func(): if step_in.is_valid(): step_in.call())
			_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_btn.custom_minimum_size.x = 260
			_btn.visible = false
			v.add_child(_btn)
	func _process(d: float) -> void:
		_t += d
		_dots.modulate.a = 0.45 + 0.55 * absf(sin(_t * 2.2))
		if _btn != null and not _btn.visible:
			_btn.visible = _t >= MatchNet.STEP_IN_S or not Net.team_online(team)

## Player: the menu that replaces BACK on the host's screens.
static func client_menu(parent: Control) -> void:
	for c in parent.get_children():
		if c.has_meta("net_menu"): return
	var layer := Control.new()
	layer.set_meta("net_menu", true)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 80
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cc)
	var pnl := W.panel("Online game")
	cc.add_child(pnl[0])
	pnl[0].custom_minimum_size.x = 720
	pnl[0].add_theme_stylebox_override("panel", UITheme.box(Color(0.066, 0.078, 0.106, 0.99), 18, Color(UITheme.GOLD, 0.5), 1, 24))
	var box: VBoxContainer = pnl[1]
	var l := UITheme.label("Room %s · hosted by %s. The host runs the matches; leaving gives up your team's seat until you rejoin with the code." % [Net.code, Net.lobby.get("hostName", "")], 17, UITheme.SILVER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(l)
	var h := W.hbox(14)
	h.add_child(W.small_button("BACK TO THE GAME", func(): layer.queue_free(), true))
	h.add_child(W.small_button("LEAVE GAME", func():
		Net.leave()
		AudioManager.play("ui_back")
		Router.go("res://scenes/online.tscn")))
	box.add_child(h)
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed: layer.queue_free())
	parent.add_child(layer)
	FX.pop(pnl[0], 0.9, 0.3)
