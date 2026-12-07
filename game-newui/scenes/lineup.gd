extends ScreenBase
## Match preparation (original components/match-lineup-setup.tsx), for both
## teams: Starting XI (squads over 11) -> Impact Player (15-player squads) ->
## batting order (drag & drop or arrows, AI presets, keeper + backup) ->
## bowling plan (options, tactic preset, rotation priority). Saved into
## activeMatch, then on to the toss.

var s: Dictionary
var m: Dictionary
var idx := [0, 1]                 # team indices: home, away
var stage_id := "batting"
var active := 0
var lineups := [[], []]
var impacts: Array = [null, null]
var keepers: Array = [null, null]
var backups: Array = [null, null]
var bowl_opts := [[], []]
var bowl_plans := [[], []]
var orders := [[], []]
var tactics := ["AI RECOMMENDED", "AI RECOMMENDED"]
var _content: VBoxContainer
var _foot: VBoxContainer      # continue button: always visible
var _tabs: HBoxContainer
var _title: Label
var _sub: Label
var _confirm_arm := ""
# online (Phase 3): each laptop prepares only its own team
var _net := ""
var _side := -1          # 0 / 1 = this laptop's team in the match, -1 = watching
var _sent := false

func _place() -> String: return "dressing"

func _build() -> void:
	s = Game.state
	m = MatchFlow.am(s)
	if m.is_empty():
		Router.go.call_deferred("res://scenes/fixtures.tscn")
		return
	s.screen = "lineup"
	idx = [int(m.home), int(m.away)]
	set_header("BACK TO MATCH", "res://scenes/comparison.tscn", "✦  MATCH PREPARATION · %d-PLAYER SQUAD" % int(s.config.squadSize), "Set the batting order.")
	_title = header.get_child(2)
	_sub = UITheme.label("", 19, Color(UITheme.TEXT, 0.72))
	header.add_child(_sub)
	for k in 2:
		var team: Dictionary = s.teams[idx[k]]
		var names: Array = m.lineups.get(str(idx[k]), team.squad.map(func(p): return p.name))
		names = names.filter(func(n): return team.squad.any(func(p): return p.name == n)).slice(0, 11)
		lineups[k] = names
		orders[k] = names.duplicate()
		impacts[k] = m.impactPlayers.get(str(idx[k]))
		var xi := _xi(k)
		var kp = m.wicketkeepers.get(str(idx[k]))
		keepers[k] = kp if kp != null else MatchFlow.default_keeper(xi)
		backups[k] = m.backupKeepers.get(str(idx[k]))
		var bo: Array = m.bowlingOptions.get(str(idx[k]), [])
		bowl_opts[k] = bo.duplicate() if bo.size() else MatchFlow.bowling_order(xi)
		var bp: Array = m.bowlingPlans.get(str(idx[k]), [])
		bowl_plans[k] = bp.duplicate() if bp.size() else MatchFlow.bowling_order(xi)
	stage_id = "xi" if MatchFlow.needs_xi_step(s) else "batting"
	_net = MatchNet.mode()
	if _net != "":
		_side = idx.find(MatchNet.mine())
		if _side >= 0: active = _side
		_sent = _side >= 0 and _ready_team(idx[_side])
		if _net == "host": Net.action.connect(_on_remote)
		else: Net.game_event.connect(_on_event)
	if not s.config.scoutMode: body.add_child(MatchUI.bonus_banner(s))
	_tabs = W.hbox(10)
	body.add_child(_tabs)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	_content = W.vbox(12)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_content)
	_foot = W.vbox(0)
	body.add_child(_foot)
	_render()

func _team(k: int) -> Dictionary: return s.teams[idx[k]]

func _xi(k: int) -> Array:
	var team := _team(k)
	var out := []
	for n in lineups[k]:
		for p in team.squad:
			if p.name == n: out.append(p); break
	return out

func _find(k: int, n: String) -> Dictionary:
	for p in _team(k).squad:
		if p.name == n: return p
	return {}

