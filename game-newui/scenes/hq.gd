extends ScreenBase
## Franchise HQ: one team's dashboard. Identity and table position, purse,
## squad strength and balance, recent form, next fixture, top performers,
## news from the Gazette and quick links. A crest strip switches team.

const Gaz := preload("res://scenes/gazette.gd")

static var team_idx := 0
static var return_to := "res://scenes/fixtures.tscn"

var _grid: VBoxContainer

func _build() -> void:
	var s := Game.state
	if s.teams.is_empty():
		Router.go.call_deferred("res://scenes/main_menu.tscn")
		return
	s.screen = "hq"
	team_idx = clampi(team_idx, 0, s.teams.size() - 1)
	var t: Dictionary = s.teams[team_idx]
	set_header("BACK" if return_to.contains("main_menu") else "TOURNAMENT HUB", return_to, "FRANCHISE HQ · %s" % String(s.tournamentName if s.tournamentName != "" else "Season").to_upper(),
		t.name, "Run by %s · %s" % [t.participant, _position_text(team_idx)])
	team_colors(Color(t.color), 0.4)
	# team switcher
	var strip := W.hbox(10)
	for i in s.teams.size():
		strip.add_child(_team_tab(i))
	strip.add_child(W.spacer())
	strip.add_child(W.small_button("SQUAD ROOM", func(): Router.go("res://scenes/squads.tscn")))
	strip.add_child(W.small_button("TOURNAMENT HUB", func(): Router.go("res://scenes/fixtures.tscn")))
	if _latest_edition() != "": strip.add_child(W.small_button("GAZETTE", _open_gazette))
	strip.add_child(W.small_button("PLAYER COLLECTION", func():
		load("res://scenes/collection.gd").return_to = "res://scenes/hq.tscn"
		Router.go("res://scenes/collection.tscn")))
	body.add_child(strip)
	var row1 := W.hbox(18)
	row1.set_meta("stagger", true)
	body.add_child(row1)
	row1.add_child(_identity(t))
	row1.add_child(_purse(t))
	row1.add_child(_strength(t))
	row1.add_child(_form(t))
	var row2 := W.hbox(18)
	row2.set_meta("stagger", true)
	row2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row2)
	row2.add_child(_next_fixture(t))
	row2.add_child(_performers(t))
	row2.add_child(_news(t))

# ------------------------------------------------------------------ data
func _rank() -> int:
	return MatchFlow.ranked(Game.state).find(team_idx)

func _position_text(i: int) -> String:
	var s := Game.state
	var played: bool = s.standings.any(func(r): return int(r.w) + int(r.l) > 0)
	if not played: return "season not started"
	var r := MatchFlow.ranked(s).find(i) + 1
	return "%s of %d in the table" % [_ordinal(r), s.teams.size()]

static func _ordinal(n: int) -> String:
	var suf := "TH"
	if n % 100 < 11 or n % 100 > 13: suf = {1: "ST", 2: "ND", 3: "RD"}.get(n % 10, "TH")
	return "%d%s" % [n, suf]

## League results for team i, oldest first: [{won, opp}].
func _results(i: int) -> Array:
	var s := Game.state
	var fx := MatchFlow.fixtures(s)
	var out := []
	for k in mini(int(s.fixtureIndex), fx.size()):
		var f: Dictionary = fx[k]
		if f.home != i and f.away != i: continue
		var r = s.fixtureResults.get("league:%d" % k)
		if not r is Dictionary: continue
		out.append({won = int(r.winner) == i, opp = f.away if f.home == i else f.home})
	return out

func _next(i: int) -> Dictionary:
	var s := Game.state
	var fx := MatchFlow.fixtures(s)
	for k in range(int(s.fixtureIndex), fx.size()):
		var f: Dictionary = fx[k]
		if f.home == i or f.away == i: return {n = k + 1, opp = f.away if f.home == i else f.home, now = k == int(s.fixtureIndex)}
	for c in MatchFlow.playoff_cards(s):
		if c.enabled and (c.home == i or c.away == i):
			return {n = 0, opp = c.away if c.home == i else c.home, now = true, what = "FINAL" if not c.semi else "SEMI-FINAL"}
	return {}

func _latest_edition() -> String:
	var l := Career.editions(Game.state.tournamentId)
	return l[-1].id if l.size() else ""

