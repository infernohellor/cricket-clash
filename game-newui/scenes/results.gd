extends ScreenBase
## Match centre scorecard (original 'results' screen + TournamentAwards):
## the result, tournament leaders, full batting / bowling cards for both
## innings, fall of wickets, the last balls, both XIs and the standings.

var s: Dictionary
var r: Dictionary

func _place() -> String: return "press"

func _build() -> void:
	s = Game.state
	r = s.get("lastResult") if s.get("lastResult") is Dictionary else {}
	if r.is_empty():
		Router.go.call_deferred("res://scenes/fixtures.tscn")
		return
	s.screen = "results"
	var w: Dictionary = s.teams[int(r.winner)]
	set_header("FIXTURES", "res://scenes/fixtures.tscn", "\ue170  MATCH CENTRE · SCORECARD", "%s take the win." % w.name, r.comment)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var v := W.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	team_colors(Color(w.color), 0.5)
	v.add_child(_hero(w))
	v.add_child(_leaders())
	var inns: Array = r.get("innings", [])
	for i in inns.size(): v.add_child(_innings_card(inns[i], i + 1))
	var row := W.hbox(16)
	row.add_child(_fow())
	row.add_child(_last_balls())
	v.add_child(row)
	v.add_child(_xis())
	var btns := W.hbox(12)
	btns.add_child(W.small_button("← MAIN MENU", func(): Router.go("res://scenes/main_menu.tscn")))
	btns.add_child(W.spacer())
	var paper := Career.edition_for(s.tournamentId, r.get("fixtureId", ""))
	if not paper.is_empty():
		btns.add_child(W.small_button("\ue171 READ THE GAZETTE", func():
			s.gazetteId = paper.id
			Router.go("res://scenes/gazette.tscn")))
	var nx := FancyButton.make("THE CHAMPIONSHIP  →" if MatchFlow.champion(s) >= 0 else "NEXT FIXTURE  →", true, 300)
	nx.pressed.connect(func(): Router.go("res://scenes/finale.tscn" if MatchFlow.champion(s) >= 0 else "res://scenes/fixtures.tscn"))
	btns.add_child(nx)
	body.add_child(btns)      # pinned below the scroll area
	await get_tree().create_timer(0.5).timeout
	FX.confetti(stage, [Color(w.color).lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 110)

func _hero(w: Dictionary) -> Control:
	var big := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	var row := W.hbox(16)
	# player of the match
	var best: Dictionary = {}
	for ps in r.get("playerStats", []):
		if ps.playerOfMatch: best = ps
	if not best.is_empty():
		var owner_: Dictionary = w
		for t in s.teams:
			if t.squad.any(func(x): return x.name == best.name): owner_ = t
		var col := Color(owner_.color)
		var pm := PanelContainer.new()
		pm.custom_minimum_size.x = 720
		pm.add_theme_stylebox_override("panel", UITheme.box(UITheme.NAVY.lerp(col, 0.45), 18, UITheme.GOLD, 2, 18))
		var h := W.hbox(24)
		pm.add_child(W.margin(h, 14))
		var pl: Dictionary = {}
		for x in PlayerDB.all(): if x.name == best.name: pl = x
		if not pl.is_empty(): h.add_child(SquadView.player_tile(pl, Vector2(220, 284)))
		var v := W.vbox(4)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(UITheme.label("★ PLAYER OF THE MATCH", 20, UITheme.GOLD_LIGHT, UITheme.display))
		var nm := UITheme.label(best.name, 46, Color.WHITE, big)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(nm)
		var th := W.hbox(10)
		th.add_child(W.crest(owner_.abbreviation, col, 34))
		th.add_child(UITheme.label(owner_.name, 20, UITheme.SILVER, UITheme.display))
		v.add_child(th)
		var sh := W.hbox(26)
		for st in [["RUNS", int(best.runs)], ["BALLS", int(best.balls)], ["WICKETS", int(best.wickets)], ["CATCHES", int(best.catches)]]:
			var c := W.vbox(-6)
			c.add_child(UITheme.label(str(st[1]), 44, UITheme.GOLD_LIGHT if st[1] > 0 else UITheme.MUTED, big))
			c.add_child(UITheme.label(st[0], 16, UITheme.SILVER, UITheme.display))
			sh.add_child(c)
		v.add_child(sh)
		h.add_child(v)
		row.add_child(pm)
	# result
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.042, 0.05, 0.068, 0.94), 18, UITheme.EDGE, 1, 18))
	var rv := W.vbox(12)
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(W.margin(rv, 22))
	for k in 2:
		var idx := int(r.home) if k == 0 else int(r.away)
		var t: Dictionary = s.teams[idx]
		var won := idx == int(r.winner)
		var box := W.hbox(16)
		box.add_child(W.crest(t.abbreviation, Color(t.color), 62))
		var nm := UITheme.label(t.name, 30, Color.WHITE if won else UITheme.SILVER, UITheme.display)
		nm.clip_text = true
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(nm)
		if won: box.add_child(W.tag("WINNERS", UITheme.GOLD_LIGHT, 18))
		var sc := "%d/%d" % [int(r.homeScore), int(r.homeWickets)] if k == 0 else "%d/%d" % [int(r.awayScore), int(r.awayWickets)]
		box.add_child(UITheme.label(sc, 58, UITheme.GOLD_LIGHT if won else UITheme.SILVER, big))
		rv.add_child(box)
	rv.add_child(W.divider())
	rv.add_child(UITheme.label("TARGET %d · %d OVERS · EXTRAS %d · %s PITCH" % [int(r.target), int(s.config.overs), int(r.extras), String(r.get("pitch", "")).to_upper()], 18, UITheme.SILVER, UITheme.display))
	if not s.config.scoutMode:
		var b: Dictionary = r.get("teamBonuses", {})
		var used := false
		for key in b: if int(b[key].chemistry) or int(b[key].tactical): used = true
		rv.add_child(UITheme.label("Smart Spending Bonus %s · no carryover." % ("used in this first match" if used else "not earned for this match"), 16, UITheme.GOLD if used else UITheme.MUTED))
	row.add_child(p)
	return row