func _render() -> void:
	for c in _tabs.get_children(): c.queue_free()
	for c in _content.get_children(): c.queue_free()
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	if _net != "" and (_side < 0 or _sent):
		_render_waiting()
		return
	var titles := {xi = "Select your Starting XI", impact = "Name your Impact Player", batting = "Set the batting order", bowling = "Build your bowling plan"}
	var subs := {xi = "Choose 11. The rest stay in reserve; a squad of 11 or fewer all play.",
		impact = "15-player squads may select one impact option from outside the Starting XI.",
		batting = "Arrange the batting order. Any player can bat anywhere: drag a card, or use its arrows.",
		bowling = "Select capable bowling options and order your preferred rotation. Match limits still apply."}
	_title.text = String(titles[stage_id]).to_upper()
	team_colors(Color(_team(active).color), 0.55)
	_sub.text = subs[stage_id]
	_build_tabs()
	match stage_id:
		"xi": _render_xi()
		"impact": _render_impact()
		"batting": _render_batting()
		"bowling": _render_bowling()
	_content.modulate.a = 0.0
	_content.create_tween().tween_property(_content, "modulate:a", 1.0, 0.25 / FX.spd())

func _build_tabs() -> void:
	for k in 2:
		var t := _team(k)
		var on := k == active
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = "  %s  ·  %s  " % [t.abbreviation, t.name]
		b.add_theme_font_override("font", UITheme.display)
		b.add_theme_font_size_override("font_size", 18)
		var col := Color(t.color)
		b.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.NAVY.lerp(col, 0.3 if on else 0.06), 0.95), 12, (col.lightened(0.35) * 1.2) if on else Color(1, 1, 1, 0.12), 2 if on else 1))
		b.add_theme_stylebox_override("hover", UITheme.box(Color(UITheme.NAVY.lerp(col, 0.2), 0.95), 12, col.lightened(0.3), 2))
		b.add_theme_color_override("font_color", UITheme.TEXT if on else UITheme.SILVER)
		b.custom_minimum_size = Vector2(300, 48)
		b.pressed.connect(func(): active = k; AudioManager.play("tick"); _render())
		if _net != "" and k != _side:
			# the other team prepares on its own laptop, in secret
			b.disabled = true
			b.text = "  %s  ·  %s  " % [t.abbreviation, "READY ✓" if _ready_team(idx[k]) else "PREPARING ON THEIR LAPTOP…"]
			b.add_theme_stylebox_override("disabled", UITheme.box(Color(UITheme.NAVY, 0.6), 12, Color(1, 1, 1, 0.1), 1))
			b.add_theme_color_override("font_disabled_color", UITheme.GREEN if _ready_team(idx[k]) else UITheme.MUTED)
		_tabs.add_child(b)
	_tabs.add_child(W.spacer())
	_tabs.add_child(UITheme.label("STEP %d OF %d" % [_steps().find(stage_id) + 1, _steps().size()], 14, UITheme.GOLD, UITheme.display))

func _steps() -> Array:
	var st := []
	if MatchFlow.needs_xi_step(s): st.append("xi")
	if MatchFlow.has_impact_step(s): st.append("impact")
	st.append_array(["batting", "bowling"])
	return st

func _bar(left: Control, right: Array) -> HBoxContainer:
	var h := W.hbox(10)
	h.add_child(left)
	h.add_child(W.spacer())
	for r in right: h.add_child(r)
	return h

func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return g

# ------------------------------------------------------------------ XI
func _render_xi() -> void:
	var k := active
	var team := _team(k)
	var col := Color(team.color)
	_content.add_child(_bar(UITheme.label("PLAYING XI — %d/%d SELECTED" % [lineups[k].size(), MatchFlow.xi_size(team)], 16, UITheme.GOLD_LIGHT, UITheme.display), [
		W.small_button("✦ AI SUGGESTED XI", func(): lineups[k] = MatchFlow.suggested_xi(team.squad); _render()),
		W.small_button("CLEAR SELECTION", func(): lineups[k] = []; _render())]))
	var g := _grid()
	for p in team.squad:
		var sel: bool = lineups[k].has(p.name)
		var sub := "%s · BAT %d · BOWL %d · FIELD %d%s%s" % [p.role, p.batting, p.bowling, p.fielding,
			" · WK %d" % p.get("wicketkeeping", 70) if MatchFlow.eligible_keeper(p) else "", " · BOWLING OPTION" if MatchFlow.is_bowling_option(p) else ""]
		g.add_child(MatchUI.select_card(p, sel, col, sub, func():
			if lineups[k].has(p.name): lineups[k].erase(p.name)
			elif lineups[k].size() < 11: lineups[k].append(p.name)
			_render()))
	_content.add_child(g)
	var need: int = MatchFlow.xi_size(team) - lineups[k].size()
	_content.add_child(_balance(team, lineups[k], "Select %d more player%s to confirm." % [need, "" if need == 1 else "s"] if need > 0 else "XI complete · warnings never block selection.", UITheme.RED if need > 0 else UITheme.GREEN))
	# a team that bought fewer than 11 plays with everyone it has
	var ready: bool = _sides().all(func(i): return lineups[i].size() == MatchFlow.xi_size(_team(i)))
	var go := FancyButton.make("CONFIRM BOTH XIs  →" if _net == "" else "CONFIRM XI  →", true, 320)
	go.disabled = not ready
	go.modulate.a = 1.0 if ready else 0.45
	go.pressed.connect(_after_xi)
	_foot.add_child(_bar(UITheme.label("%d RESERVES" % (team.squad.size() - lineups[k].size()), 14, UITheme.MUTED, UITheme.display), [go]))

