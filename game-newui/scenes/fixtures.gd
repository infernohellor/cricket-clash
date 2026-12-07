extends ScreenBase
## The tournament hub (original 'fixtures' screen, extended): fixtures and
## points table, the knockout bracket, season awards and every player's
## figures.

const Gaz := preload("res://scenes/gazette.gd")
const Finale := preload("res://scenes/finale.gd")
const ScoutArchives := preload("res://scenes/scout_archives.gd")
const ScoutDist := preload("res://scenes/scout_distribution.gd")
const TABS := ["FIXTURES & TABLE", "BRACKET", "AWARDS", "PLAYER STATS"]
const COLS := [["player", "PLAYER", 0], ["team", "TEAM", 74], ["runs", "RUNS", 80], ["balls", "BALLS", 80], ["sr", "SR", 80], ["fours", "4s", 64], ["sixes", "6s", 64],
	["wickets", "WKTS", 80], ["overs", "OVERS", 84], ["eco", "ECON", 84], ["catches", "CT", 60], ["awards", "POTM", 74]]

var tab := 0
var _holder: VBoxContainer
var _list: VBoxContainer
var _sort := "runs"
var _team_filter := -1

func _build() -> void:
	var s := Game.state
	if s.teams.is_empty():
		Router.go.call_deferred("res://scenes/main_menu.tscn")
		return
	s.screen = "fixtures"
	var fx := MatchFlow.fixtures(s)
	var done := int(s.fixtureIndex)
	set_header("SQUAD ROOM", "res://scenes/squads.tscn", "🏆  TOURNAMENT HUB · %s" % String(s.tournamentName).to_upper(), "Fixtures & standings.",
		"%d of %d league matches completed · round-robin league%s." % [done, fx.size(), " followed by playoffs" if s.teams.size() > 2 else ""])
	var bar := W.hbox(10)
	var seg := W.Segmented.new(TABS, tab)
	seg.picked.connect(func(i): tab = i; _show_tab())
	bar.add_child(seg)
	bar.add_child(W.spacer())
	bar.add_child(W.small_button("FRANCHISE HQ", func():
		load("res://scenes/hq.gd").return_to = "res://scenes/fixtures.tscn"
		Router.go("res://scenes/hq.tscn")))
	if not Career.edition(_latest_edition()).is_empty():
		bar.add_child(W.small_button("📰 GAZETTE", _open_gazette))
	# online Scout Mode: this laptop's own secret card, until the files are opened
	if not s.scout.get("finalResult") and not ScoutDist.my_card().is_empty():
		bar.add_child(W.small_button("🕵 MY SECRET CARD", func(): ScoutDist.show_card(self, ScoutDist.my_card())))
	if s.scout.get("enabled", false) and s.scout.get("finalResult"):
		bar.add_child(W.small_button("🗂 INTELLIGENCE REPORT" if s.scout.get("declassified", false) else "🏆 TOURNAMENT FINALE", _open_finale))
	elif MatchFlow.champion(s) >= 0:
		bar.add_child(W.small_button("🏆 TOURNAMENT FINALE", _open_finale))
	var old: Array = Career.data().scoutArchives.filter(func(a): return a.tournamentId != s.tournamentId)
	if old.size():
		bar.add_child(W.small_button("SCOUT ARCHIVES · %d" % old.size(), func():
			ScoutArchives.return_to = "res://scenes/fixtures.tscn"
			Router.go("res://scenes/scout_archives.tscn")))
	body.add_child(bar)
	body.add_child(_progress_track())
	_holder = W.vbox(0)
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_holder)
	_show_tab(false)
	_announce.call_deferred()

