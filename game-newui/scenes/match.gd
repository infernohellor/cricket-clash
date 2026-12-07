extends ScreenBase
## Live match (original components/cricket-match-engine.tsx). MatchSim decides
## every ball; this screen presents it: broadcast scoreboard, pressure meter,
## free-hit badge, animated stadium, batter / bowler panels, last balls,
## commentary, replays (four, six, wide, no-ball), innings-break field setup,
## edit field, next-over bowler, pause / next ball / speed / sim to end.
## A checkpoint is saved after every ball, so CONTINUE resumes mid-match.

const BALL_GAP_MS := 450.0      # pause after a ball finishes (original: 2100 ms per ball overall)
const OVER_GAP_MS := 900.0

var s: Dictionary
var m: Dictionary
var sim: MatchSim
var speed := 1.0
var paused := false
var _now := 0.0
var _jobs: Array = []
var _token := 0
var _overlay: Control = null
var _last_replay: Dictionary = {}
var _last_event: Dictionary = {}
var _done := false
var _sim_arm := false
var _exit_arm := false
var _replay_id := 0

var _stadium: StadiumView
var _live: Label
var _bar: PanelContainer      # TV score bar
var _top: PanelContainer
var _side: PanelContainer
var _crest_box: HBoxContainer
var _team_lbl: Label
var _score_lbl: Label
var _sub_lbl: Label
var _bat_rows: Array = []
var _bowl_thumb: Control
var _bowl_name: Label
var _bowl_line: Label
var _bowl_line2: Label
var _need: Label
var _need_sub: Label
var _pressure: _Meter
var _pressure_lbl: Label
var _free_hit: Label
var _short: Label        # short-handed fielding warning
var _balls: HBoxContainer
var _over_lbl: Label
var _feed: VBoxContainer
var _worm: WormChart
var _worm_key: Label
var _wheel: WagonWheel
var _chart_btns: Array = []
var _partner: Label
var _callout: Label
var _drawn_team := -1
var _pause_btn: FancyButton
var _speed_btn: FancyButton
var _replay_btn: FancyButton
var _sim_btn: FancyButton
var _exit_btn: FancyButton
var _bowler_pick: OptionButton
var _bowler_names: Array = []
var _field_btn: FancyButton
# online (Phase 3): the host's screen plays the match, players' screens replay it
var _net := ""          # "", "host", "client"
var _mine := -1         # this laptop's team online
var _q: Array = []      # player: host events waiting for the current ball to finish

func _music() -> String: return ""
func _crowd() -> float: return 7.0

func _build() -> void:
	s = Game.state
	m = MatchFlow.am(s)
	if m.is_empty() or m.get("battingFirst") == null:
		Router.go.call_deferred("res://scenes/fixtures.tscn")
		return
	s.screen = "match"
	_net = MatchNet.mode()
	_mine = MatchNet.mine()
	# the stadium fills the screen, so the usual backdrop is switched off
	backdrop.rest()
	sim = MatchFlow.make_sim(s)
	_build_ui()
	_refresh()
	if _net != "":
		Net.lobby_changed.connect(_update_live)
		Net.status_changed.connect(_update_live)
	if _net == "host":
		Net.action.connect(_on_remote)
		# the players' screens start from this exact match (same pitch)
		if not s.get("matchCheckpoint") is Dictionary: s.matchCheckpoint = sim.to_checkpoint()
	elif _net == "client":
		Net.game_event.connect(_on_event)
		var x: Dictionary = Net.last_extra
		if x.get("path", "") == Router.current_path and x.get("paused", false): _client_pause(true)
	if sim.finished:
		_match_over()
	elif _awaiting_field2():
		_innings_break()
	elif _net == "client":
		_intro()   # the balls come from the host
	else:
		_later(1200 + _intro() * 1000.0, _deliver)

## Second innings, not a ball bowled and no field set yet.
func _awaiting_field2() -> bool:
	return sim.innings == 2 and int(sim.progress.legalBalls) == 0 and sim.progress.deliveries.is_empty() and sim.field_positions.is_empty()

## Player: stay on the result when the host moves on.
func net_stay() -> bool:
	return _done or _q.any(func(x): return x[0] == "over")

## Broadcast intro card before the first ball: THE FINAL, SEMI-FINAL n or
## MATCH n with both teams. Returns its length in seconds (0 = not shown).
func _intro() -> float:
	if sim.innings != 1 or int(sim.progress.legalBalls) != 0: return 0.0
	var fid: String = m.get("fixtureId", "")
	var tname := String(s.get("tournamentName", "")).to_upper()
	var opts := {pairs = [[int(m.home), int(m.away)]], hold = 1.1, sound = "whoosh"}
	if fid == "playoff:final":
		opts.merge({title = "THE FINAL", eyebrow = "%s · CHAMPIONSHIP" % tname, hold = 2.0, sound = "impact"}, true)
	elif fid.begins_with("playoff:semi-"):
		opts.merge({title = "SEMI-FINAL %s" % fid.substr(13), eyebrow = "%s · PLAYOFFS" % tname, hold = 1.6, sound = "impact"}, true)
	elif fid.begins_with("league:"):
		opts.merge({title = "MATCH %d" % (int(fid.substr(7)) + 1), eyebrow = "%s · LEAGUE" % tname}, true)
	else:
		opts.merge({title = "EXHIBITION", eyebrow = "FRIENDLY MATCH"}, true)
	var bf = m.get("battingFirst")
	if bf != null and int(bf) < s.teams.size():
		opts.footer = "%s bat first" % s.teams[int(bf)].name
	var b := StageBanner.show_on(self, opts)
	return b.length()

# ------------------------------------------------------------------ clock
func _later(ms: float, cb: Callable) -> void:
	_jobs.append({due = _now + ms, token = _token, cb = cb})

func _process(delta: float) -> void:
	if paused or _overlay != null and not _overlay.get_meta("runs_clock", false): return
	_now += delta * 1000.0
	var due := _jobs.filter(func(j): return j.due <= _now)
	_jobs = _jobs.filter(func(j): return j.due > _now)
	for j in due:
		if j.token == _token: j.cb.call()
	_pressure.queue_redraw()

func _cancel_jobs() -> void:
	_token += 1
	_jobs.clear()