## Team balance of the chosen players: role counts, bowling options, pace and
## spin, average rating, then a status note. Amber chips are worth a look.
func _balance(team: Dictionary, names: Array, note: String, note_col: Color) -> Control:
	var picked: Array = team.squad.filter(func(p): return names.has(p.name))
	var h := W.hbox(8)
	h.add_child(UITheme.label("TEAM BALANCE", 14, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 2)))
	var count := func(r): return picked.filter(func(p): return p.role == r).size()
	var opts := picked.filter(MatchFlow.is_bowling_option)
	var spin := opts.filter(MatchFlow.is_spinner).size()
	var avg := 0.0
	for p in picked: avg += float(p.overall)
	avg /= maxf(1.0, picked.size())
	var warn := Color(1, 0.72, 0.4)
	for c in [["BAT %d" % count.call("Batter"), UITheme.ROLE_COLORS.Batter], ["WK %d" % count.call("Wicketkeeper"), UITheme.ROLE_COLORS.Wicketkeeper if count.call("Wicketkeeper") > 0 or picked.is_empty() else warn],
			["AR %d" % count.call("All-rounder"), UITheme.ROLE_COLORS["All-rounder"]], ["BOWL %d" % count.call("Bowler"), UITheme.ROLE_COLORS.Bowler],
			["%d BOWLING OPTIONS" % opts.size(), UITheme.SILVER if opts.size() >= 5 or picked.is_empty() else warn], ["PACE %d · SPIN %d" % [opts.size() - spin, spin], UITheme.SILVER],
			["AVG OVR %d" % roundi(avg), UITheme.TEXT]]:
		h.add_child(W.tag(c[0], c[1], 13))
	h.add_child(W.spacer())
	h.add_child(UITheme.label(note, 15, note_col))
	return h

## prepareNextStage(): orders, keepers and bowling lists follow the new XIs.
func _after_xi() -> void:
	for k in 2:
		var xi := _xi(k)
		if not (orders[k].size() == lineups[k].size() and orders[k].all(func(n): return lineups[k].has(n))): orders[k] = lineups[k].duplicate()
		if keepers[k] == null or not lineups[k].has(keepers[k]): keepers[k] = MatchFlow.default_keeper(xi)
		bowl_opts[k] = bowl_opts[k].filter(func(n): return lineups[k].has(n)) if bowl_opts[k].size() else MatchFlow.bowling_order(xi)
		bowl_plans[k] = bowl_plans[k].filter(func(n): return lineups[k].has(n)) if bowl_plans[k].size() else MatchFlow.bowling_order(xi)
		if bowl_opts[k].is_empty(): bowl_opts[k] = MatchFlow.bowling_order(xi)
		if bowl_plans[k].is_empty(): bowl_plans[k] = bowl_opts[k].duplicate()
	stage_id = "impact" if MatchFlow.has_impact_step(s) else "batting"
	active = _first()
	AudioManager.play("ui_confirm")
	_render()