## Tournament moments, each shown once: teams that clinch a playoff place,
## the playoff line-up when the league ends, and the final. Only the latest
## pending moment is presented; anything older is marked seen quietly.
## Returns what was shown ("" = nothing), for the tests.
func _announce() -> String:
	var s := Game.state
	var n: int = s.teams.size()
	if n < 3 or not is_inside_tree(): return ""
	var seen: Array = s.get("hubSeen", [])
	var champ := MatchFlow.champion(s) >= 0
	var league_done := int(s.fixtureIndex) >= MatchFlow.fixtures(s).size()
	var cards := MatchFlow.playoff_cards(s)
	var fin: Dictionary = cards[-1]
	var q := MatchFlow.qualification(s)
	var newq := []
	var newe := []
	for i in n:
		var st: String = q.get(i, "")
		var key := "%s:%s" % [st, s.teams[i].name]
		if st != "" and not seen.has(key):
			seen.append(key)
			(newq if st == "Q" else newe).append(i)
	var stage := ""
	if league_done and not seen.has("playoffs"):
		seen.append("playoffs")
		stage = "playoffs"
	if league_done and int(fin.home) >= 0 and int(fin.away) >= 0 and not fin.played and not seen.has("final"):
		seen.append("final")
		stage = "final"
	s.hubSeen = seen
	Game.autosave()
	if champ: return ""
	var tname := String(s.tournamentName).to_upper()
	match stage:
		"final":
			StageBanner.show_on(self, {eyebrow = "%s · CHAMPIONSHIP" % tname, title = "THE FINAL", pairs = [[fin.home, fin.away]],
				footer = "One match for the trophy.", hold = 2.6})
			FX.flash(self, Color(UITheme.GOLD, 0.25), 0.5)
		"playoffs":
			StageBanner.show_on(self, {eyebrow = "LEAGUE STAGE COMPLETE", title = "PLAYOFFS",
				pairs = [[cards[0].home, cards[0].away], [cards[1].home, cards[1].away]],
				footer = "Seeds 1 v 4 and 2 v 3 · the winners meet in the final.", hold = 2.6})
		_:
			if newq.size():
				StageBanner.show_on(self, {eyebrow = "PLAYOFF PLACE SECURED", title = "QUALIFIED", teams = newq,
					footer = "Through to the %s whatever happens next." % ("semi-finals" if n >= 4 else "final"), sound = "qualified", hold = 2.2})
				var cols := newq.map(func(i): return Color(s.teams[i].color))
				cols.append(Color.WHITE)
				FX.confetti(self, cols, 140)
				AudioManager.play("cheer", 1.0, -6.0)
			if newe.size():
				var names := ", ".join(newe.map(func(i): return String(s.teams[i].name)))
				W.toast(self, "%s can no longer reach the playoffs." % names, UITheme.MUTED, 3.2)
	return stage if stage != "" else ("qualified" if newq.size() else ("eliminated" if newe.size() else ""))

func _latest_edition() -> String:
	var l := Career.editions(Game.state.tournamentId)
	return l[-1].id if l.size() else ""

func _open_gazette() -> void:
	Gaz.open_id = ""
	Gaz.return_to = ""
	Game.state.gazetteId = _latest_edition()
	Router.go("res://scenes/gazette.tscn")

func _open_finale() -> void:
	Finale.archive_id = ""
	Router.go("res://scenes/finale.tscn")

func _show_tab(animate := true) -> void:
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	match tab:
		0: _fixtures_tab()
		1: _bracket_tab()
		2: _awards_tab()
		3: _stats_tab()
	if animate:
		_holder.modulate.a = 0.0
		_holder.create_tween().tween_property(_holder, "modulate:a", 1.0, 0.25)

# ------------------------------------------------------------------ fixtures
func _fixtures_tab() -> void:
	var s := Game.state
	var fx := MatchFlow.fixtures(s)
	var done := int(s.fixtureIndex)
	var row := W.hbox(22)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.add_child(row)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = W.vbox(12)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var champ := MatchFlow.champion(s)
	if champ >= 0: _list.add_child(_champion_card(champ))
	for i in fx.size():
		var f: Dictionary = fx[i]
		var status := "COMPLETED" if i < done else ("UP NEXT" if i == done else "UPCOMING")
		var btn := "Completed" if i < done else (_play_text("Play next match  →") if i == done else "Awaiting previous match")
		_list.add_child(_fixture_card("MATCH %02d · %s · %s" % [i + 1, f.round, status], f.home, f.away, btn, i == done,
			i < done, func(): _play(f.home, f.away, false, "league:%d" % i), false, "league:%d" % i))
	for c in MatchFlow.playoff_cards(s):
		var label := _play_text("Play semifinal  →" if c.semi else "Play final  →")
		if c.played: label = "Completed"
		_list.add_child(_fixture_card(c.label, c.home, c.away, label, c.enabled, c.played,
			func(): _play(c.home, c.away, c.semi, c.id), true, c.id))
	var side := _standings()
	side.custom_minimum_size.x = 560
	side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(side)
	# scroll the next playable fixture into view
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(scroll): return
	for c in _list.get_children():
		if c.has_meta("next"):
			scroll.scroll_vertical = maxi(0, int(c.position.y) - 80)
			break