func _open_gazette() -> void:
	Gaz.open_id = ""
	Gaz.return_to = "res://scenes/hq.tscn"
	Game.state.gazetteId = _latest_edition()
	Router.go("res://scenes/gazette.tscn")

# ------------------------------------------------------------------ pieces
func _card(title: String, w := 0.0) -> Array:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if w > 0: p.custom_minimum_size.x = w
	var sb := UITheme.box(Color(0.06, 0.05, 0.065, 0.9), 6, UITheme.EDGE, 1, 16)
	sb.border_width_top = 3
	sb.border_color = Color(1, 1, 1, 0.12)
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(8)
	p.add_child(W.margin(v, 22))
	v.add_child(UITheme.label(title, 15, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 3)))
	return [p, v]

func _team_tab(i: int) -> Control:
	var t: Dictionary = Game.state.teams[i]
	var col := Color(t.color)
	var on := i == team_idx
	var b := Button.new()
	b.text = t.abbreviation
	b.tooltip_text = t.name
	b.custom_minimum_size = Vector2(96, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UITheme.spaced(UITheme.heading(700), 2))
	b.add_theme_font_size_override("font_size", 18)
	var sb := UITheme.box(Color(col.darkened(0.45), 0.95) if on else Color(0.08, 0.07, 0.085, 0.9), 6, col.lightened(0.2) if on else Color(1, 1, 1, 0.12), 2 if on else 1)
	sb.border_width_bottom = 4
	sb.border_color = col.lightened(0.15) if on else Color(col, 0.5)
	for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color.WHITE if on else UITheme.SILVER)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(func():
		if i == team_idx: return
		AudioManager.play("card_reveal")
		team_idx = i
		Router.go("res://scenes/hq.tscn"))
	return b

func _count_up(l: Label, to: float, fmt: Callable, delay := 0.3) -> void:
	l.text = fmt.call(0.0)
	var tw := l.create_tween()
	tw.tween_method(func(v: float): l.text = fmt.call(v), 0.0, to, 0.9 / FX.spd()).set_delay(delay / FX.spd()).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _identity(t: Dictionary) -> Control:
	var c := _card("THE FRANCHISE", 470)
	var h := W.hbox(20)
	h.add_child(W.crest(t.abbreviation, Color(t.color), 104))
	var v := W.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var r := _rank()
	var played: bool = Game.state.standings.any(func(x): return int(x.w) + int(x.l) > 0)
	var pos := UITheme.label(_ordinal(r + 1) if played else "—", 64, Color.WHITE, UITheme.heading(700))
	v.add_child(pos)
	v.add_child(UITheme.label("TABLE POSITION" if played else "NO MATCHES YET", 15, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2)))
	var row: Dictionary = {}
	for x in MatchFlow.standings_rows(Game.state):
		if x.name == t.name: row = x
	v.add_child(UITheme.label("%d PTS  ·  %dW  %dL" % [int(row.get("pts", 0)), int(row.get("w", 0)), int(row.get("l", 0))], 22, UITheme.TEXT, UITheme.heading(700)))
	h.add_child(v)
	c[1].add_child(h)
	var champ := MatchFlow.champion(Game.state)
	if champ >= 0:
		c[1].add_child(W.tag("CHAMPIONS" if champ == team_idx else "TOURNAMENT COMPLETE", UITheme.GOLD_LIGHT if champ == team_idx else UITheme.MUTED, 15))
	return c[0]

func _purse(t: Dictionary) -> Control:
	var c := _card("PURSE REMAINING")
	var total := int(Game.cfg().purse)
	var left := int(t.budget)
	var big := UITheme.label("", 52, Color.WHITE, UITheme.heading(700))
	c[1].add_child(big)
	_count_up(big, float(left), func(v): return CricketRules.format_currency(int(v)))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 10
	bar.max_value = maxi(1, total)
	bar.value = 0
	bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.GOLD, 4))
	c[1].add_child(bar)
	bar.create_tween().tween_property(bar, "value", float(total - left), 0.9 / FX.spd()).set_delay(0.35 / FX.spd())
	c[1].add_child(UITheme.label("%s SPENT OF %s" % [CricketRules.format_currency(total - left), CricketRules.format_currency(total)], 15, UITheme.SILVER, UITheme.display))
	var ss = t.get("smartSpending")
	if ss is Dictionary and not ss.get("firstMatchCompleted", false) and not Game.cfg().scoutMode:
		c[1].add_child(UITheme.label("Smart Spending bonus ready for the first match", 15, UITheme.GREEN))
	return c[0]