# ------------------------------------------------------------------ impact
func _render_impact() -> void:
	var k := active
	var team := _team(k)
	_content.add_child(UITheme.label("PLAYING XI + 1 IMPACT PLAYER · Starting XI is locked. Pick exactly one of the reserves." if MatchFlow.has_reserves(team) else "No reserves in this squad: everyone plays, so there is no impact player to name.", 15, UITheme.SILVER))
	var g := _grid()
	for p in team.squad.filter(func(p): return not lineups[k].has(p.name)):
		g.add_child(MatchUI.select_card(p, impacts[k] == p.name, Color(team.color), "%s · Reserve · Impact eligible" % p.role, func(): impacts[k] = p.name; _render()))
	_content.add_child(g)
	var with_impact: Array = lineups[k].duplicate()
	if impacts[k] != null: with_impact.append(impacts[k])
	_content.add_child(_balance(team, with_impact, "XI + impact player" if impacts[k] != null else "Starting XI", UITheme.SILVER))
	var ready: bool = _sides().all(func(i): return impacts[i] != null or not MatchFlow.has_reserves(_team(i)))
	var go := FancyButton.make("CONTINUE TO BATTING ORDER  →", true, 380)
	go.disabled = not ready
	go.modulate.a = 1.0 if ready else 0.45
	go.pressed.connect(func(): active = _first(); stage_id = "batting"; _render())
	_foot.add_child(_bar(UITheme.label("1 IMPACT PLAYER SELECTED" if impacts[k] != null else ("SELECT ONE IMPACT PLAYER" if MatchFlow.has_reserves(team) else "NO RESERVES"), 14, UITheme.GOLD_LIGHT if impacts[k] != null else UITheme.MUTED, UITheme.display), [go]))