## Online, the host starts every match; players are taken to it.
func _play_text(t: String) -> String:
	return "The host starts this match" if MatchNet.mode() == "client" else t

func _play(home: int, away: int, semi: bool, fid: String) -> void:
	if MatchNet.mode() == "client":
		W.toast(self, "The host starts each match. You'll be taken there automatically.", UITheme.GOLD_LIGHT)
		return
	if MatchFlow.start_match(Game.state, home, away, semi, fid):
		AudioManager.play("ui_confirm")
		Router.go("res://scenes/comparison.tscn")
	else:
		W.toast(self, "That fixture is not ready yet.", UITheme.RED)

func _read_report(ed: Dictionary) -> void:
	Gaz.open_id = ed.id
	Gaz.return_to = "res://scenes/fixtures.tscn"
	Router.go("res://scenes/gazette.tscn")

func _fixture_card(caption: String, home: int, away: int, btn_text: String, enabled: bool, complete: bool, cb: Callable, playoff := false, fid := "") -> Control:
	var s := Game.state
	var p := PanelContainer.new()
	var accent: Color = UITheme.GOLD if enabled else (Color(UITheme.GOLD, 0.25) if playoff else Color(1, 1, 1, 0.1))
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.067, 0.092, 0.92 if enabled else 0.78), 16, accent, 2 if enabled else 1, 16 if enabled else 0))
	if enabled: p.set_meta("next", true)
	var v := W.vbox(10)
	p.add_child(W.margin(v, 18))
	var top := W.hbox(10)
	top.add_child(UITheme.label(caption, 13, UITheme.GOLD if enabled else (UITheme.GOLD_LIGHT if playoff else UITheme.MUTED), UITheme.display))
	top.add_child(W.spacer())
	if complete:
		var r: Dictionary = s.get("fixtureResults", {}).get(fid, {})
		if r.has("comment"): top.add_child(UITheme.label("✓ " + String(r.comment).to_upper(), 13, UITheme.GREEN, UITheme.display))
	v.add_child(top)
	var h := W.hbox(16)
	h.add_child(_side(home, false))
	var vs := UITheme.label("VS", 22, UITheme.GOLD, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	vs.custom_minimum_size.x = 60
	h.add_child(vs)
	h.add_child(_side(away, true))
	var ed := Career.edition_for(s.tournamentId, fid) if complete else {}
	if not ed.is_empty():
		var rb := FancyButton.make("📰  READ THE REPORT", false, 270)
		rb.pressed.connect(func(): _read_report(ed))
		h.add_child(rb)
	else:
		var b := FancyButton.make(btn_text, enabled, 270)
		b.disabled = not enabled
		b.modulate.a = 1.0 if enabled else 0.45
		b.pressed.connect(cb)
		h.add_child(b)
	v.add_child(h)
	p.modulate.a = 1.0 if (enabled or not complete) else 0.82
	return p

func _side(i: int, right: bool) -> Control:
	var s := Game.state
	var h := W.hbox(12)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if i < 0 or i >= s.teams.size():
		h.add_child(UITheme.label("To be decided", 22, UITheme.MUTED, UITheme.display))
		return h
	var t: Dictionary = s.teams[i]
	var cr := W.crest(t.abbreviation, Color(t.color), 44)
	var v := W.vbox(0)
	v.add_child(UITheme.label(t.name, 22, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600)))
	v.add_child(UITheme.label(t.participant, 13, UITheme.MUTED))
	if right: h.add_child(W.spacer())
	h.add_child(cr)
	h.add_child(v)
	return h