func _strength(t: Dictionary) -> Control:
	var c := _card("SQUAD STRENGTH")
	var sq: Array = t.squad
	var avg := 0.0
	for p in sq: avg += float(p.overall)
	avg = avg / maxf(1.0, sq.size())
	var h := W.hbox(12)
	var big := UITheme.label("", 52, Color.WHITE, UITheme.heading(700))
	h.add_child(big)
	_count_up(big, avg, func(v): return "%d" % roundi(v))
	var cap := W.vbox(0)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_child(UITheme.label("AVERAGE OVR", 15, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2)))
	cap.add_child(UITheme.label("%d PLAYERS · SQUAD OF %d" % [sq.size(), int(Game.cfg().squadSize)], 15, UITheme.MUTED, UITheme.display))
	h.add_child(cap)
	c[1].add_child(h)
	var req: Dictionary = Game.cfg().requirements
	for r in CricketRules.ROLES:
		var n := AuctionEngine.role_count(t, r)
		var need := int(req.get(r, 0))
		var line := W.hbox(10)
		var tag := UITheme.label(SquadView.ROLE_TAGS[r], 15, UITheme.ROLE_COLORS.get(r, UITheme.SILVER), UITheme.heading(700))
		tag.custom_minimum_size.x = 44
		line.add_child(tag)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 8)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = maxi(1, maxi(need, n))
		bar.add_theme_stylebox_override("fill", UITheme.box(UITheme.ROLE_COLORS.get(r, UITheme.SILVER), 4))
		line.add_child(bar)
		bar.create_tween().tween_property(bar, "value", float(n), 0.7 / FX.spd()).set_delay(0.4 / FX.spd())
		line.add_child(UITheme.label("%d/%d" % [n, need], 15, UITheme.TEXT if n >= need else UITheme.GOLD_LIGHT, UITheme.display))
		c[1].add_child(line)
	var gap := SquadView.gaps(t, int(Game.cfg().squadSize), req)
	c[1].add_child(UITheme.label(gap.text, 15, SquadView.gap_color(gap.level), UITheme.display))
	return c[0]

func _form(t: Dictionary) -> Control:
	var c := _card("RECENT FORM", 330)
	var res := _results(team_idx)
	var chips := W.hbox(8)
	var last := res.slice(maxi(0, res.size() - 5))
	if last.is_empty():
		c[1].add_child(UITheme.label("No league matches played yet.", 17, UITheme.MUTED))
	for x in last:
		var l := UITheme.label("W" if x.won else "L", 22, Color.WHITE, UITheme.heading(700), HORIZONTAL_ALIGNMENT_CENTER)
		l.custom_minimum_size = Vector2(44, 44)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.GREEN, 0.75) if x.won else Color(UITheme.GOLD, 0.85), 6))
		l.tooltip_text = ("Beat " if x.won else "Lost to ") + Game.state.teams[x.opp].name
		chips.add_child(l)
	c[1].add_child(chips)
	if res.size():
		var w := res.filter(func(x): return x.won).size()
		c[1].add_child(UITheme.label("%d WON · %d LOST" % [w, res.size() - w], 18, UITheme.TEXT, UITheme.heading(700)))
		var streak := 0
		for k in range(res.size() - 1, -1, -1):
			if res[k].won == res[-1].won: streak += 1
			else: break
		if streak >= 2: c[1].add_child(UITheme.label("%d-MATCH %s STREAK" % [streak, "WINNING" if res[-1].won else "LOSING"], 15, UITheme.GREEN if res[-1].won else UITheme.GOLD_LIGHT, UITheme.display))
	return c[0]