# ------------------------------------------------------------------ batting
func _render_batting() -> void:
	var k := active
	var team := _team(k)
	var col := Color(team.color)
	var xi := _xi(k)
	_content.add_child(_bar(UITheme.label("%s · BATTING ORDER" % team.name.to_upper(), 16, UITheme.GOLD_LIGHT, UITheme.display), [
		_preset_btn("✦ AI OPTIMIZE", "balanced"), _preset_btn("BALANCED ORDER", "balanced"), _preset_btn("AGGRESSIVE ORDER", "aggressive"),
		W.small_button("RESET ORDER", func(): orders[k] = lineups[k].duplicate(); _render())]))
	var rail := W.hbox(8)
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	var n: int = maxi(1, orders[k].size())
	var cw := minf(190.0, (1760.0 - 8.0 * (n - 1)) / n)
	for i in orders[k].size():
		var p := _find(k, orders[k][i])
		var card := _BatCard.new()
		card.screen = self
		card.index = i
		card.custom_minimum_size = Vector2(cw, 0)
		var top: bool = i < 2
		var sb := UITheme.box(Color(UITheme.NAVY.lerp(col, 0.4 if top else 0.14), 0.97), 14, col.lightened(0.3) if top else UITheme.EDGE, 2 if top else 1)
		card.add_theme_stylebox_override("panel", sb)
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		var v := W.vbox(4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(W.margin(v, 8))
		var hd := W.hbox(4)
		hd.add_child(UITheme.label(str(i + 1), 34, UITheme.GOLD_LIGHT if top else UITheme.SILVER, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		hd.add_child(W.spacer())
		hd.add_child(UITheme.label("⠿", 20, UITheme.MUTED))
		v.add_child(hd)
		var tile := SquadView.player_tile(p, Vector2(cw - 16, 168), false)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(tile)
		v.add_child(UITheme.label("OPENER" if top else String(UITheme.ROLE_SHORT.get(p.role, p.role)), 16, UITheme.GOLD_LIGHT if top else UITheme.ROLE_COLORS.get(p.role, UITheme.SILVER), UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UITheme.label("BAT %d" % p.batting, 22, UITheme.TEXT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
		var ar := W.hbox(6)
		ar.alignment = BoxContainer.ALIGNMENT_CENTER
		var lf := _arrow("◀", func(): _move(i, i - 1), i == 0, "Bat earlier")
		var rt := _arrow("►", func(): _move(i, i + 1), i == orders[k].size() - 1, "Bat later")
		ar.add_child(lf); ar.add_child(rt)
		v.add_child(ar)
		for c in v.find_children("*", "Control", true, false):
			if not c is BaseButton: c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.get_child(0).mouse_filter = Control.MOUSE_FILTER_IGNORE
		rail.add_child(card)
	_content.add_child(rail)
	# keepers
	var kh := W.hbox(14)
	kh.add_child(UITheme.label("STARTING WICKETKEEPER", 14, UITheme.GOLD, UITheme.display))
	var elig := xi.filter(MatchFlow.eligible_keeper)
	var names: Array = ["Select eligible wicketkeeper"] + elig.map(func(p): return "%s · %d" % [p.name, p.get("wicketkeeping", 70)])
	var cur := 0
	for i in elig.size(): if elig[i].name == keepers[k]: cur = i + 1
	var ko := W.option(names, cur)
	ko.custom_minimum_size.x = 340
	ko.item_selected.connect(func(i): keepers[k] = elig[i - 1].name if i > 0 else null; _render())
	kh.add_child(ko)
	kh.add_child(UITheme.label("BACKUP", 14, UITheme.GOLD, UITheme.display))
	var res: Array = team.squad.filter(func(p): return not lineups[k].has(p.name) and MatchFlow.eligible_keeper(p))
	var bcur := 0
	for i in res.size(): if res[i].name == backups[k]: bcur = i + 1
	var bo := W.option(["No backup keeper"] + res.map(func(p): return p.name), bcur)
	bo.custom_minimum_size.x = 280
	bo.item_selected.connect(func(i): backups[k] = res[i - 1].name if i > 0 else null; _render())
	kh.add_child(bo)
	_content.add_child(kh)
	if keepers[k] == null: _content.add_child(UITheme.label("No eligible wicketkeeper selected. Catch and stumping performance may be reduced.", 14, UITheme.RED))
	if backups[k] == null: _content.add_child(UITheme.label("NO BACKUP WICKETKEEPER · The Playing XI has no reserve keeper if the starter cannot continue.", 14, Color(1, 0.7, 0.4)))
	var go := FancyButton.make("CONFIGURE AWAY BATTING ORDER  →" if _away_next() else "CONTINUE TO BOWLING PLAN  →", true, 420)
	go.pressed.connect(func():
		AudioManager.play("ui_confirm")
		if _away_next(): active = 1
		else:
			active = _first()
			stage_id = "bowling"
		_render())
	_foot.add_child(_bar(W.spacer(), [go]))

func _arrow(text: String, cb: Callable, off: bool, tip: String) -> FancyButton:
	var b := W.small_button(text, cb)
	b.disabled = off
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(52, 40)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBoxFlat = UITheme.get_theme().get_stylebox(st, "Button").duplicate()
		sb.content_margin_left = 6; sb.content_margin_right = 6; sb.content_margin_top = 4; sb.content_margin_bottom = 4
		b.add_theme_stylebox_override(st, sb)
	return b

func _preset_btn(text: String, style: String) -> FancyButton:
	var b := W.small_button(text, func(): pass)
	for c in b.pressed.get_connections(): b.pressed.disconnect(c.callable)
	b.pressed.connect(func():
		var k := active
		var manual: bool = orders[k] != lineups[k]
		var key := text + str(k)
		if manual and _confirm_arm != key:
			# original asks before replacing a hand-made order
			_confirm_arm = key
			b.text = "REPLACE YOUR ORDER?"
			AudioManager.play("bid_blocked", 1.3, -8.0)
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(b) and _confirm_arm == key:
					_confirm_arm = ""
					b.text = text)
			return
		_confirm_arm = ""
		orders[k] = MatchFlow.batting_order(_xi(k), style)
		AudioManager.play("ui_confirm")
		_render())
	return b

func _move(from: int, to: int) -> void:
	var o: Array = orders[active]
	if to < 0 or to >= o.size() or from == to: return
	var n = o[from]
	o.remove_at(from)
	o.insert(to, n)
	AudioManager.play("tick", 1.2)
	_render()

## Batting order card: drag it onto another card to move it there.
class _BatCard extends PanelContainer:
	var screen
	var index := 0
	func _get_drag_data(_p: Vector2) -> Variant:
		var prev := duplicate(0) as Control
		prev.modulate.a = 0.75
		prev.size = size
		var holder := Control.new()
		holder.add_child(prev)
		prev.position = -size / 2
		set_drag_preview(holder)
		modulate.a = 0.35
		return {bat_row = index}
	func _can_drop_data(_p: Vector2, data: Variant) -> bool:
		return data is Dictionary and data.has("bat_row")
	func _drop_data(_p: Vector2, data: Variant) -> void:
		screen._move(int(data.bat_row), index)
	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END: modulate.a = 1.0

# ------------------------------------------------------------------ bowling
func _render_bowling() -> void:
	var k := active
	var team := _team(k)
	var xi := _xi(k)
	var th := W.hbox(12)
	th.add_child(UITheme.label("%s · BOWLING STRATEGY" % team.name.to_upper(), 16, UITheme.GOLD_LIGHT, UITheme.display))
	th.add_child(W.spacer())
	th.add_child(UITheme.label("NUMBER = PLACE IN THE ROTATION   ·   TACTIC PRESET", 16, UITheme.MUTED, UITheme.display))
	var to := W.option(MatchFlow.TACTICS, maxi(0, MatchFlow.TACTICS.find(tactics[k])))
	to.custom_minimum_size.x = 260
	to.item_selected.connect(func(i):
		tactics[k] = MatchFlow.TACTICS[i]
		bowl_plans[k] = MatchFlow.tactic_plan(bowl_opts[k], xi, tactics[k])
		_render())
	th.add_child(to)
	_content.add_child(th)
	var rail := W.hbox(8)
	rail.alignment = BoxContainer.ALIGNMENT_CENTER
	var cnt := maxi(1, xi.size())
	var cw := minf(190.0, (1760.0 - 8.0 * (cnt - 1)) / cnt)
	for p in xi:
		var capable := MatchFlow.is_bowling_option(p)
		var selectable: bool = p.bowling > 0
		var on: bool = bowl_opts[k].has(p.name)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(cw, 0)
		card.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(Color(team.color), 0.4 if on else 0.06), 0.97), 14, Color(team.color).lightened(0.3) if on else UITheme.EDGE, 2 if on else 1))
		card.tooltip_text = "%s · %s" % [p.name, p.get("bowlingStyle", p.get("bowl", "No regular bowling style"))]
		var v := W.vbox(4)
		card.add_child(W.margin(v, 8))
		var pr: int = bowl_plans[k].find(p.name)
		v.add_child(UITheme.label("%d" % (pr + 1) if on and pr >= 0 else "—", 34, UITheme.CYAN if on else UITheme.MUTED, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER))
		var tile := SquadView.player_tile(p, Vector2(cw - 16, 158), false)
		tile.modulate = Color.WHITE if capable or on else Color(0.6, 0.6, 0.65)
		v.add_child(tile)
		v.add_child(UITheme.label("SPIN" if MatchFlow.is_spinner(p) else ("PACE" if capable else "PART-TIME"), 16, UITheme.GOLD_LIGHT if capable else UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(UITheme.label("BOWL %d" % p.bowling, 22, UITheme.TEXT if capable else UITheme.SILVER, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
		var cb := _arrow("✓ BOWLS" if on else "+ ADD", func():
			if bowl_opts[k].has(p.name): bowl_opts[k].erase(p.name)
			else: bowl_opts[k].append(p.name)
			bowl_plans[k] = bowl_opts[k].duplicate()
			_render(), not selectable, "Use as a bowler")
		cb.custom_minimum_size.x = 0
		cb.add_theme_font_size_override("font_size", 16)
		cb.clip_text = true
		if on: cb.add_theme_color_override("font_color", UITheme.GREEN)
		v.add_child(cb)
		rail.add_child(card)
	_content.add_child(rail)
	var warn := ""
	if bowl_opts[k].size() < 2: warn = "LIMITED BOWLING OPTIONS · This may increase fatigue and restrict rotation."
	elif not xi.any(func(p): return MatchFlow.is_bowling_option(p) and MatchFlow.is_spinner(p)): warn = "NO SPECIALIST SPINNER · Opponents may settle against pace."
	else: warn = "Bowling options are based on bowling attributes, not role labels."
	_content.add_child(UITheme.label(warn, 14, Color(1, 0.7, 0.4) if warn.begins_with("LIMITED") or warn.begins_with("NO ") else UITheme.MUTED))
	var ph := W.hbox(12)
	ph.add_child(UITheme.label("PRIORITY / ROTATION · OPENS THE BOWLING", 13, UITheme.MUTED, UITheme.display))
	var first = bowl_plans[k][0] if bowl_plans[k].size() else null
	var po := W.option(["AI rotation"] + bowl_opts[k], (bowl_opts[k].find(first) + 1) if first != null and tactics[k] == "CUSTOM" else 0)
	po.custom_minimum_size.x = 300
	po.item_selected.connect(func(i):
		if i == 0: bowl_plans[k] = bowl_opts[k].duplicate()
		else:
			var n: String = bowl_opts[k][i - 1]
			bowl_plans[k] = [n] + bowl_opts[k].filter(func(x): return x != n)
			tactics[k] = "CUSTOM"
		_render())
	ph.add_child(po)
	_content.add_child(ph)
	var go := FancyButton.make("CONFIGURE AWAY STRATEGY  →" if _away_next() else "SAVE MATCH PREPARATION  →", true, 400)
	go.pressed.connect(func():
		AudioManager.play("ui_confirm")
		if _away_next():
			active = 1
			_render()
		elif _net != "": _submit()
		else: _finish())
	_foot.add_child(_bar(UITheme.label("HOME TEAM STRATEGY" if active == 0 else "AWAY TEAM STRATEGY", 14, UITheme.MUTED, UITheme.display), [go]))

func _finish() -> void:
	for k in 2:
		var key := str(idx[k])
		m.lineups[key] = orders[k].duplicate()
		m.impactPlayers[key] = impacts[k]
		m.wicketkeepers[key] = keepers[k]
		m.backupKeepers[key] = backups[k]
		m.bowlingOptions[key] = bowl_opts[k].duplicate()
		m.bowlingPlans[key] = bowl_plans[k].duplicate()
	m.prepared = true
	s.screen = "toss"
	Router.go("res://scenes/toss.tscn")

# ------------------------------------------------------------------ online
func _sides() -> Array: return [_side] if _net != "" else [0, 1]
func _first() -> int: return _side if _net != "" and _side >= 0 else 0
## Offline the home side's step is followed by the away side's.
func _away_next() -> bool: return _net == "" and active == 0

## A side has saved its preparation. The host keeps what was sent in
## activeMatch.netPrep (players never see it: NetSession.public_state).
func _ready_team(team: int) -> bool:
	return Array(m.get("netReady", [])).has(str(team))

## One side's match preparation, as saved into activeMatch.
func _prep(k: int) -> Dictionary:
	return {lineup = orders[k].duplicate(), impact = impacts[k], keeper = keepers[k], backup = backups[k],
		bowlOpts = bowl_opts[k].duplicate(), bowlPlans = bowl_plans[k].duplicate()}

func _submit() -> void:
	if _sent or _side < 0: return
	_sent = true
	if _net == "client": Net.send_act({kind = "lineup", d = _prep(_side)})
	else: _take(idx[_side], _prep(_side))
	_render()

func _render_waiting() -> void:
	_title.text = "MATCH PREPARATION"
	_sub.text = "Each team picks its XI, batting order and bowling plan on its own laptop."
	var v := W.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in 2:
		var t := _team(k)
		var row := W.hbox(16)
		row.add_child(W.crest(t.abbreviation, Color(t.color), 58))
		var nv := W.vbox(0)
		nv.custom_minimum_size.x = 420
		nv.add_child(UITheme.label(String(t.name).to_upper(), 30, UITheme.TEXT, UITheme.heading(700)))
		nv.add_child(UITheme.label(String(t.get("participant", "")), 17, UITheme.SILVER))
		row.add_child(nv)
		var ok := _ready_team(idx[k])
		var tg := W.tag("READY ✓" if ok else "PREPARING…", UITheme.GREEN if ok else UITheme.SILVER, 18)
		tg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tg)
		v.add_child(row)
	var left := [0, 1].filter(func(k): return not _ready_team(idx[k]))
	if left.size():
		var names := " and ".join(left.map(func(k): return MatchNet.who(idx[k])))
		var k0: int = left[0]
		v.add_child(MatchNet.waiting("Waiting for %s to save their match preparation…" % names, idx[k0], func(): _step_in(k0)))
	_content.add_child(v)
	_tabs.add_child(UITheme.label("YOUR PREPARATION IS SAVED · THE TOSS IS NEXT" if _sent else "YOU'RE WATCHING THIS MATCH", 16, UITheme.GOLD, UITheme.display))

## Host: decide for a side that has gone quiet (the AI's suggestion).
func _step_in(k: int) -> void:
	if _ready_team(idx[k]): return
	var team := _team(k)
	var xi_names: Array = MatchFlow.suggested_xi(team.squad) if team.squad.size() > 11 else team.squad.map(func(p): return p.name)
	var xi: Array = team.squad.filter(func(p): return xi_names.has(p.name))
	var res: Array = team.squad.filter(func(p): return not xi_names.has(p.name))
	res.sort_custom(func(a, b): return MatchFlow.ai_score(a) > MatchFlow.ai_score(b))
	var bo := MatchFlow.bowling_order(xi)
	_take(idx[k], {lineup = xi_names, impact = res[0].name if MatchFlow.has_impact_step(s) and res.size() else null,
		keeper = MatchFlow.default_keeper(xi), backup = null, bowlOpts = bo, bowlPlans = bo.duplicate()})

## Host: a side's preparation is in (from its laptop or decided for it).
func _take(team: int, d: Dictionary) -> void:
	var k := idx.find(team)
	if k < 0 or _ready_team(team): return
	var clean := _clean(k, d)
	if clean.is_empty(): return
	var got: Dictionary = m.get("netPrep", {})
	got[str(team)] = clean
	m.netPrep = got
	var ready: Array = Array(m.get("netReady", [])).duplicate()
	ready.append(str(team))
	m.netReady = ready
	Game.autosave()
	Net.send_event("lineup_in", {team = team})
	if not (_ready_team(idx[0]) and _ready_team(idx[1])):
		_status_changed()
		return
	for kk in 2:
		var key := str(idx[kk])
		var p: Dictionary = got[key]
		m.lineups[key] = p.lineup
		m.impactPlayers[key] = p.impact
		m.wicketkeepers[key] = p.keeper
		m.backupKeepers[key] = p.backup
		m.bowlingOptions[key] = p.bowlOpts
		m.bowlingPlans[key] = p.bowlPlans
	m.erase("netReady")
	m.erase("netPrep")
	m.prepared = true
	s.screen = "toss"
	Router.go("res://scenes/toss.tscn")

## Host: only real players of that squad, an XI of the right size.
func _clean(k: int, d: Dictionary) -> Dictionary:
	var team := _team(k)
	var names: Array = team.squad.map(func(p): return String(p.name))
	var pick := func(v) -> Array:
		var out := []
		if v is Array:
			for n in v:
				if names.has(String(n)) and not out.has(String(n)): out.append(String(n))
		return out
	var lineup: Array = pick.call(d.get("lineup"))
	if lineup.size() != MatchFlow.xi_size(team): return {}
	var one := func(v, inside: bool):
		if v == null or not names.has(String(v)) or lineup.has(String(v)) != inside: return null
		return String(v)
	var xi: Array = team.squad.filter(func(p): return lineup.has(p.name))
	var opts: Array = pick.call(d.get("bowlOpts")).filter(func(n): return lineup.has(n))
	if opts.is_empty(): opts = MatchFlow.bowling_order(xi)
	var plans: Array = pick.call(d.get("bowlPlans")).filter(func(n): return lineup.has(n))
	if plans.is_empty(): plans = opts.duplicate()
	return {lineup = lineup, impact = one.call(d.get("impact"), false), keeper = one.call(d.get("keeper"), true),
		backup = one.call(d.get("backup"), false), bowlOpts = opts, bowlPlans = plans}

func _on_remote(team: int, d: Dictionary) -> void:
	if not is_inside_tree() or String(d.get("kind", "")) != "lineup": return
	if d.get("d") is Dictionary: _take(team, d.d)

## Player: the host's game changed (a side is ready).
func _on_event(e: String, _p: Dictionary) -> void:
	if not is_inside_tree() or e != "lineup_in": return
	s = Game.state
	var am := MatchFlow.am(s)
	if am.is_empty(): return
	m = am
	_status_changed()

func _status_changed() -> void:
	if _side < 0 or _sent: _render()
	else:
		# still preparing: only the other team's tab changes
		for c in _tabs.get_children(): c.queue_free()
		_build_tabs()