func _standings() -> Control:
	var s := Game.state
	var pnl := W.panel("Points table", "Win = 2 points · %s%s" % ["top four reach the semi-finals" if s.teams.size() >= 4 else ("top two reach the final" if s.teams.size() == 3 else "one-match decider"),
		"  ·  Q qualified  ·  E out" if s.teams.size() > 2 else ""], "")
	var qual := MatchFlow.qualification(s)
	var v: VBoxContainer = pnl[1]
	var rows := MatchFlow.standings_rows(s)
	var order := MatchFlow.ranked(s)
	var head := W.hbox(10)
	for c in [["#", 34], ["TEAM", 0], ["W", 44], ["L", 44], ["PTS", 60]]:
		var l := UITheme.label(c[0], 12, UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER if c[1] else HORIZONTAL_ALIGNMENT_LEFT)
		if c[1]: l.custom_minimum_size.x = c[1]
		else: l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(l)
	v.add_child(head)
	var k := 0
	for i in order:
		var t: Dictionary = s.teams[i]
		var r: Dictionary = rows[i] if i < rows.size() else {w = 0, l = 0, pts = 0}
		var line := PanelContainer.new()
		var top: bool = k < (4 if s.teams.size() >= 4 else 2)
		line.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(Color(t.color), 0.14), 0.9), 10, Color(UITheme.GOLD, 0.35) if top and s.teams.size() > 2 else Color(1, 1, 1, 0.06), 1))
		var h := W.hbox(10)
		line.add_child(W.margin(h, 10))
		var n := UITheme.label("%02d" % (k + 1), 18, UITheme.GOLD if top else UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
		n.custom_minimum_size.x = 34
		h.add_child(n)
		h.add_child(W.crest(t.abbreviation, Color(t.color), 30))
		var nm := UITheme.label(t.name, 16, UITheme.TEXT, UITheme.display)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.clip_text = true
		h.add_child(nm)
		var q: String = qual.get(i, "")
		if q != "":
			var qb := UITheme.label(q, 14, Color.WHITE if q == "Q" else UITheme.MUTED, UITheme.heading(700), HORIZONTAL_ALIGNMENT_CENTER)
			qb.custom_minimum_size = Vector2(26, 26)
			qb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			qb.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.GREEN, 0.7) if q == "Q" else Color(1, 1, 1, 0.08), 4))
			qb.tooltip_text = "Qualified for the playoffs" if q == "Q" else "Cannot reach the playoffs"
			qb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			h.add_child(qb)
		if q == "E": line.modulate.a = 0.6
		for c in [[str(r.w), 44, UITheme.SILVER], [str(r.l), 44, UITheme.SILVER], [str(r.pts), 60, UITheme.GOLD_LIGHT]]:
			var l := UITheme.label(c[0], 20, c[2], UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
			l.custom_minimum_size.x = c[1]
			h.add_child(l)
		v.add_child(line)
		k += 1
	var btns := W.hbox(10)
	btns.add_child(W.small_button("REVIEW SQUADS", func(): Router.go("res://scenes/squads.tscn")))
	var lr = s.get("lastResult")
	if lr is Dictionary and lr.has("comment"):
		btns.add_child(W.small_button("LAST SCORECARD", func(): Router.go("res://scenes/results.tscn")))
	v.add_child(btns)
	return pnl[0]

func _champion_card(i: int) -> Control:
	var s := Game.state
	var t: Dictionary = s.teams[i]
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(Color(t.color), 0.28), 0.96), 18, UITheme.GOLD * 1.3, 2, 22))
	var h := W.hbox(20)
	p.add_child(W.margin(h, 22))
	var tr := TextureRect.new()
	tr.texture = load("res://assets/backgrounds/trophy.png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(84, 108)
	h.add_child(tr)
	var v := W.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UITheme.label("TOURNAMENT CHAMPIONS", 14, UITheme.GOLD, UITheme.display))
	v.add_child(UITheme.label(t.name, 40, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	v.add_child(UITheme.label("Led by %s · %s" % [t.participant, s.lastResult.get("comment", "")], 15, UITheme.SILVER))
	h.add_child(v)
	h.add_child(W.crest(t.abbreviation, Color(t.color), 84))
	p.ready.connect(func():
		await get_tree().create_timer(0.6).timeout
		if is_inside_tree(): FX.confetti(stage, [Color(t.color).lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 160))
	return p

## Season progress: league -> semi-finals -> final -> champions.
func _progress_track() -> Control:
	var s := Game.state
	var n: int = s.teams.size()
	var total := MatchFlow.fixtures(s).size()
	var done := mini(int(s.fixtureIndex), total)
	var league_done := done >= total
	var played: Array = s.playedPlayoffMatchups
	var champ := MatchFlow.champion(s)
	var stages := ["LEAGUE  %d/%d" % [done, total]]
	if n >= 4: stages.append("SEMI-FINALS  %d/2" % [int(played.has("playoff:semi-1")) + int(played.has("playoff:semi-2"))])
	if n >= 3: stages.append("FINAL")
	stages.append("CHAMPIONS" if champ < 0 else "CHAMPIONS · %s" % String(s.teams[champ].abbreviation))
	var cur := 0
	if champ >= 0: cur = stages.size() - 1
	elif league_done:
		cur = 1
		if n >= 4 and played.has("playoff:semi-1") and played.has("playoff:semi-2"): cur = 2
	var c := Control.new()
	c.custom_minimum_size.y = 50
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := [0.0]
	c.draw.connect(func():
		var w := c.size.x
		var y := 14.0
		var step := (w - 40.0) / maxf(1.0, stages.size() - 1)
		c.draw_line(Vector2(20, y), Vector2(w - 20, y), Color(1, 1, 1, 0.12), 3)
		c.draw_line(Vector2(20, y), Vector2(20 + step * cur * t[0], y), UITheme.GOLD, 3)
		for i in stages.size():
			var x := 20 + step * i
			var col: Color = UITheme.GOLD if i < cur or (i == cur and champ >= 0) else (Color.WHITE if i == cur else Color(UITheme.SILVER, 0.8))
			if i <= cur: c.draw_circle(Vector2(x, y), 8, UITheme.GOLD if i < cur or champ >= 0 else Color(0.08, 0.06, 0.07))
			else: c.draw_circle(Vector2(x, y), 6, Color(0.12, 0.12, 0.15))
			c.draw_arc(Vector2(x, y), 9, 0, TAU, 24, col, 2, true)
			var al := HORIZONTAL_ALIGNMENT_CENTER
			var lx := x - 150
			if i == 0:
				al = HORIZONTAL_ALIGNMENT_LEFT
				lx = x - 10
			elif i == stages.size() - 1:
				al = HORIZONTAL_ALIGNMENT_RIGHT
				lx = x - 290
			c.draw_string(UITheme.heading(700), Vector2(lx, y + 32), stages[i], al, 300, 16, col))
	c.create_tween().tween_method(func(v): t[0] = v; c.queue_redraw(), 0.0, 1.0, 0.8 / FX.spd()).set_delay(0.3 / FX.spd())
	c.resized.connect(c.queue_redraw)
	return c

# ------------------------------------------------------------------ bracket
func _bracket_tab() -> void:
	var s := Game.state
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_holder.add_child(c)
	var cards := MatchFlow.playoff_cards(s)
	var lines := Control.new()
	lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(lines)
	var boxes := {}
	var champ := MatchFlow.champion(s)
	if cards.is_empty():
		var f: Dictionary = MatchFlow.fixtures(s)[0]
		boxes["final"] = _tie("THE DECIDER", f.home, f.away, "league:0", "")
	elif cards.size() == 1:
		boxes["final"] = _tie("FINAL", cards[0].home, cards[0].away, cards[0].id, "League 1st" if not cards[0].played else "", "League 2nd")
	else:
		var league_done: bool = int(s.fixtureIndex) >= MatchFlow.fixtures(s).size()
		var r := MatchFlow.ranked(s)
		var started: bool = int(s.fixtureIndex) > 0
		for i in 2:
			var seeds := [["1st", "4th"], ["2nd", "3rd"]][i] as Array
			var proj := [[0, 3], [1, 2]][i] as Array
			boxes["semi%d" % i] = _tie("SEMI-FINAL %d" % (i + 1), cards[i].home if league_done else -1, cards[i].away if league_done else -1, cards[i].id, "League " + seeds[0], "League " + seeds[1],
				r[proj[0]] if started else -1, r[proj[1]] if started else -1)
		boxes["final"] = _tie("CHAMPIONSHIP FINAL", cards[2].home, cards[2].away, cards[2].id, "Winner of semi-final 1", "Winner of semi-final 2")
	var tv := W.vbox(6)
	var tr := TextureRect.new()
	tr.texture = load("res://assets/backgrounds/trophy.png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(0, 250)
	tr.modulate = Color.WHITE if champ >= 0 else Color(0.45, 0.45, 0.5)
	tv.add_child(tr)
	tv.add_child(UITheme.label("CHAMPIONS" if champ >= 0 else "AWAITING THE CHAMPIONS", 15, UITheme.GOLD, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	var cn := UITheme.label(s.teams[champ].name if champ >= 0 else "To be decided", 28, UITheme.TEXT if champ >= 0 else UITheme.MUTED, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	cn.autowrap_mode = TextServer.AUTOWRAP_WORD
	tv.add_child(cn)
	c.add_child(tv)
	for b in boxes.values(): c.add_child(b)
	var place := func():
		var bw := 500.0
		var tw := 300.0
		var two: bool = boxes.has("semi0")
		var gap := (c.size.x - (bw * 2 + tw if two else bw + tw)) / (2.0 if two else 3.0)
		var fx_: float = bw + gap if two else gap
		for k in boxes: boxes[k].size = Vector2(bw, 0)
		if two:
			boxes.semi0.position = Vector2(0, c.size.y * 0.25 - boxes.semi0.size.y / 2)
			boxes.semi1.position = Vector2(0, c.size.y * 0.75 - boxes.semi1.size.y / 2)
		boxes.final.position = Vector2(fx_, c.size.y * 0.5 - boxes.final.size.y / 2)
		tv.size = Vector2(tw, 0)
		tv.position = Vector2(c.size.x - tw - (0.0 if two else gap), c.size.y * 0.5 - tv.size.y / 2)
		lines.queue_redraw()
	lines.draw.connect(func():
		if not boxes.has("final"): return
		var f: Control = boxes.final
		var link := func(a: Vector2, b: Vector2, on: bool):
			var mx := (a.x + b.x) / 2
			lines.draw_polyline(PackedVector2Array([a, Vector2(mx, a.y), Vector2(mx, b.y), b]), UITheme.GOLD if on else Color(1, 1, 1, 0.22), 3.0, true)
		for i in 2:
			if boxes.has("semi%d" % i):
				var b: Control = boxes["semi%d" % i]
				link.call(b.position + Vector2(b.size.x, b.size.y / 2), f.position + Vector2(0, f.size.y * (0.42 if i == 0 else 0.72)), s.playedPlayoffMatchups.has("playoff:semi-%d" % (i + 1)))
		link.call(f.position + Vector2(f.size.x, f.size.y / 2), Vector2(tv.position.x, f.position.y + f.size.y / 2), champ >= 0))
	c.resized.connect(place)
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(c): place.call()

func _tie(title: String, home: int, away: int, fid: String, ph1 := "", ph2 := "", proj1 := -1, proj2 := -1) -> Control:
	var s := Game.state
	var res: Dictionary = s.get("fixtureResults", {}).get(fid, {})
	var ed := Career.edition_for(s.tournamentId, fid)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.067, 0.092, 0.95), 16, Color(UITheme.GOLD, 0.7 if fid == "playoff:final" or fid == "league:0" else 0.35), 2 if fid == "playoff:final" else 1, 14))
	var v := W.vbox(8)
	p.add_child(W.margin(v, 16))
	v.add_child(UITheme.label(title, 15, UITheme.GOLD, UITheme.display))
	var k := 0
	for i in [home, away]:
		var row := PanelContainer.new()
		var won: bool = res.has("winner") and int(res.winner) == i
		var h := W.hbox(12)
		row.add_child(W.margin(h, 9))
		if i >= 0 and i < s.teams.size():
			var t: Dictionary = s.teams[i]
			row.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(Color(t.color), 0.22 if won else 0.1), 0.95), 10, UITheme.GOLD if won else Color(1, 1, 1, 0.08), 1))
			h.add_child(W.crest(t.abbreviation, Color(t.color), 34))
			var n := UITheme.label(t.name, 19, UITheme.TEXT if won or res.is_empty() else UITheme.MUTED, UITheme.display)
			n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			n.clip_text = true
			h.add_child(n)
			if not ed.is_empty():
				for inn in ed.matchResult.innings:
					if int(inn.battingTeamIndex) == i: h.add_child(UITheme.label("%d/%d" % [int(inn.score), int(inn.wickets)], 22, UITheme.GOLD_LIGHT if won else UITheme.MUTED, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		else:
			row.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.03), 10, Color(1, 1, 1, 0.08), 1))
			var pj: int = proj1 if k == 0 else proj2
			if pj >= 0 and pj < s.teams.size():
				var cr := W.crest(s.teams[pj].abbreviation, Color(s.teams[pj].color), 30)
				cr.modulate.a = 0.55
				h.add_child(cr)
			var l := UITheme.label((ph1 if k == 0 else ph2) if (ph1 + ph2) != "" else "To be decided", 18, UITheme.MUTED, UITheme.display)
			l.custom_minimum_size.y = 38
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			h.add_child(l)
			if pj >= 0 and pj < s.teams.size():
				var now := UITheme.label("NOW: " + String(s.teams[pj].name).to_upper(), 14, UITheme.SILVER, UITheme.display)
				now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				now.clip_text = true
				now.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				h.add_child(now)
		v.add_child(row)
		k += 1
	var c := UITheme.label(res.get("comment", "Not played yet"), 13, UITheme.GREEN if res.has("comment") else UITheme.MUTED)
	c.clip_text = true
	c.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(c)
	return p