## Original TournamentAwards: season leaders from the accumulated stats.
func _leaders() -> Control:
	var pnl := W.panel("Tournament leaders", "Current season", "")
	var stats: Array = s.playerStats
	if stats.is_empty():
		pnl[1].add_child(UITheme.label("Player awards will appear after the first completed match.", 15, UITheme.MUTED))
		return pnl[0]
	var cards := SeasonAwards.list(stats)
	var g := GridContainer.new()
	g.columns = 7
	g.add_theme_constant_override("h_separation", 10)
	for c in cards:
		var cp := PanelContainer.new()
		cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.04), 12, UITheme.EDGE, 1))
		var cv := W.vbox(2)
		cp.add_child(W.margin(cv, 12))
		cv.add_child(UITheme.label(c.label, 11, UITheme.GOLD, UITheme.display))
		var nm := UITheme.label(c.player.name if c.player else "—", 17, UITheme.TEXT, UITheme.display)
		nm.clip_text = true
		cv.add_child(nm)
		cv.add_child(UITheme.label(c.value, 12, UITheme.SILVER))
		g.add_child(cp)
	pnl[1].add_child(g)
	return pnl[0]

func _innings_card(inn: Dictionary, n: int) -> Control:
	var bt: Dictionary = s.teams[int(inn.battingTeamIndex)]
	var pnl := W.panel("Innings %d · %s" % [n, bt.name], "%d/%d · %s overs · extras %d (wd %d, nb %d, b %d, lb %d)" % [int(inn.score), int(inn.wickets), MatchSim.format_overs(int(inn.legalBalls)), int(inn.extras),
		int(inn.extrasBreakdown.wides), int(inn.extrasBreakdown.noBalls), int(inn.extrasBreakdown.byes), int(inn.extrasBreakdown.legByes)], "%d" % n, Color(bt.color).lightened(0.3))
	var h := W.hbox(24)
	pnl[1].add_child(h)
	# batting
	var bat := W.vbox(2)
	bat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bat.add_child(_row(["BATTER", "", "R", "B", "4s", "6s", "SR"], true))
	for b in inn.battingStats:
		var how := Gazette.dismissal_text(inn, b)
		if how == "did not bat" and int(b.runs) == 0:
			bat.add_child(_row([b.name, how, "", "", "", "", ""], false, true))
			continue
		var srv := "%.1f" % (int(b.runs) * 100.0 / int(b.balls)) if int(b.balls) else "—"
		bat.add_child(_row([b.name, how, str(b.runs), str(b.balls), str(b.fours), str(b.sixes), srv]))
	h.add_child(bat)
	# bowling
	var bowl := W.vbox(2)
	bowl.custom_minimum_size.x = 600
	bowl.add_child(_row(["BOWLER", "", "O", "R", "W", "ECON", ""], true))
	var bs: Dictionary = inn.bowlingStats
	for name in bs:
		var f: Dictionary = bs[name]
		var econ := "%.2f" % (int(f.runs) * 6.0 / int(f.balls)) if int(f.balls) else "—"
		bowl.add_child(_row([name, "", MatchSim.format_overs(int(f.balls)), str(f.runs), str(f.wickets), econ, ""]))
	h.add_child(bowl)
	return pnl[0]