func _next_fixture(t: Dictionary) -> Control:
	var c := _card("UPCOMING FIXTURE")
	var nx := _next(team_idx)
	if nx.is_empty():
		c[1].add_child(UITheme.label("No more matches for %s this season." % t.name, 18, UITheme.MUTED))
		return c[0]
	var o: Dictionary = Game.state.teams[nx.opp]
	c[1].add_child(UITheme.label(nx.get("what", "MATCH %02d" % nx.n) + ("  ·  UP NEXT" if nx.now else ""), 15, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2)))
	var h := W.hbox(16)
	h.add_child(W.crest(t.abbreviation, Color(t.color), 72))
	var vs := UITheme.label("VS", 30, UITheme.GOLD_LIGHT, UITheme.heading(700))
	vs.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(vs)
	h.add_child(W.crest(o.abbreviation, Color(o.color), 72))
	var nm := W.vbox(0)
	nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nm.add_child(UITheme.label(o.name, 26, Color.WHITE, UITheme.heading(700)))
	nm.add_child(UITheme.label("Run by %s · %s" % [o.participant, _position_text(nx.opp)], 15, UITheme.MUTED))
	h.add_child(nm)
	c[1].add_child(h)
	c[1].add_child(W.spacer(false))
	if nx.now:
		var go := W.small_button("GO TO THE MATCH  →", func(): Router.go("res://scenes/fixtures.tscn"), true)
		go.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		c[1].add_child(go)
	else:
		c[1].add_child(UITheme.label(MatchFlow.upcoming_text(Game.state) + " is next.", 15, UITheme.MUTED))
	return c[0]

func _performers(t: Dictionary) -> Control:
	var c := _card("TOP PERFORMERS")
	var names := {}
	for p in t.squad: names[p.name] = p
	var mine: Array = Game.state.playerStats.filter(func(x): return names.has(x.name))
	if mine.is_empty():
		c[1].add_child(UITheme.label("Figures appear after %s's first match." % t.name, 17, UITheme.MUTED))
		var best: Array = t.squad.duplicate()
		best.sort_custom(func(a, b): return int(a.overall) > int(b.overall))
		var tiles := W.hbox(8)
		for p in best.slice(0, 4): tiles.add_child(SquadView.player_tile(p, Vector2(98, 132)))
		c[1].add_child(UITheme.label("HIGHEST RATED", 15, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2)))
		c[1].add_child(tiles)
		return c[0]
	# leaders per category; a player who leads several shows once with every title
	var picks := [["MOST RUNS", "runs", "%d RUNS"], ["MOST WICKETS", "wickets", "%d WICKETS"], ["MOST SIXES", "sixes", "%d SIXES"], ["PLAYER OF THE MATCH", "awards", "%d× POTM"]]
	var order := []
	var lines := {}
	for pk in picks:
		var top: Dictionary = {}
		for x in mine:
			if top.is_empty() or float(x.get(pk[1], 0)) > float(top.get(pk[1], 0)): top = x
		if top.is_empty() or float(top.get(pk[1], 0)) <= 0: continue
		if not lines.has(top.name):
			order.append(top.name)
			lines[top.name] = []
		lines[top.name].append([pk[0], pk[2] % int(top.get(pk[1], 0))])
	var tiles := W.hbox(16)
	for n in order:
		var h := W.hbox(12)
		h.add_child(SquadView.player_tile(names[n], Vector2(110, 146)))
		var v := W.vbox(2)
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v.add_child(UITheme.label(String(n).to_upper(), 20, Color.WHITE, UITheme.heading(700)))
		for ln in lines[n]:
			v.add_child(UITheme.label(ln[0], 13, UITheme.GOLD_LIGHT, UITheme.display))
			v.add_child(UITheme.label(ln[1], 16, UITheme.TEXT, UITheme.heading(700)))
		h.add_child(v)
		tiles.add_child(h)
	c[1].add_child(tiles)
	return c[0]

func _news(t: Dictionary) -> Control:
	var c := _card("NEWS & NOTICES", 520)
	var items := []
	var gap := SquadView.gaps(t, int(Game.cfg().squadSize), Game.cfg().requirements)
	if gap.level != "ok": items.append([gap.text, SquadView.gap_color(gap.level)])
	if int(t.budget) > 0 and t.squad.size() < int(Game.cfg().squadSize):
		items.append(["%s still unspent" % CricketRules.format_currency(int(t.budget)), UITheme.SILVER])
	var eds := Career.editions(Game.state.tournamentId)
	for e in eds.slice(maxi(0, eds.size() - 3)):
		items.append(["EDITION %02d · %s" % [int(e.get("editionNumber", 0)), e.headline], UITheme.TEXT])
	if items.is_empty(): items.append(["No news yet. The Gazette prints after every match.", UITheme.MUTED])
	for it in items:
		var row := W.hbox(10)
		var dot := ColorRect.new()
		dot.color = UITheme.GOLD
		dot.custom_minimum_size = Vector2(4, 0)
		row.add_child(dot)
		var l := UITheme.label(it[0], 16, it[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		c[1].add_child(row)
	return c[0]