# ------------------------------------------------------------------ build
func _build_ui() -> void:
	_stadium = StadiumView.new()
	_stadium.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stadium.finished.connect(_on_ball_done)
	_stadium.phase_changed.connect(func(ph): if ph == "fielding": _refresh())
	stage.add_child(_stadium)
	stage.move_child(_stadium, 0)
	var frame: MarginContainer = stage.get_child(1)
	for side in ["left", "right", "top", "bottom"]: frame.add_theme_constant_override("margin_" + side, 0)
	body.get_parent().add_theme_constant_override("separation", 0)
	header.visible = false
	var cols := W.hbox(0)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(cols)
	var left := W.vbox(0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(_build_top())
	var mid := Control.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(mid)
	_callout = UITheme.label("", 34, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	_callout.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_callout.offset_top = 10
	_callout.add_theme_constant_override("outline_size", 12)
	_callout.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	mid.add_child(_callout)
	var tags := W.hbox(12)
	tags.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tags.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tags.offset_left = 18; tags.offset_bottom = -12
	_free_hit = _solid_tag("FREE HIT · BATTER CANNOT BE DISMISSED", UITheme.GOLD)
	tags.add_child(_free_hit)
	_short = _solid_tag("", Color(1, 0.62, 0.25))
	tags.add_child(_short)
	mid.add_child(tags)
	left.add_child(_build_bar())
	cols.add_child(_build_side())
	for c in [_bar, _top, _side]: c.resized.connect(_inset)
	_inset.call_deferred()

## "● LIVE  GT v DC · INNINGS 1 · FLAT PITCH", plus the room when online.
func _update_live() -> void:
	if not is_instance_valid(_live) or sim == null: return
	var t := "%s   %s v %s   ·   INNINGS %d   ·   %s PITCH" % ["❚❚ PAUSED BY THE HOST" if _net == "client" and paused else "● LIVE",
		s.teams[sim.home_index].abbreviation, s.teams[sim.away_index].abbreviation, sim.innings, sim.pitch.to_upper()]
	if _net != "":
		if Net.status == "reconnecting": t += "   ·   RECONNECTING…"
		elif _net == "client" and not Net.lobby.get("hostOnline", true): t += "   ·   HOST DISCONNECTED"
		else: t += "   ·   ONLINE · ROOM %s" % Net.code
		var away := Net.away_names()
		if away.size(): t += "   ·   %s AWAY" % ", ".join(away).to_upper()
	_live.text = t

## Tell the camera which edges the interface covers.
func _inset() -> void:
	if not is_instance_valid(_stadium): return
	_stadium.insets = Vector4(14, _top.size.y + 4, _side.size.x + 14, _bar.size.y + 8)

static func _solid_tag(text: String, col: Color) -> Label:
	var l := UITheme.label(text, 16, UITheme.BG, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	var sb := UITheme.box(col, 6)
	sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 3; sb.content_margin_bottom = 3
	l.add_theme_stylebox_override("normal", sb)
	return l

static func _strip(col := Color(0.029, 0.035, 0.048, 0.995)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(col, 0))
	return p

func _build_top() -> Control:
	_top = _strip(Color(0.029, 0.035, 0.048, 0.95))
	var h := W.hbox(10)
	var mg := W.margin(h, 9)
	mg.add_theme_constant_override("margin_left", 22)
	_top.add_child(mg)
	_live = UITheme.label("", 18, UITheme.RED.lightened(0.15), UITheme.display)
	_live.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_live.clip_text = true
	_live.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(_live)
	_exit_btn = _ctl("☰ MENU" if _net == "client" else "← EXIT MATCH", _exit)
	h.add_child(_exit_btn)
	_replay_btn = _ctl("⟲ REPLAY", func(): if not _last_replay.is_empty(): _show_replay(_last_replay, false))
	_replay_btn.disabled = true
	h.add_child(_replay_btn)
	_pause_btn = _ctl("❚❚ PAUSE", _toggle_pause)
	h.add_child(_pause_btn)
	var nb := _ctl("NEXT BALL", _next_ball)
	h.add_child(nb)
	_speed_btn = _ctl("1× SPEED", _cycle_speed)
	h.add_child(_speed_btn)
	_sim_btn = _ctl("\ue194 SIM TO END", _sim_to_end)
	h.add_child(_sim_btn)
	_field_btn = _ctl("EDIT FIELD", _edit_field)
	h.add_child(_field_btn)
	# a player's laptop follows the host's match: only the host runs the clock
	if _net == "client":
		for b in [_pause_btn, nb, _speed_btn, _sim_btn]: b.visible = false
	return _top

func _ctl(text: String, cb: Callable) -> FancyButton:
	var b := W.small_button(text, cb)
	b.custom_minimum_size.y = 42
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate() if b.has_theme_stylebox_override(st) else UITheme.get_theme().get_stylebox(st, "Button").duplicate()
		sb.content_margin_left = 14; sb.content_margin_right = 14
		b.add_theme_stylebox_override(st, sb)
	return b

## The TV score bar: score, batters, bowler, this over, the equation.
func _build_bar() -> Control:
	_bar = _strip()
	var big := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	var h := W.hbox(0)
	_bar.add_child(h)
	# score block
	var sc := PanelContainer.new()
	sc.name = "ScoreBlock"
	h.add_child(sc)
	_crest_box = W.hbox(14)
	var scm := W.margin(_crest_box, 12)
	scm.add_theme_constant_override("margin_right", 30)
	sc.add_child(scm)
	var sv := W.vbox(-4)
	sv.custom_minimum_size.x = 240
	sv.alignment = BoxContainer.ALIGNMENT_CENTER
	_team_lbl = UITheme.label("", 18, Color.WHITE, UITheme.display)
	_team_lbl.clip_text = true
	sv.add_child(_team_lbl)
	_score_lbl = UITheme.label("", 58, Color.WHITE, big)
	sv.add_child(_score_lbl)
	_sub_lbl = UITheme.label("", 18, Color(1, 1, 1, 0.85), UITheme.display)
	sv.add_child(_sub_lbl)
	_crest_box.add_child(sv)
	# batters
	var bv := W.vbox(2)
	bv.custom_minimum_size.x = 310
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in 2:
		var row := W.hbox(10)
		var mark := UITheme.label("►" if k == 0 else "", 16, UITheme.GOLD)
		mark.custom_minimum_size.x = 20
		row.add_child(mark)
		var nm := UITheme.label("", 23 if k == 0 else 20, Color.WHITE if k == 0 else UITheme.SILVER, UITheme.display)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		row.add_child(nm)
		var rn := UITheme.label("", 27 if k == 0 else 22, UITheme.GOLD_LIGHT if k == 0 else UITheme.SILVER, big, HORIZONTAL_ALIGNMENT_RIGHT)
		row.add_child(rn)
		var bl := UITheme.label("", 18, UITheme.MUTED, UITheme.display)
		bl.custom_minimum_size.x = 46
		row.add_child(bl)
		bv.add_child(row)
		_bat_rows.append({name = nm, runs = rn, balls = bl})
	h.add_child(_cell(bv))
	# bowler
	var bh := W.hbox(12)
	_bowl_thumb = Control.new()
	_bowl_thumb.custom_minimum_size = Vector2(66, 66)
	_bowl_thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bh.add_child(_bowl_thumb)
	var wv := W.vbox(-2)
	wv.custom_minimum_size.x = 250
	wv.alignment = BoxContainer.ALIGNMENT_CENTER
	_bowl_name = UITheme.label("", 23, Color.WHITE, UITheme.display)
	_bowl_name.clip_text = true
	wv.add_child(_bowl_name)
	_bowl_line = UITheme.label("", 22, UITheme.GOLD_LIGHT, big)
	wv.add_child(_bowl_line)
	_bowl_line2 = UITheme.label("", 16, UITheme.MUTED)
	_bowl_line2.clip_text = true
	wv.add_child(_bowl_line2)
	bh.add_child(wv)
	h.add_child(_cell(bh))
	# this over + the equation
	var ov := W.vbox(8)
	ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ov.alignment = BoxContainer.ALIGNMENT_CENTER
	var oh := W.hbox(10)
	_over_lbl = UITheme.label("", 18, UITheme.MUTED, UITheme.display)
	oh.add_child(_over_lbl)
	_balls = W.hbox(6)
	oh.add_child(_balls)
	ov.add_child(oh)
	var nh := W.hbox(12)
	_need = UITheme.label("", 25, Color.WHITE, big)
	_need.clip_text = true
	_need.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(_need)
	ov.add_child(nh)
	_need_sub = UITheme.label("", 18, UITheme.SILVER, UITheme.display)
	_need_sub.clip_text = true
	ov.add_child(_need_sub)
	var oc := _cell(ov)
	oc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(oc)
	return _bar

func _cell(c: Control) -> Control:
	var m2 := W.margin(c, 14)
	m2.add_theme_constant_override("margin_left", 20)
	var p := PanelContainer.new()
	var sb := UITheme.box(Color.TRANSPARENT, 0)
	sb.border_width_left = 1
	sb.border_color = Color(1, 1, 1, 0.14)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(m2)
	return p

func _build_side() -> Control:
	_side = _strip()
	_side.custom_minimum_size.x = 430
	var v := W.vbox(10)
	_side.add_child(W.margin(v, 20))
	v.add_child(UITheme.label("MATCH CENTRE", 22, Color.WHITE, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	# chart switcher: run chart (worm) or wagon wheel, same space
	var wh := W.hbox(6)
	for k in 2:
		var b := Button.new()
		b.text = ["RUN CHART", "WAGON WHEEL"][k]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UITheme.spaced(UITheme.heading(700), 2))
		b.add_theme_font_size_override("font_size", 15)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color.TRANSPARENT
			sb.border_width_bottom = 3
			sb.border_color = Color.TRANSPARENT
			sb.content_margin_left = 4; sb.content_margin_right = 4; sb.content_margin_bottom = 4
			b.add_theme_stylebox_override(st, sb)
		b.pressed.connect(func(): AudioManager.play("ui_click"); _show_chart(k))
		_chart_btns.append(b)
		wh.add_child(b)
	wh.add_child(W.spacer())
	_worm_key = UITheme.label("● WICKET", 16, UITheme.RED, UITheme.display)
	wh.add_child(_worm_key)
	v.add_child(wh)
	_worm = WormChart.new()
	_worm.custom_minimum_size.y = 220
	v.add_child(_worm)
	_wheel = WagonWheel.new()
	_wheel.custom_minimum_size.y = 220
	_wheel.visible = false
	v.add_child(_wheel)
	_show_chart(0)
	var ph := W.hbox(12)
	ph.add_child(UITheme.label("PRESSURE", 16, UITheme.GOLD, UITheme.display))
	_pressure = _Meter.new()
	_pressure.custom_minimum_size = Vector2(0, 14)
	_pressure.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pressure.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ph.add_child(_pressure)
	_pressure_lbl = UITheme.label("0%", 16, UITheme.SILVER, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT)
	_pressure_lbl.custom_minimum_size.x = 80
	ph.add_child(_pressure_lbl)
	v.add_child(ph)
	var pp := W.hbox(12)
	pp.add_child(UITheme.label("PARTNERSHIP", 16, UITheme.GOLD, UITheme.display))
	pp.add_child(W.spacer())
	_partner = UITheme.label("0 (0)", 18, Color.WHITE, UITheme.heading(700), HORIZONTAL_ALIGNMENT_RIGHT)
	pp.add_child(_partner)
	v.add_child(pp)
	v.add_child(W.divider())
	v.add_child(UITheme.label("COMMENTARY", 16, UITheme.GOLD, UITheme.display))
	# the feed scrolls inside its panel: it must never push the controls away
	var fscroll := ScrollContainer.new()
	fscroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_feed = W.vbox(12)
	_feed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fscroll.add_child(_feed)
	v.add_child(fscroll)
	v.add_child(W.divider())
	v.add_child(UITheme.label("NEXT OVER BOWLER", 16, UITheme.GOLD, UITheme.display))
	_bowler_pick = OptionButton.new()
	_bowler_pick.custom_minimum_size = Vector2(0, 46)
	_bowler_pick.clip_text = true
	_bowler_pick.focus_mode = Control.FOCUS_NONE
	_bowler_pick.item_selected.connect(_pick_bowler)
	v.add_child(_bowler_pick)
	return _side

# ------------------------------------------------------------------ refresh
func _bats() -> Array: return sim.batters()

func _player(team: Dictionary, n: String) -> Dictionary:
	for p in team.squad:
		if p.name == n: return p
	return {}

func _refresh() -> void:
	var pr: Dictionary = sim.progress
	var bat_idx := sim.home_index if sim.innings == 1 else sim.away_index
	var bt: Dictionary = s.teams[bat_idx]
	var ft: Dictionary = s.teams[_bowling_idx()]
	_update_live()
	# online, only the bowling side's laptop moves its fielders
	_field_btn.visible = _net == "" or _bowling_idx() == _mine
	if _drawn_team != bat_idx:
		_drawn_team = bat_idx
		var col := Color(bt.color)
		if _crest_box.get_child_count() > 1: _crest_box.get_child(0).free()
		_crest_box.add_child(W.crest(bt.abbreviation, col, 74))
		_crest_box.move_child(_crest_box.get_child(-1), 0)
		_crest_box.get_child(0).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var sb := UITheme.box(UITheme.NAVY.lerp(col, 0.6), 0)
		sb.border_width_right = 8
		sb.border_color = col.lightened(0.3)
		_bar.find_child("ScoreBlock", true, false).add_theme_stylebox_override("panel", sb)
		var line := UITheme.box(Color(0.029, 0.035, 0.048, 0.995), 0)
		line.border_width_top = 4
		line.border_color = col.lightened(0.1)
		_bar.add_theme_stylebox_override("panel", line)
	var crr: float = pr.score * 6.0 / pr.legalBalls if pr.legalBalls else 0.0
	var score := "%d/%d" % [pr.score, pr.wickets]
	if _score_lbl.text != score and _score_lbl.text != "": FX.pop(_score_lbl, 1.12, 0.3)
	_team_lbl.text = String(bt.name).to_upper()
	_score_lbl.text = score
	_sub_lbl.text = "%s / %d OVERS   ·   CRR %.2f" % [MatchSim.format_overs(pr.legalBalls), sim.overs, crr]
	_stadium.screen_text = ["%s %s" % [bt.abbreviation, score], "%s OVERS" % MatchSim.format_overs(pr.legalBalls)]
	if sim.innings == 1:
		var left := maxi(0, sim.total_balls() - pr.legalBalls)
		_need.text = "%s BATTING FIRST" % bt.abbreviation
		_need_sub.text = "PROJECTED %d · %d BALLS LEFT" % [roundi(pr.score + crr * left / 6.0), left] if pr.legalBalls >= 6 else "%d BALLS LEFT" % left
	else:
		var need := maxi(0, sim.first_innings_score + 1 - pr.score)
		var left := maxi(0, sim.total_balls() - pr.legalBalls)
		_need.text = "%s NEED %d FROM %d BALL%s" % [bt.abbreviation, need, left, "" if left == 1 else "S"]
		_need_sub.text = "TARGET %d · RRR %.2f" % [sim.first_innings_score + 1, need * 6.0 / left if left else 0.0]
		_stadium.screen_text[1] = "TARGET %d · %s OV" % [sim.first_innings_score + 1, MatchSim.format_overs(pr.legalBalls)]
	_free_hit.visible = pr.freeHit == true
	_short.text = MatchSim.short_text(sim.bowling_team(), sim.batting_team())
	_short.visible = _short.text != ""
	var pz: int = int(_last_event.get("pressure", 0))
	_pressure.value = pz / 100.0
	_pressure_lbl.text = "CRITICAL" if pz >= 70 else ("HIGH" if pz >= 48 else "%d%%" % pz)
	_pressure_lbl.add_theme_color_override("font_color", UITheme.RED if pz >= 70 else (UITheme.AMBER if pz >= 48 else UITheme.SILVER))
	# batters / bowler
	var st: Dictionary = pr.battingStats[pr.striker] if pr.striker < pr.battingStats.size() else {name = "Next batter", runs = 0, balls = 0, fours = 0, sixes = 0}
	var ns: Dictionary = pr.battingStats[pr.nonStriker] if pr.nonStriker < pr.battingStats.size() else {name = "Waiting", runs = 0, balls = 0}
	for k in 2:
		var b: Dictionary = [st, ns][k]
		_bat_rows[k].name.text = b.name
		_bat_rows[k].runs.text = str(int(b.runs))
		_bat_rows[k].balls.text = "(%d)" % int(b.balls)
	var bw := sim.current_bowler()
	var fg: Dictionary = pr.bowlerFigures.get(bw.name, {runs = 0, wickets = 0, balls = 0})
	if _bowl_name.text != bw.name:
		for c in _bowl_thumb.get_children(): c.queue_free()
		_bowl_thumb.add_child(SquadView.thumb(bw, 66))
	_bowl_name.text = bw.name
	_bowl_line.text = "%d/%d   %s OV" % [fg.wickets, fg.runs, MatchSim.format_overs(fg.balls)]
	_bowl_line2.text = "BOWL %d · %s" % [bw.bowling, String(bw.get("bowlingStyle", bw.get("bowl", "")))]
	# this over
	for c in _balls.get_children(): c.queue_free()
	var over: Array = []
	for i in range(pr.deliveries.size() - 1, -1, -1):
		var d: Dictionary = pr.deliveries[i]
		var starts: bool = i > 0 and int(pr.deliveries[i - 1].legalBalls) % 6 == 0 and pr.deliveries[i - 1].legal
		over.push_front(d)
		if starts or i == 0: break
	var done: bool = pr.deliveries.size() > 0 and pr.legalBalls % 6 == 0 and pr.deliveries[-1].legal
	_over_lbl.text = "OVER %d" % ((int(pr.legalBalls) - 1) / 6 + 1 if done else int(pr.legalBalls) / 6 + 1)
	for d in over.slice(-9): _balls.add_child(_ball_chip(d))
	for i in maxi(0, 6 - over.filter(func(d): return d.legal).size()):
		if over.size() + i < 9: _balls.add_child(_empty_chip())
	_refresh_feed()
	_refresh_worm()
	# stadium cast for the next ball (kept while the innings' last ball finishes)
	if _last_event.get("inningsComplete", false) and _stadium.phase in ["fielding", "complete"]:
		_refresh_bowler_pick()
		return
	_stadium.bat_color = Color(sim.batting_team().color)
	_stadium.bowl_color = Color(sim.bowling_team().color)
	_stadium.positions = _positions()
	for p in _bats(): _stadium._left[p.name] = p.get("left", false) == true
	if not _stadium.busy():
		_stadium.striker = st.name
		_stadium.non_striker = ns.name
		_stadium.bowler = bw.name
	_refresh_bowler_pick()

func _refresh_feed() -> void:
	for c in _feed.get_children(): c.queue_free()
	if not Settings.commentary:
		_feed.add_child(UITheme.label("Commentary is off (Settings).", 16, UITheme.MUTED))
		return
	var dl: Array = sim.progress.deliveries
	if dl.is_empty():
		var hello := UITheme.label("The players are out in the middle. Play is about to start.", 18, UITheme.SILVER)
		hello.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_feed.add_child(hello)
		return
	# the score of each batter before and after a ball, for milestones
	var tally := {}
	var notes := {}
	for i in dl.size():
		var d: Dictionary = dl[i]
		var off_bat := maxi(0, int(d.runs) - int(d.extras))
		var was: int = tally.get(d.batter, 0)
		tally[d.batter] = was + off_bat
		var ms := Commentary.milestone(was, was + off_bat, d.batter)
		if ms != "": notes[i] = ms
	for k in mini(9, dl.size()):
		var i := dl.size() - 1 - k
		var d: Dictionary = dl[i]
		var row := W.hbox(12)
		var tag := _ball_chip(d)
		tag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(tag)
		var v := W.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lb := int(d.legalBalls)
		var ball := "%d.%d" % [(lb - 1) / 6, (lb - 1) % 6 + 1] if d.legal else "%d.%d" % [lb / 6, lb % 6 + 1]
		v.add_child(UITheme.label("%s   %s to %s" % [ball, Commentary._short(d.bowler), Commentary._short(d.batter)], 16, UITheme.MUTED, UITheme.display))
		var txt := Commentary.line(d, i, _player(sim.batting_team(), d.batter).get("left", false) == true)
		if notes.has(i): txt += " " + notes[i]
		var l := UITheme.label(txt, 18, Color.WHITE if k == 0 else UITheme.SILVER, UITheme.weight("res://assets/fonts/Inter.ttf", 600) if k == 0 else null)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		row.add_child(v)
		_feed.add_child(row)

func _show_chart(k: int) -> void:
	_worm.visible = k == 0
	_wheel.visible = k == 1
	_worm_key.text = "● WICKET" if k == 0 else "● 4   ● 6"
	_worm_key.add_theme_color_override("font_color", UITheme.RED if k == 0 else UITheme.SILVER)
	for i in _chart_btns.size():
		var b: Button = _chart_btns[i]
		b.add_theme_color_override("font_color", Color.WHITE if i == k else UITheme.MUTED)
		for st in ["normal", "hover", "pressed", "focus"]:
			(b.get_theme_stylebox(st) as StyleBoxFlat).border_color = UITheme.GOLD if i == k else Color.TRANSPARENT

## Runs and legal balls since the last wicket in this innings.
func _partnership() -> Array:
	var pr: Dictionary = sim.progress
	var runs := int(pr.score)
	var balls := int(pr.legalBalls)
	var dl: Array = pr.deliveries
	for i in range(dl.size() - 1, -1, -1):
		if dl[i].dismissal != null:
			runs -= int(dl[i].teamScore)
			balls -= int(dl[i].legalBalls)
			break
	return [runs, balls]

func _refresh_worm() -> void:
	var pa := _partnership()
	_partner.text = "%d (%d)" % pa
	_wheel.deliveries = sim.progress.deliveries
	_wheel.queue_redraw()
	var out := []
	var inns := [[sim.home_index, sim.first_innings if sim.innings == 2 else sim.progress]]
	if sim.innings == 2: inns.append([sim.away_index, sim.progress])
	for x in inns:
		var pts := []
		for d in x[1].deliveries: pts.append([int(d.legalBalls), int(d.teamScore), d.dismissal != null])
		out.append({color = s.teams[x[0]].color, points = pts})
	_worm.set_data(sim.total_balls(), out, sim.first_innings_score + 1 if sim.innings == 2 else 0)

func _empty_chip() -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(38, 38)
	p.add_theme_stylebox_override("panel", UITheme.box(Color.TRANSPARENT, 19, Color(1, 1, 1, 0.16), 1))
	return p

func _ball_chip(d: Dictionary) -> Label:
	var out: String = d.outcome
	var txt := str(d.runs)
	var col := Color(1, 1, 1, 0.12)
	if out.contains("OUT"): txt = "W"; col = UITheme.RED
	elif out.begins_with("WIDE"): txt = "Wd"; col = Color(0.4, 0.5, 0.7)
	elif out.begins_with("NO BALL"): txt = "Nb"; col = Color(0.6, 0.4, 0.8)
	elif out.begins_with("FOUR"): txt = "4"; col = UITheme.CYAN
	elif out.begins_with("SIX"): txt = "6"; col = UITheme.GOLD
	elif d.runs == 0: txt = "•"
	var l := UITheme.label(txt, 16, Color.WHITE, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	l.custom_minimum_size = Vector2(38, 38)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_stylebox_override("normal", UITheme.box(Color(col, 0.85) if txt in ["W", "4", "6"] else Color(UITheme.NAVY.lerp(col, 0.5), 0.9), 19, Color(1, 1, 1, 0.25), 1))
	return l

## Field positions for the side bowling now (defaults if none were set).
func _positions() -> Array:
	if sim.field_positions.size(): return sim.field_positions
	var bt := sim.bowling_team()
	var idx := sim.away_index if sim.innings == 1 else sim.home_index
	return MatchFlow.field_positions(bt.squad.slice(0, 11), m.wicketkeepers.get(str(idx)), "Balanced")

func _bowling_idx() -> int: return sim.away_index if sim.innings == 1 else sim.home_index

func _refresh_bowler_pick() -> void:
	_bowler_pick.clear()
	_bowler_names = []
	if _net != "":
		_net_bowler_pick()
		return
	var over_start: bool = sim.progress.legalBalls % 6 == 0
	var cur := sim.current_bowler()
	_bowler_pick.add_item("AI rotation · %s" % cur.name)
	if over_start and not sim.finished:
		for p in sim.legal_bowlers():
			_bowler_names.append(p.name)
			_bowler_pick.add_item("%s · %d" % [p.name, p.bowling])
		var chosen = sim.progress.get("currentOverBowler")
		if chosen: _bowler_pick.select(_bowler_names.find(chosen) + 1)
	_bowler_pick.disabled = not over_start or _stadium.busy() or sim.finished

## Online: the bowling side plans its next bowler at any time on its own
## laptop; the pick takes effect when the over starts.
func _net_bowler_pick() -> void:
	var bi := _bowling_idx()
	if bi != _mine:
		_bowler_pick.add_item("%s pick their bowlers" % s.teams[bi].abbreviation)
		_bowler_pick.disabled = true
		return
	var brk := sim.at_over_break()
	var chosen = sim.progress.get("currentOverBowler") if brk else sim.progress.get("nextBowler")
	_bowler_pick.add_item("AI rotation" + (" · %s" % sim.current_bowler().name if brk else ""))
	if not sim.finished:
		for p in sim.next_over_choices():
			_bowler_names.append(p.name)
			_bowler_pick.add_item("%s · %d" % [p.name, p.bowling])
	if chosen: _bowler_pick.select(_bowler_names.find(chosen) + 1)
	_bowler_pick.disabled = sim.finished

func _pick_bowler(i: int) -> void:
	if _net != "":
		var n: String = "" if i <= 0 or i > _bowler_names.size() else _bowler_names[i - 1]
		AudioManager.play("tick")
		if _net == "client": Net.send_act({kind = "bowler", name = n})
		else: _plan_bowler(n)
		return
	if i == 0: sim.progress.erase("currentOverBowler")
	else: sim.progress.currentOverBowler = _bowler_names[i - 1]
	AudioManager.play("tick")
	_refresh()

# ------------------------------------------------------------------ playing
func _deliver() -> void:
	if _net == "client" or paused or _done or sim.finished or _overlay != null or _stadium.busy(): return
	if _net == "host": _apply_plan()
	var pr: Dictionary = sim.progress
	var bats := _bats()
	var striker: String = bats[pr.striker].name if pr.striker < bats.size() else "Striker"
	var non: String = bats[pr.nonStriker].name if pr.nonStriker < bats.size() else ""
	var bowler: String = sim.current_bowler().name
	_stadium.positions = _positions()
	_stadium.bat_color = Color(sim.batting_team().color)
	_stadium.bowl_color = Color(sim.bowling_team().color)
	var ev := sim.step()
	if ev.is_empty(): return
	_last_event = ev
	_stadium.striker = striker
	_stadium.non_striker = non
	_stadium.bowler = bowler
	_stadium.speed = speed
	_callout.text = ""
	_stadium.play(ev)
	_refresh_bowler_pick()
	if _net == "host":
		Net.send_light("ball", {ev = ev, st = striker, ns = non, bw = bowler, pos = _stadium.positions, spd = speed, cp = sim.to_checkpoint()})

func _on_ball_done() -> void:
	var ev := _last_event
	_refresh()
	_callout.text = _stadium.callout
	_callout.modulate = Color(1, 1, 1, 1)
	FX.pop(_callout, 1.15, 0.3)
	var runs: int = int(ev.get("batterRuns", 0))
	var kind: String = ev.get("kind", "")
	var splash := 0.0
	var batter: Dictionary = {}
	for c in (sim.progress.battingStats if not ev.get("inningsComplete", false) or ev.get("matchComplete", false) else sim.first_innings.battingStats):
		if c.name == ev.get("batter", ""): batter = c
	var bat_col := _stadium.bat_color
	var bowl_col := _stadium.bowl_color
	var after_runs := int(batter.get("runs", 0))
	var before_runs := after_runs - runs
	var milestone := ""
	if kind != "wicket":
		if before_runs < 100 and after_runs >= 100: milestone = "HUNDRED"
		elif before_runs < 50 and after_runs >= 50: milestone = "FIFTY"
	var haul := 0
	if kind == "wicket":
		var fig: Dictionary = sim.progress.bowlerFigures.get(String(ev.get("bowler", "")), {})
		if int(fig.get("wickets", 0)) in [3, 5]: haul = int(fig.wickets)
	if milestone != "":
		AudioManager.play("roar")
		AudioManager.play("fanfare", 1.0, -8.0)
		splash = 1.4
		var f4 := int(batter.get("fours", 0))
		var f6 := int(batter.get("sixes", 0))
		EventSplash.show_on(stage, {word = milestone, main = UITheme.GOLD, second = Color(0.07, 0.05, 0.06), player = ev.batter, speed = speed, hold = splash,
			line1 = "%s   %d (%d)" % [ev.batter, after_runs, int(batter.get("balls", 0))],
			line2 = "%d FOUR%s · %d SIX%s%s" % [f4, "" if f4 == 1 else "S", f6, "" if f6 == 1 else "ES", "  ·  BROUGHT UP WITH A SIX" if runs == 6 else ("  ·  BROUGHT UP WITH A FOUR" if runs == 4 else "")]})
	elif kind == "wicket":
		AudioManager.play("groan", 1.0, -4.0)
		AudioManager.play("roar", 1.1, -10.0)
		FX.shake(stage, 8, 0.3)
		splash = 1.25
		EventSplash.show_on(stage, {word = "WICKET", main = UITheme.RED, second = bowl_col.darkened(0.2), player = ev.batter, speed = speed, hold = splash,
			line1 = "%s   %d (%d)" % [ev.batter, int(batter.get("runs", 0)), int(batter.get("balls", 0))],
			line2 = "%s · %s" % [String(ev.dismissal).to_upper(), ("%s, BOWLED %s" % [ev.fielder, ev.bowler] if ev.get("fielder") and ev.dismissal in ["caught", "stumped"] else (str(ev.fielder) if ev.dismissal == "run out" and ev.get("fielder") else ev.bowler)).to_upper()]})
	elif runs == 6 or runs == 4:
		AudioManager.play("roar" if runs == 6 else "cheer")
		if runs == 6: FX.burst(stage, size / 2, UITheme.GOLD * 1.5, 50, "sparks")
		splash = 1.1 if runs == 6 else 0.8
		EventSplash.show_on(stage, {word = "SIX" if runs == 6 else "FOUR", main = UITheme.GOLD if runs == 6 else UITheme.CYAN, second = bat_col.darkened(0.2), player = ev.batter, speed = speed, hold = splash,
			line1 = "%s   %d (%d)" % [ev.batter, int(batter.get("runs", 0)), int(batter.get("balls", 0))],
			line2 = "%d FOURS · %d SIXES" % [int(batter.get("fours", 0)), int(batter.get("sixes", 0))]})
	# later steps wait for the graphic to clear
	var wait := EventSplash.length(speed, splash) * 1000.0 if splash > 0 else 0.0
	if haul > 0:
		var who := String(ev.get("bowler", "")).to_upper()
		_later(wait, func(): FX.caption(stage, "%d-WICKET HAUL · %s" % [haul, who], UITheme.GOLD_LIGHT * 1.3, 64, 0.8 / speed))
		wait += 1400.0 / speed
	_callout.create_tween().tween_property(_callout, "modulate:a", 0.0, 0.4).set_delay(1.4 / speed)
	# checkpoint after every ball
	if not sim.finished and _net != "client":
		s.matchCheckpoint = sim.to_checkpoint()
		Game.autosave()
	var replay_kind := ""
	if kind == "no-ball": replay_kind = "no-ball"
	elif kind == "wide": replay_kind = "wide"
	elif runs == 6: replay_kind = "six"
	elif runs == 4 and kind != "wicket": replay_kind = "four"
	if replay_kind != "":
		_last_replay = {event = ev, kind = replay_kind, positions = _stadium.positions.duplicate(true), striker = _stadium.striker,
			non_striker = _stadium.non_striker, bowler = _stadium.bowler, bat_color = _stadium.bat_color, bowl_color = _stadium.bowl_color,
			over = MatchSim.format_overs(int(ev.legalBalls)), score = "%d/%d" % [ev.score, ev.wickets]}
		_replay_btn.disabled = false
	if _net == "client":
		_client_after_ball(ev, wait, replay_kind)
		return
	if ev.get("matchComplete", false):
		_later(maxf(900, wait), _match_over)
		return
	if ev.get("inningsComplete", false):
		_later(maxf(900, wait), _innings_break)
		return
	if replay_kind != "":
		_later(maxf(650, wait), func(): _show_replay(_last_replay, true))
		return
	_schedule_next(ev, wait)

## Player: the host decides what comes next (next ball, innings break,
## result); a lagging laptop skips replays and catches up.
func _client_after_ball(ev: Dictionary, wait: float, replay_kind: String) -> void:
	if ev.get("matchComplete", false) or ev.get("inningsComplete", false):
		_later(maxf(400.0, wait), _pump)
		return
	if replay_kind != "" and _q.is_empty():
		_later(maxf(650, wait), func(): if _q.is_empty() and _overlay == null: _show_replay(_last_replay, true))
		return
	_schedule_next(ev, wait)   # END OF OVER caption (the next ball comes from the host)
	_later(maxf(400.0, wait) if _q.size() < 2 else 250.0, _pump)

func _schedule_next(ev: Dictionary, wait := 0.0) -> void:
	var gap := BALL_GAP_MS
	if ev.get("overComplete", false):
		gap += OVER_GAP_MS
		FX.caption(stage, "END OF OVER %d" % (int(ev.legalBalls) / 6), UITheme.SILVER, 60, 0.6)
		_refresh_bowler_pick()
	_later(maxf(gap / speed, wait), _deliver)

func _toggle_pause() -> void:
	if _net == "client": return
	paused = not paused
	_stadium.set_process(not paused)
	_pause_btn.text = "▶ RESUME" if paused else "❚❚ PAUSE"
	_tell_pause()
	AudioManager.play("ui_click")
	if not paused and _jobs.is_empty() and not _stadium.busy() and _overlay == null: _later(200, _deliver)

func _next_ball() -> void:
	if _net == "client" or _overlay != null or sim.finished: return
	if paused:
		paused = false
		_tell_pause()
	paused = false
	_stadium.set_process(true)
	_pause_btn.text = "❚❚ PAUSE"
	if _stadium.busy(): return
	_cancel_jobs()
	_deliver()

func _cycle_speed() -> void:
	if _net == "client": return
	speed = {1.0: 2.0, 2.0: 4.0, 4.0: 1.0}[speed]
	_speed_btn.text = "%d× SPEED" % int(speed)
	_stadium.speed = speed
	AudioManager.play("tick", 1.0 + speed * 0.1)

func _sim_to_end() -> void:
	if _done or _net == "client": return
	if not _sim_arm:
		_sim_arm = true
		_sim_btn.text = "SIMULATE THE REST?"
		get_tree().create_timer(3.0).timeout.connect(func():
			if is_instance_valid(_sim_btn) and _sim_arm:
				_sim_arm = false
				_sim_btn.text = "\ue194 SIM TO END")
		return
	_sim_arm = false
	_cancel_jobs()
	if _overlay: _close_overlay()
	sim.simulate_to_end()
	_last_event = {}
	_refresh()
	AudioManager.play("whoosh")
	_match_over()

func _exit() -> void:
	if _net == "client":
		MatchNet.client_menu(self)
		return
	if not _exit_arm:
		_exit_arm = true
		_exit_btn.text = "EXIT? MATCH RESTARTS LATER"
		get_tree().create_timer(3.0).timeout.connect(func():
			if is_instance_valid(_exit_btn) and _exit_arm:
				_exit_arm = false
				_exit_btn.text = "← EXIT MATCH")
		return
	# original onExit: the checkpoint is dropped and the fixture stays unplayed
	s.matchCheckpoint = null
	s.screen = "fixtures"
	Router.go("res://scenes/fixtures.tscn")

func _back() -> void:
	_toggle_pause()

# ------------------------------------------------------------------ overlays
func _open_overlay(runs_clock := false) -> Control:
	if _overlay: _close_overlay()
	var o := Control.new()
	o.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.z_index = 60
	o.set_meta("runs_clock", runs_clock)
	var dim := FX.frosted(o)
	FX.set_frost(dim, 0.0)
	dim.create_tween().tween_method(func(v): FX.set_frost(dim, v), 0.0, 1.0, 0.25)
	add_child(o)
	_overlay = o
	return o

func _close_overlay() -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null

func _center_panel(o: Control, w := 900.0) -> VBoxContainer:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	o.add_child(cc)
	var p := PanelContainer.new()
	p.custom_minimum_size.x = w
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.068, 0.093, 0.98), 20, UITheme.EDGE, 1, 26))
	cc.add_child(p)
	var v := W.vbox(14)
	p.add_child(W.margin(v, 28))
	p.pivot_offset = Vector2(w / 2, 200)
	p.scale = Vector2(0.94, 0.94)
	p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return v

## Broadcast replay: slow-motion re-run with a following camera, or the
## umpire's signal for wides and no-balls.
func _show_replay(r: Dictionary, then_continue: bool) -> void:
	if r.is_empty(): return
	_cancel_jobs()
	var o := _open_overlay(true)
	o.set_meta("replay", true)
	_replay_id += 1
	var rid := _replay_id
	var v := _center_panel(o, 1180)
	var titles := {"six": "MAXIMUM", "four": "BOUNDARY", "wide": "WIDE BALL", "no-ball": "NO BALL"}
	var top := W.hbox(10)
	top.add_child(UITheme.label("● REPLAY · %s" % titles[r.kind], 18, UITheme.RED * 1.3, UITheme.display))
	top.add_child(W.spacer())
	top.add_child(UITheme.label("OVER %s · %s" % [r.over, r.score], 16, UITheme.SILVER, UITheme.display))
	var skip := W.small_button("\ue195 SKIP REPLAY", func(): _end_replay(then_continue))
	top.add_child(skip)
	v.add_child(top)
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(1120, 560)
	frame.clip_contents = true
	v.add_child(frame)
	var umpire: bool = r.kind in ["wide", "no-ball"]
	if umpire:
		var u := _Umpire.new()
		u.kind = r.kind
		u.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.add_child(u)
	else:
		var sv := StadiumView.new()
		sv.replay = true
		sv._left = _stadium._left
		sv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		sv.positions = r.positions
		sv.striker = r.striker; sv.non_striker = r.non_striker; sv.bowler = r.bowler
		sv.bat_color = r.bat_color; sv.bowl_color = r.bowl_color
		frame.add_child(sv)
		sv.play.call_deferred(r.event)
		sv.finished.connect(func(): get_tree().create_timer(0.9).timeout.connect(func(): if _replay_id == rid and _overlay != null: _end_replay(then_continue)))
	var stamp := UITheme.label(titles[r.kind], 64, (UITheme.GOLD_LIGHT * 1.3) if r.kind == "six" else UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	stamp.add_theme_constant_override("outline_size", 16)
	stamp.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	stamp.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	stamp.offset_top = -120; stamp.offset_left = -400; stamp.offset_right = 400
	frame.add_child(stamp)
	var ev: Dictionary = r.event
	var cap := "%s off %s" % [ev.batter, ev.bowler] if not umpire else ("Umpire signals a wide · +%d" % int(ev.runs) if r.kind == "wide" else "Umpire signals a no-ball · FREE HIT next ball")
	v.add_child(UITheme.label(cap, 18, UITheme.SILVER))
	if umpire:
		AudioManager.play("whoosh", 0.8, -8.0)
		get_tree().create_timer(maxf(1.8, 2.6 / speed)).timeout.connect(func(): if _replay_id == rid and _overlay != null: _end_replay(then_continue))

func _end_replay(then_continue: bool) -> void:
	_replay_id += 1
	_close_overlay()
	if then_continue and not _done: _schedule_next(_last_event)
	elif not paused and not _done and not _stadium.busy() and _jobs.is_empty(): _later(400, _deliver)

## Between innings: summary, then the second bowling side sets its field.
func _innings_break() -> void:
	_cancel_jobs()
	var fi: Dictionary = sim.first_innings if sim.first_innings != null else sim.progress
	var o := _open_overlay()
	var v := _center_panel(o, 1180)
	var bt: Dictionary = s.teams[sim.home_index]
	var ct: Dictionary = s.teams[sim.away_index]
	v.add_child(UITheme.label("INNINGS BREAK", 16, UITheme.GOLD, UITheme.spaced(UITheme.heading(700), 3)))
	var top := W.hbox(20)
	top.add_child(W.crest(bt.abbreviation, Color(bt.color), 84))
	var tv := W.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label(String(bt.name).to_upper(), 26, UITheme.SILVER, UITheme.heading(700)))
	tv.add_child(UITheme.label("%d/%d" % [fi.score, fi.wickets], 72, Color.WHITE, UITheme.heading(700)))
	top.add_child(tv)
	var balls := maxi(1, int(fi.legalBalls))
	var fours := 0
	var sixes := 0
	for b in fi.battingStats:
		fours += int(b.fours); sixes += int(b.sixes)
	var stats := W.hbox(12)
	for st in [["OVERS", MatchSim.format_overs(int(fi.legalBalls))], ["RUN RATE", "%.2f" % (fi.score * 6.0 / balls)], ["4s / 6s", "%d / %d" % [fours, sixes]],
			["TARGET", str(fi.score + 1)], ["REQUIRED RATE", "%.2f" % ((fi.score + 1) * 6.0 / maxi(1, sim.total_balls()))]]:
		var c := W.vbox(0)
		c.custom_minimum_size.x = 120
		c.add_child(UITheme.label(st[0], 13, UITheme.MUTED, UITheme.display))
		c.add_child(UITheme.label(st[1], 30, UITheme.GOLD_LIGHT if st[0] == "TARGET" else Color.WHITE, UITheme.heading(700)))
		stats.add_child(c)
	top.add_child(stats)
	v.add_child(top)
	var short := MatchSim.short_text(sim.home, sim.away)
	if short != "": v.add_child(W.tag("%s · %s" % [bt.abbreviation, short], Color(1, 0.72, 0.4), 14))
	v.add_child(W.divider())
	# top batters and best bowlers of the innings, as player cards
	var row := W.hbox(26)
	var bats: Array = fi.battingStats.filter(func(b): return int(b.balls) > 0)
	bats.sort_custom(func(a, b): return int(a.runs) > int(b.runs))
	var bowls: Array = []
	for n in fi.bowlerFigures: bowls.append({name = n, w = int(fi.bowlerFigures[n].wickets), r = int(fi.bowlerFigures[n].runs), b = int(fi.bowlerFigures[n].balls)})
	bowls.sort_custom(func(a, b): return a.w > b.w if a.w != b.w else a.r < b.r)
	for grp in [["TOP BATTERS", bats.slice(0, 3), bt, func(x): return "%d (%d)" % [int(x.runs), int(x.balls)]],
			["BEST BOWLERS", bowls.slice(0, 2), ct, func(x): return "%d/%d · %s ov" % [x.w, x.r, MatchSim.format_overs(x.b)]]]:
		var col := W.vbox(8)
		col.add_child(UITheme.label(grp[0], 14, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 2)))
		var tiles := W.hbox(10)
		for x in grp[1]:
			var pl := _player(grp[2], x.name)
			var t := W.vbox(2)
			if not pl.is_empty(): t.add_child(SquadView.player_tile(pl, Vector2(104, 138), false))
			t.add_child(UITheme.label(grp[3].call(x), 17, Color.WHITE, UITheme.heading(700), HORIZONTAL_ALIGNMENT_CENTER))
			tiles.add_child(t)
		col.add_child(tiles)
		row.add_child(col)
	v.add_child(row)
	v.add_child(UITheme.label("%s need %d to win from %d balls." % [ct.name, fi.score + 1, sim.total_balls()], 19, UITheme.SILVER))
	var idx := sim.home_index   # the side that batted first now bowls
	if MatchNet.can(idx):
		var go := FancyButton.make("SET THE SECOND-INNINGS FIELD  →", true, 420)
		go.pressed.connect(_second_innings_field)
		v.add_child(go)
	else:
		v.add_child(MatchNet.waiting("Waiting for %s to set the field for the chase…" % MatchNet.who(idx), idx,
			func(): _apply_field2(_saved_field(idx))))
	AudioManager.play("fanfare", 1.0, -6.0)
	if _net == "host":
		Net.sync_extra.phase = "break"
		Net.send_light("break")

func _second_innings_field() -> void:
	m.fieldInnings = 2
	var idx := sim.home_index   # the side that batted first now bowls
	var team := MatchFlow.ordered_team(s, idx)
	var o := _open_overlay()
	var v := _center_panel(o, 1500)
	v.add_child(UITheme.label("MATCH TACTICS · INNINGS 2 · %s BOWLING" % team.name.to_upper(), 15, UITheme.GOLD, UITheme.display))
	var ed := FieldEditor.new().setup(team, m.wicketkeepers.get(str(idx)), m.fieldPositionsByTeam.get(str(idx), []))
	ed.custom_minimum_size.y = 660
	ed.confirm_text = "CONFIRM FIELD & START THE CHASE  →"
	ed.confirmed.connect(func(pos: Array):
		if _net == "client":
			Net.send_act({kind = "field", pos = pos})
			var w := _open_overlay()
			_center_panel(w, 760).add_child(MatchNet.waiting("Field sent. The chase starts in a moment…", idx))
			return
		_apply_field2(pos))
	v.add_child(ed)

## The field a side used last (or the usual one) when the host decides for them.
func _saved_field(idx: int) -> Array:
	var pos: Array = m.fieldPositionsByTeam.get(str(idx), [])
	if pos.size(): return pos
	return MatchFlow.field_positions(MatchFlow.ordered_team(s, idx).squad.slice(0, 11), m.wicketkeepers.get(str(idx)), "Balanced")

## The chasing innings starts with this field.
func _apply_field2(pos: Array) -> void:
	if not _awaiting_field2(): return
	var idx := sim.home_index
	m.fieldInnings = 2
	m.fieldPositionsByTeam[str(idx)] = pos
	sim.field_positions = pos
	s.matchCheckpoint = sim.to_checkpoint()
	Game.autosave()
	_last_event = {}
	_close_overlay()
	_refresh()
	if _net == "host":
		Net.sync_extra.erase("phase")
		Net.send_light("field2", {cp = sim.to_checkpoint()})
	_later(900, _deliver)

func _edit_field() -> void:
	if _done or _overlay: return
	if _net != "" and _bowling_idx() != _mine: return
	if _net == "client":
		_client_field()
		return
	paused = true
	_pause_btn.text = "▶ RESUME"
	_tell_pause()
	var idx := _bowling_idx()
	var team := MatchFlow.ordered_team(s, idx)
	var o := _open_overlay()
	var v := _center_panel(o, 1500)
	v.add_child(UITheme.label("EDIT FIELD · INNINGS %d · %s BOWLING" % [sim.innings, team.name.to_upper()], 15, UITheme.GOLD, UITheme.display))
	var ed := FieldEditor.new().setup(team, m.wicketkeepers.get(str(idx)), _positions())
	ed.custom_minimum_size.y = 660
	ed.confirm_text = "SAVE FIELD & RESUME  →"
	ed.confirmed.connect(func(pos: Array):
		m.fieldPositionsByTeam[str(idx)] = pos
		sim.field_positions = pos
		s.matchCheckpoint = sim.to_checkpoint()
		_close_overlay()
		_refresh()
		paused = false
		_pause_btn.text = "❚❚ PAUSE"
		_tell_pause()
		if _net == "host": Net.send_light("field", {team = idx})
		if not _stadium.busy(): _later(600, _deliver))
	v.add_child(ed)

func _match_over() -> void:
	if _done: return
	_done = true
	_cancel_jobs()
	var r := sim.result
	if _net != "client":
		MatchFlow.complete_match(s, r)
		Game.autosave()
	if _net == "host":
		var tid := String(s.get("tournamentId", ""))
		Net.send_event("over", {result = r, cp = sim.to_checkpoint(), eds = Career.editions(tid) if tid != "" else []})
	var w: Dictionary = s.teams[int(r.winner)]
	AudioManager.play("fanfare")
	AudioManager.play("roar", 1.0, -6.0)
	FX.confetti(stage, [Color(w.color).lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 200)
	var o := _open_overlay()
	var potm := ""
	for ps in r.get("playerStats", []):
		if ps.get("playerOfMatch", false): potm = ps.name
	EventSplash.show_on(o, {word = "VICTORY", main = UITheme.GOLD, second = Color(w.color).darkened(0.2), player = potm, speed = 1.0, hold = 1.3,
		line1 = String(w.name).to_upper(), line2 = String(r.comment).to_upper()})
	var v := _center_panel(o, 900)
	v.add_child(UITheme.label("MATCH COMPLETE", 16, UITheme.GOLD, UITheme.display))
	var h := W.hbox(18)
	h.add_child(W.crest(w.abbreviation, Color(w.color), 90))
	var tv := W.vbox(0)
	tv.add_child(UITheme.label(w.name, 46, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	tv.add_child(UITheme.label("TAKE THE WIN.", 26, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	h.add_child(tv)
	v.add_child(h)
	v.add_child(UITheme.label(r.comment, 20, UITheme.SILVER))
	v.add_child(UITheme.label("%s %d/%d   ·   %s %d/%d" % [s.teams[int(r.home)].abbreviation, r.homeScore, r.homeWickets, s.teams[int(r.away)].abbreviation, r.awayScore, r.awayWickets], 22, UITheme.TEXT, UITheme.display))
	var row := W.hbox(14)
	var go := FancyButton.make("\ue171  READ THE GAZETTE  →", true, 360)
	go.pressed.connect(func(): Router.go("res://scenes/gazette.tscn"))
	row.add_child(go)
	var card := FancyButton.make("VIEW SCORECARD", false, 240)
	card.pressed.connect(func(): Router.go("res://scenes/results.tscn"))
	row.add_child(card)
	v.add_child(row)

# ------------------------------------------------------------------ online
func _tell_pause() -> void:
	if _net != "host": return
	Net.sync_extra.paused = paused
	Net.send_light("pause", {on = paused})

## Host: a player's laptop pressed something for its team.
func _on_remote(team: int, d: Dictionary) -> void:
	if _done or not is_inside_tree(): return
	match String(d.get("kind", "")):
		"bowler":
			if team == _bowling_idx(): _plan_bowler(String(d.get("name", "")))
		"field":
			if team != _bowling_idx(): return
			var pos := MatchNet.clean_field(MatchFlow.ordered_team(s, team), d.get("pos"))
			if pos.is_empty(): return
			if _awaiting_field2():
				_apply_field2(pos)
				return
			m.fieldPositionsByTeam[str(team)] = pos
			sim.field_positions = pos
			s.matchCheckpoint = sim.to_checkpoint()
			_refresh()
			W.toast(stage, "%s have moved their field" % s.teams[team].name, UITheme.GOLD_LIGHT, 2.2)
			Net.send_light("field", {team = team})

## Host: the bowling side's choice for the next over. At an over break it
## takes over straight away; during an over it waits for the over to end.
func _plan_bowler(n: String) -> void:
	var pr: Dictionary = sim.progress
	var ok := n == "" or sim.next_over_choices().any(func(p): return p.name == n)
	if not ok: return
	if sim.at_over_break():
		pr.erase("nextBowler")
		if n == "": pr.erase("currentOverBowler")
		else: pr.currentOverBowler = n
	elif n == "": pr.erase("nextBowler")
	else: pr.nextBowler = n
	s.matchCheckpoint = sim.to_checkpoint()
	_refresh()
	Net.send_light("plan", {next = pr.get("nextBowler"), cur = pr.get("currentOverBowler")})

## Host, before a ball: a bowler planned during the last over takes over.
func _apply_plan() -> void:
	var pr: Dictionary = sim.progress
	if not pr.has("nextBowler") or not sim.at_over_break(): return
	var n: String = String(pr.nextBowler)
	pr.erase("nextBowler")
	if pr.get("currentOverBowler"): return   # already picked at the break
	if sim.next_over_choices().any(func(p): return p.name == n): pr.currentOverBowler = n

## Player: what the host's screen did.
func _on_event(e: String, p: Dictionary) -> void:
	if not is_inside_tree() or _done: return
	match e:
		"ball", "break", "field2":
			_q.append([e, p])
			_pump()
		"over":
			# finished (or simulated to the end): unplayed balls are skipped
			_q = _q.filter(func(x): return x[0] != "ball")
			_q.append([e, p])
			_pump()
		"plan":
			var pr: Dictionary = sim.progress
			for k in [["nextBowler", p.get("next")], ["currentOverBowler", p.get("cur")]]:
				if k[1] == null or String(k[1]) == "": pr.erase(k[0])
				else: pr[k[0]] = String(k[1])
			_refresh()
		"pause": _client_pause(bool(p.get("on", false)))
		"field":
			var t := int(p.get("team", -1))
			if t >= 0 and t < s.teams.size() and t != _mine: W.toast(stage, "%s have moved their field" % s.teams[t].name, UITheme.GOLD_LIGHT, 2.2)

## Player: play the next waiting host event once the stadium is free.
func _pump() -> void:
	while _q.size() and not paused and not _done and not _stadium.busy():
		var it: Array = _q.pop_front()
		var p: Dictionary = it[1]
		match it[0]:
			"ball":
				_net_ball(p)
				return
			"break":
				_innings_break()
			"field2":
				if p.get("cp") is Dictionary: sim.load_checkpoint(p.cp)
				_last_event = {}
				_close_overlay()
				_refresh()
			"over":
				_net_over(p)

## Player: show one ball exactly as the host's screen bowled it.
func _net_ball(p: Dictionary) -> void:
	if _overlay != null and _overlay.has_meta("replay"):
		_replay_id += 1
		_close_overlay()
	var ev: Dictionary = p.get("ev", {}) if p.get("ev") is Dictionary else {}
	if ev.is_empty(): return
	_stadium.positions = p.get("pos", []) if p.get("pos") is Array else _positions()
	_stadium.bat_color = Color(sim.batting_team().color)
	_stadium.bowl_color = Color(sim.bowling_team().color)
	if p.get("cp") is Dictionary:
		sim.load_checkpoint(p.cp)
		s.matchCheckpoint = p.cp
	_last_event = ev
	_stadium.striker = String(p.get("st", ""))
	_stadium.non_striker = String(p.get("ns", ""))
	_stadium.bowler = String(p.get("bw", ""))
	speed = float(p.get("spd", speed))
	_speed_btn.text = "%d× SPEED" % int(speed)
	_stadium.speed = speed
	_callout.text = ""
	_stadium.play(ev)
	_refresh_bowler_pick()

## Player: the host finished the match.
func _net_over(p: Dictionary) -> void:
	s = Game.state
	if p.get("cp") is Dictionary: sim.load_checkpoint(p.cp)
	sim.finished = true
	sim.result = p.get("result", {}) if p.get("result") is Dictionary else {}
	_last_event = {}
	if sim.result.is_empty(): return
	_refresh()
	_match_over()

func _client_pause(on: bool) -> void:
	paused = on
	_stadium.set_process(not on)
	_refresh()
	if not on: _pump()

## Player (bowling side): move the fielders; the match goes on meanwhile and
## the new field counts from the next ball.
func _client_field() -> void:
	var idx := _bowling_idx()
	var team := MatchFlow.ordered_team(s, idx)
	var o := _open_overlay(true)
	var v := _center_panel(o, 1500)
	v.add_child(UITheme.label("EDIT FIELD · INNINGS %d · %s BOWLING · PLAY GOES ON MEANWHILE" % [sim.innings, team.name.to_upper()], 15, UITheme.GOLD, UITheme.display))
	var ed := FieldEditor.new().setup(team, m.wicketkeepers.get(str(idx)), _positions())
	ed.custom_minimum_size.y = 660
	ed.confirm_text = "SEND THE NEW FIELD  →"
	ed.confirmed.connect(func(pos: Array):
		Net.send_act({kind = "field", pos = pos})
		_close_overlay()
		W.toast(stage, "New field sent · it counts from the next ball", UITheme.GOLD_LIGHT, 2.2))
	v.add_child(ed)

# ------------------------------------------------------------------ widgets
class _Meter extends Control:
	var value := 0.0
	var _shown := 0.0
	func _draw() -> void:
		_shown = lerpf(_shown, value, 0.15)
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.08), 6), Rect2(Vector2.ZERO, size))
		var col := UITheme.GREEN.lerp(UITheme.GOLD, clampf(_shown * 1.6, 0, 1)).lerp(UITheme.RED, clampf((_shown - 0.55) * 2.5, 0, 1))
		if _shown > 0.01: draw_style_box(UITheme.box(col, 6), Rect2(Vector2.ZERO, Vector2(size.x * _shown, size.y)))

## The umpire's signal: arms out for a wide, one arm out for a no-ball.
class _Umpire extends Control:
	var kind := "wide"
	var _t := 0.0
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.28, 0.15))
		for i in 10: draw_rect(Rect2(Vector2(i * size.x / 10.0, 0), Vector2(size.x / 20.0, size.y)), Color(0.1, 0.32, 0.17))
		var c := Vector2(size.x / 2, size.y * 0.42)
		var k := clampf(_t / 0.5, 0, 1)
		var ease := 1.0 - pow(1.0 - k, 3)
		var white := Color(0.96, 0.96, 0.96)
		var skin := Color(0.88, 0.7, 0.55)
		draw_circle(c + Vector2(0, 230), 90, Color(0, 0, 0, 0.25))
		draw_rect(Rect2(c + Vector2(-50, -40), Vector2(100, 170)), white)            # coat
		draw_rect(Rect2(c + Vector2(-40, 130), Vector2(32, 120)), Color(0.143, 0.17, 0.232))
		draw_rect(Rect2(c + Vector2(8, 130), Vector2(32, 120)), Color(0.143, 0.17, 0.232))
		draw_circle(c + Vector2(0, -80), 38, skin)                                  # head
		draw_rect(Rect2(c + Vector2(-46, -128), Vector2(92, 26)), white)            # hat
		draw_rect(Rect2(c + Vector2(-62, -106), Vector2(124, 10)), white)
		var arm_l := Vector2(-1, 0).rotated(lerpf(-1.2, 0.0, ease)) * 150
		var arm_r := Vector2(1, 0).rotated(lerpf(1.2, 0.0, ease)) * 150
		if kind == "no-ball": arm_l = Vector2(-1, 0).rotated(-1.25) * 150
		var sl := c + Vector2(-46, -26)
		var sr := c + Vector2(46, -26)
		draw_line(sl, sl + arm_l, white, 26, true)
		draw_line(sr, sr + arm_r, white, 26, true)
		draw_circle(sl + arm_l, 15, skin)
		draw_circle(sr + arm_r, 15, skin)


## Wagon wheel: every scoring shot of this innings as a line from the pitch,
## pointing the way it went, longer for bigger hits. Deliveries do not store
## the direction, so it is recomputed exactly as MatchSim.step() makes it
## (ball index and runs), in the same field coordinates the stadium uses.
class WagonWheel extends Control:
	var deliveries: Array = []
	func _draw() -> void:
		var c := size / 2
		var r := minf(size.x, size.y) / 2 - 8
		draw_circle(c, r, Color(0.12, 0.3, 0.16, 0.55))
		draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.5), 2, true)
		draw_arc(c, r * 0.5, 0, TAU, 48, Color(1, 1, 1, 0.18), 1, true)
		draw_rect(Rect2(c - Vector2(4, 14), Vector2(8, 28)), Color(0.8, 0.72, 0.5, 0.8))
		for i in deliveries.size():
			var d: Dictionary = deliveries[i]
			var runs := maxi(0, int(d.get("runs", 0)) - int(d.get("extras", 0)))
			if runs <= 0 or d.get("dismissal") != null: continue
			var ang := deg_to_rad(float((i * 137 + int(d.get("runs", 0)) * 43) % 360))
			var reach := r * (1.0 if runs >= 4 else (0.42 + runs * 0.14))
			var col := Color(1.6, 0.35, 0.42) if runs == 6 else (UITheme.CYAN if runs == 4 else Color(1, 1, 1, 0.55))
			draw_line(c, c + Vector2(cos(ang), sin(ang)) * reach, col, 3.0 if runs >= 4 else 1.5, true)