func _row(cells: Array, head := false, dim := false) -> Control:
	var h := W.hbox(8)
	var widths := [0, 0, 50, 50, 44, 44, 72]
	for i in cells.size():
		var col: Color = UITheme.MUTED if head or dim else (UITheme.TEXT if i == 0 else (UITheme.GOLD_LIGHT if i == 2 else UITheme.SILVER))
		var l := UITheme.label(str(cells[i]), 16 if head else (16 if i == 1 else 18), col, UITheme.display if head or i != 1 else UITheme.body, HORIZONTAL_ALIGNMENT_LEFT if i < 2 else HORIZONTAL_ALIGNMENT_RIGHT)
		if widths[i] == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			if i == 0: l.custom_minimum_size.x = 190
		else: l.custom_minimum_size.x = widths[i]
		h.add_child(l)
	return h

func _fow() -> Control:
	var pnl := W.panel("Fall of wickets", "", "")
	pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fow: Array = r.get("fallOfWickets", [])
	if fow.is_empty(): pnl[1].add_child(UITheme.label("—", 15, UITheme.MUTED))
	var k := {1: 0, 2: 0}
	for f in fow:
		var inn := int(f.innings)
		k[inn] = k.get(inn, 0) + 1
		var l := UITheme.label("I%d · %d-%d · %s (%s)" % [inn, k[inn], int(f.teamScore), f.batter, f.dismissal], 14, UITheme.SILVER)
		pnl[1].add_child(l)
	return pnl[0]

func _last_balls() -> Control:
	var pnl := W.panel("Ball by ball · last balls", "", "")
	pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line in r.get("history", []):
		var parts := String(line).split(" · ", true, 1)
		var h := W.hbox(10)
		var b := UITheme.label(parts[0], 14, UITheme.GOLD, UITheme.display)
		b.custom_minimum_size.x = 50
		h.add_child(b)
		h.add_child(UITheme.label(parts[1] if parts.size() > 1 else "", 14, UITheme.SILVER))
		pnl[1].add_child(h)
	return pnl[0]

func _xis() -> Control:
	var h := W.hbox(16)
	for idx in [int(r.home), int(r.away)]:
		var t: Dictionary = s.teams[idx]
		var pnl := W.panel("%s · Match XI" % t.name, "", "")
		pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		var names: Array = r.get("lineups", {}).get(str(idx), t.squad.slice(0, 11).map(func(p): return p.name))
		for n in names:
			for p in t.squad:
				if p.name == n:
					var th := SquadView.thumb(p, 54)
					th.tooltip_text = p.name
					flow.add_child(th)
		pnl[1].add_child(flow)
		h.add_child(pnl[0])
	return h