# ------------------------------------------------------------------ awards
func _awards_tab() -> void:
	var s := Game.state
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_holder.add_child(scroll)
	var v := W.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	if s.playerStats.is_empty():
		v.add_child(UITheme.label("Player awards will appear after the first completed match.", 20, UITheme.MUTED))
		return
	var list := SeasonAwards.list(s.playerStats)
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	for a in list:
		var col: Color = Finale.AWARD_COLORS[a.id]
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := UITheme.box(Color(UITheme.NAVY.lerp(col, 0.1), 0.94), 16, Color(col, 0.6), 1, 10)
		sb.border_width_top = 4
		p.add_theme_stylebox_override("panel", sb)
		var h := W.hbox(14)
		p.add_child(W.margin(h, 16))
		var pl := PlayerDB.by_name(a.player.name) if a.player else {}
		if not pl.is_empty(): h.add_child(SquadView.thumb(pl, 92))
		var t := W.vbox(0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.alignment = BoxContainer.ALIGNMENT_CENTER
		t.add_child(UITheme.label(a.label, 14, col.lightened(0.2), UITheme.display))
		var n := UITheme.label(a.player.name if a.player else "—", 22, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		n.clip_text = true
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		t.add_child(n)
		t.add_child(UITheme.label(a.value, 15, UITheme.GOLD_LIGHT, UITheme.display))
		var tm := UITheme.label(SeasonAwards.team_of(s, a.player.name).get("name", "") if a.player else "", 13, UITheme.MUTED)
		tm.clip_text = true
		t.add_child(tm)
		h.add_child(t)
		if not pl.is_empty(): _clickable(p, a.player.name)
		g.add_child(p)
	var L := Gazette.tournament_leaders(Career.editions(), s.tournamentId)
	var row := W.hbox(14)
	for b in [["Most runs", L.topRunScorers], ["Most wickets", L.topWicketTakers]]:
		var pnl := W.panel(b[0], "", "")
		pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if b[1].is_empty(): pnl[1].add_child(UITheme.label("No figures yet.", 15, UITheme.MUTED))
		for i in b[1].size():
			var x: Dictionary = b[1][i]
			var h := W.hbox(12)
			var n := UITheme.label("%02d" % (i + 1), 17, UITheme.GOLD, UITheme.display)
			n.custom_minimum_size.x = 30
			h.add_child(n)
			var pl := PlayerDB.by_name(x.name)
			if not pl.is_empty(): h.add_child(SquadView.thumb(pl, 36))
			var nm := UITheme.label("%s  ·  %s" % [x.name, x.teamName], 17, UITheme.TEXT)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			h.add_child(nm)
			h.add_child(UITheme.label(x.statistic, 19, UITheme.GOLD_LIGHT, UITheme.display))
			pnl[1].add_child(h)
		row.add_child(pnl[0])
	v.add_child(row)

## The squad copy of a player (falls back to the database).
func _player(name: String) -> Dictionary:
	for t in Game.state.teams:
		for p in t.squad:
			if p.name == name: return p
	return PlayerDB.by_name(name)

func _clickable(c: Control, name: String) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for x in c.find_children("*", "Control", true, false): x.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play("ui_click")
			CardInspector.open(self, _player(name)))

# ------------------------------------------------------------------ stats
func stat_rows() -> Array:
	var s := Game.state
	var out := []
	for st in s.playerStats:
		var t := SeasonAwards.team_of(s, st.name)
		if _team_filter >= 0 and t.get("name", "") != s.teams[_team_filter].name: continue
		out.append({player = st.name, team = t.get("abbreviation", "—"), color = t.get("color", "#888888"), runs = int(st.runs), balls = int(st.balls),
			sr = st.runs * 100.0 / st.balls if int(st.balls) else -1.0, fours = int(st.fours), sixes = int(st.sixes), wickets = int(st.wickets),
			overs = float(st.overs), eco = float(st.conceded) / float(st.overs) if float(st.overs) > 0 else -1.0, catches = int(st.catches), awards = int(st.awards)})
	var key := _sort
	out.sort_custom(func(a, b):
		var x = a[key]
		var y = b[key]
		if key in ["player", "team"]:
			if x != y: return x < y
		elif key == "eco":
			# best economy first; players who have not bowled go last
			if x != y: return (x if x >= 0 else INF) < (y if y >= 0 else INF)
		elif x != y: return x > y
		return a.player < b.player)
	return out

func _stats_tab() -> void:
	var s := Game.state
	var bar := W.hbox(10)
	bar.add_child(UITheme.label("Click a heading to sort, or a player to open the full profile.", 15, UITheme.MUTED))
	bar.add_child(W.spacer())
	var opt := W.option(["All teams"] + s.teams.map(func(t): return t.name), _team_filter + 1)
	opt.item_selected.connect(func(i): _team_filter = i - 1; _show_tab())
	bar.add_child(opt)
	_holder.add_child(bar)
	var pnl := PanelContainer.new()
	pnl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pnl.add_theme_stylebox_override("panel", UITheme.box(Color(0.049, 0.059, 0.08, 0.88), 16, Color(UITheme.GOLD, 0.25), 1))
	_holder.add_child(W.margin(Control.new(), 4))
	_holder.add_child(pnl)
	var v := W.vbox(6)
	pnl.add_child(W.margin(v, 16))
	var head := W.hbox(6)
	for c in COLS:
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.text = c[1] + (" ▾" if c[0] == _sort else "")
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", UITheme.GOLD_LIGHT if c[0] == _sort else UITheme.MUTED)
		for st in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		if c[2]: b.custom_minimum_size.x = c[2]
		else:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var key: String = c[0]
		b.pressed.connect(func(): AudioManager.play("ui_click"); _sort = key; _show_tab())
		head.add_child(b)
	v.add_child(head)
	v.add_child(W.divider())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := W.vbox(4)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var rows := stat_rows()
	if rows.is_empty(): list.add_child(UITheme.label("Figures appear after the first completed match.", 17, UITheme.MUTED))
	var k := 0
	for r in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.045 if k % 2 == 0 else 0.015), 8))
		var h := W.hbox(6)
		p.add_child(h)
		for c in COLS:
			if c[0] == "player":
				var ph := W.hbox(10)
				ph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var n := UITheme.label(str(k + 1), 15, UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT)
				n.custom_minimum_size.x = 30
				ph.add_child(n)
				var pl := _player(r.player)
				if not pl.is_empty(): ph.add_child(SquadView.thumb(pl, 36))
				var nm := UITheme.label(r.player, 17, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 600))
				nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				nm.clip_text = true
				ph.add_child(nm)
				h.add_child(ph)
				continue
			var val := ""
			match c[0]:
				"team": val = r.team
				"sr": val = "%.1f" % r.sr if r.sr >= 0 else "—"
				"eco": val = "%.2f" % r.eco if r.eco >= 0 else "—"
				"overs": val = Gazette.overs_text(roundi(r.overs * 6)) if r.overs > 0 else "—"
				_: val = str(r[c[0]])
			var l := UITheme.label(val, 17, UITheme.GOLD_LIGHT if c[0] == _sort else (Color(r.color).lightened(0.35) if c[0] == "team" else UITheme.SILVER), UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
			l.custom_minimum_size.x = c[2]
			h.add_child(l)
		_clickable(p, r.player)
		list.add_child(p)
		k += 1
