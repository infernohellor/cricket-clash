extends ScreenBase
## Sourav's Cricket Gazette (original components/cricket-gazette.tsx) as a
## printed newspaper: it spins onto the desk, the page scrolls, and the
## actions stay pinned underneath.

const INK := Color("191815")
const SOFT := Color("4a4338")
const FAINT := Color("756b5d")
const RED_INK := Color("8b3c30")
const RULE := Color("5b5348")
const HAIR := Color("c7bcaa")
const PAPER_W := 1420.0
const COL_W := 1320.0

## Set before opening an edition from another screen (archive, trophy room).
## Continue then goes back there instead of moving the tournament on.
static var return_to := ""
static var open_id := ""

static var _halftone: ShaderMaterial

var e: Dictionary
var _scroll: ScrollContainer
var _desk: Control
var _paper: PanelContainer
var _col: VBoxContainer
var _scorecard: Control
var _archive: Control
var _spin := true
var _back_to := ""

func _build() -> void:
	var s := Game.state
	_back_to = return_to
	var id: String = open_id if open_id != "" else s.get("gazetteId", "")
	e = Career.edition(id)
	if e.is_empty():
		Router.go.call_deferred("res://scenes/fixtures.tscn" if s.teams.size() else "res://scenes/main_menu.tscn")
		return
	if _back_to == "": s.screen = "gazette"
	_back_target = _back_to if _back_to != "" else "res://scenes/fixtures.tscn"
	backdrop.brightness = 0.55
	header.visible = false
	body.add_theme_constant_override("separation", 14)
	_desk = Control.new()
	_desk.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_desk)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_desk.add_child(_scroll)
	_desk.resized.connect(_layout)
	_paper = PanelContainer.new()
	_paper.custom_minimum_size.x = PAPER_W
	_paper.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_scroll.add_child(_paper)
	var sheet := ColorRect.new()
	sheet.color = Color("f1ebde")
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not Settings.low():
		var mat := ShaderMaterial.new()
		mat.shader = load("res://shaders/newsprint.gdshader")
		sheet.material = mat
		sheet.resized.connect(func(): mat.set_shader_parameter("size", sheet.size))
	_paper.add_child(sheet)
	_col = W.vbox(0)
	_paper.add_child(W.margin(_col, int((PAPER_W - COL_W) / 2)))
	body.add_child(_bar())
	_print_page()

func _layout() -> void:
	var w := minf(PAPER_W + 14, _desk.size.x)
	_scroll.size = Vector2(w, _desk.size.y)
	_scroll.position = Vector2((_desk.size.x - w) / 2, 0)

func _animate_in() -> void:
	if e.is_empty(): return
	_layout()
	_desk.modulate.a = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree(): return
	FX.slide_in(body.get_child(1), Vector2(0, 60), 0.5, 0.5)
	if not _spin or not Settings.visual_effects:
		_desk.create_tween().tween_property(_desk, "modulate:a", 1.0, 0.3)
		return
	# the classic: the paper spins up from the press and lands on the desk
	var sp := FX.spd()
	_desk.pivot_offset = _desk.size / 2
	_desk.scale = Vector2(0.08, 0.08)
	_desk.rotation = -TAU * 1.5
	AudioManager.play("whoosh", 0.7, -2.0)
	var t := _desk.create_tween().set_parallel()
	t.tween_property(_desk, "modulate:a", 1.0, 0.12 / sp)
	t.tween_property(_desk, "scale", Vector2.ONE, 0.85 / sp).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(_desk, "rotation", 0.0, 0.85 / sp).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await t.finished
	if not is_inside_tree(): return
	AudioManager.play("hammer", 0.75, -6.0)
	FX.shake(stage, 6, 0.22)
	if e.isTournamentFinal and e.champion:
		AudioManager.play("fanfare", 1.0, -6.0)
		FX.confetti(stage, [Color(e.champion.get("color", "#f3b941")).lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 160)

# ------------------------------------------------------------------ actions (always visible)
func _bar() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.041, 0.049, 0.067, 0.94), 14, Color(UITheme.GOLD, 0.4), 1, 12))
	var h := W.hbox(12)
	p.add_child(W.margin(h, 12))
	var t := W.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.add_child(UITheme.label("THE NEXT EDITION", 12, UITheme.GOLD, UITheme.display))
	var nx := UITheme.label(e.upcomingFixture, 18, UITheme.TEXT, UITheme.display)
	nx.clip_text = true
	t.add_child(nx)
	h.add_child(t)
	h.add_child(W.small_button("FULL SCORECARD", _to_scorecard))
	h.add_child(W.small_button("PREVIOUS EDITIONS", _toggle_archive))
	var go := FancyButton.make("BACK  →" if _back_to != "" else ("THE CHAMPIONSHIP  →" if _to_finale() else "CONTINUE TOURNAMENT  →"), true, 300)
	go.pressed.connect(_continue)
	h.add_child(go)
	return p

## The final's paper leads to the trophy (the original did this only in
## Scout Mode, and even for a final from an older tournament).
func _to_finale() -> bool:
	return e.isTournamentFinal and e.tournamentId == Game.state.tournamentId

func _continue() -> void:
	open_id = ""
	return_to = ""
	if _back_to != "": Router.go(_back_to)
	elif _to_finale(): Router.go("res://scenes/finale.tscn")
	else: Router.go("res://scenes/fixtures.tscn")

func _back() -> void:
	if _archive:
		_toggle_archive()
		return
	open_id = ""
	return_to = ""
	super._back()

func _to_scorecard() -> void:
	AudioManager.play("whoosh", 1.2, -8.0)
	_scroll.create_tween().tween_property(_scroll, "scroll_vertical", int(_scorecard.position.y), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

# ------------------------------------------------------------------ ink
static func _serif(w := 500) -> Font: return UITheme.weight("res://assets/fonts/Playfair.ttf", w)
static func _sans(w := 600) -> Font: return UITheme.weight("res://assets/fonts/Oswald.ttf", w)

func _t(text: String, size: int, color := INK, font: Font = null, wrap := true, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := UITheme.label(text, size, color, font if font else _serif(), align)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _kick(text: String) -> Label:
	return _t(text, 14, RED_INK, _sans(600), false)

func _rule(w := 1, color := RULE) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size.y = w
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c

## Columns split by hairlines, equal widths.
func _columns(cells: Array, gap := 22) -> HBoxContainer:
	var h := W.hbox(gap)
	for i in cells.size():
		if i:
			var v := ColorRect.new()
			v.color = HAIR
			v.custom_minimum_size.x = 1
			h.add_child(v)
		cells[i].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cells[i].size_flags_stretch_ratio = cells[i].get_meta("ratio", 1.0)
		h.add_child(cells[i])
	return h

## Press photo of a player; initials on a plate when there is no portrait.
func _photo(player: String, size: Vector2) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = size
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var sb := UITheme.box(Color("ddd3c0"), 0, INK, 2)
	sb.set_content_margin_all(5)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := PlayerDB.portrait(player)
	if tex:
		var r := TextureRect.new()
		r.texture = tex
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if _halftone == null:
			_halftone = ShaderMaterial.new()
			_halftone.shader = load("res://shaders/halftone.gdshader")
		r.material = _halftone
		frame.add_child(r)
	else:
		var l := _t(PlayerDB.initials(player), int(size.y * 0.36), SOFT, _serif(900), false, HORIZONTAL_ALIGNMENT_CENTER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		l.add_theme_stylebox_override("normal", UITheme.box(Color("cfc4ae"), 0))
		frame.add_child(l)
	return frame

func _section(kicker: String, title: String) -> void:
	_col.add_child(_gap(26))
	_col.add_child(_rule(1))
	_col.add_child(_gap(16))
	_col.add_child(_kick(kicker))
	_col.add_child(_t(title, 42, INK, _serif(800)))
	_col.add_child(_gap(12))

func _team_name(index: int) -> String:
	for t in e.teams:
		if int(t.index) == index: return t.name
	return "Team"

static func date_text(at: String) -> String:
	var d := Time.get_datetime_dict_from_datetime_string(at, false)
	if d.is_empty() or int(d.get("year", 0)) == 0: return at
	return "%d %s %d" % [d.day, ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][int(d.month) - 1], d.year]

# ------------------------------------------------------------------ the page
func _print_page() -> void:
	for c in _col.get_children(): c.queue_free()
	_masthead()
	if e.isTournamentFinal and e.champion and e.championshipHeadline: _championship()
	_leaders_strip()
	_lead_story()
	_spotlight()
	if e.playerHeadlines.size(): _people()
	_around()
	_scorecards()
	_col.add_child(_gap(22))
	_col.add_child(_rule(1, HAIR))
	_col.add_child(_gap(8))
	_col.add_child(_t("Every figure on this page is drawn from the completed match or its tournament archive.", 14, FAINT, _serif(450), true, HORIZONTAL_ALIGNMENT_CENTER))

func _masthead() -> void:
	var m := TextureRect.new()
	m.texture = load("res://assets/backgrounds/gazette-masthead.png")
	m.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	m.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	m.custom_minimum_size = Vector2(0, 262)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.add_child(m)
	_col.add_child(_gap(10))
	var meta := W.hbox(10)
	var cells := ["EDITION %02d" % int(e.editionNumber), String(e.tournamentName).to_upper(), "%d OVERS A SIDE" % int(e.oversPerInnings), date_text(e.playedAt).to_upper()]
	for i in 4:
		var l := _t(cells[i], 14, SOFT, _sans(500), false, [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT][i])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		meta.add_child(l)
	_col.add_child(meta)
	_col.add_child(_gap(6))
	_col.add_child(_rule(1))
	_col.add_child(_gap(8))
	var line := W.hbox(16)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 2:
		var inn: Dictionary = e.matchResult.innings[i]
		var nm := _t(_team_name(int(inn.battingTeamIndex)), 20, INK, _serif(800), false)
		var sc := _t("%d/%d · %s ov" % [int(inn.score), int(inn.wickets), Gazette.overs_text(int(inn.legalBalls))], 18, SOFT, _sans(500), false)
		for l in ([nm, sc] if i == 0 else [sc, nm]): line.add_child(l)
		if i == 0: line.add_child(_t("v", 24, RED_INK, _serif(900), false))
	_col.add_child(line)
	_col.add_child(_gap(8))
	_col.add_child(_rule(3, INK))
	_col.add_child(_gap(16))

func _championship() -> void:
	var p := PanelContainer.new()
	var sb := UITheme.box(Color(0.67, 0.5, 0.19, 0.13), 0)
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = INK
	p.add_theme_stylebox_override("panel", sb)
	var h := W.hbox(28)
	p.add_child(W.margin(h, 18))
	var tr := TextureRect.new()
	tr.texture = load("res://assets/backgrounds/trophy.png")
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(130, 170)
	h.add_child(tr)
	var v := W.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_kick("THE FINAL · CHAMPIONS CROWNED"))
	var ch := _t(e.championshipHeadline, 50, INK, _serif(900))
	ch.add_theme_constant_override("line_spacing", -16)
	v.add_child(ch)
	v.add_child(_t("%s are the Cricket Clash champions." % e.champion.name, 20, SOFT, _serif(600)))
	h.add_child(v)
	_col.add_child(p)
	_col.add_child(_gap(18))

func _leaders_strip() -> void:
	var head := W.hbox(10)
	head.add_child(_kick("TOURNAMENT WATCH"))
	head.add_child(W.spacer())
	head.add_child(_t("The leaders’ board", 18, INK, _serif(700), false))
	_col.add_child(head)
	_col.add_child(_gap(4))
	_col.add_child(_rule(1, HAIR))
	_col.add_child(_gap(8))
	var L: Dictionary = e.leaders
	var names := func(l: Array) -> String:
		return "No qualifying figure yet" if l.is_empty() else " / ".join(l.slice(0, 3).map(func(x): return "%s · %s" % [x.name, x.teamName])) + (" + %d more" % (l.size() - 3) if l.size() > 3 else "")
	var stat := func(l: Array) -> String: return "—" if l.is_empty() else l[0].statistic
	var bb = L.bestBowling
	var cells := []
	for c in [["ORANGE CAP", stat.call(L.orangeCap), names.call(L.orangeCap)], ["PURPLE CAP", stat.call(L.purpleCap), names.call(L.purpleCap)],
			["MOST SIXES", stat.call(L.mostSixes), names.call(L.mostSixes)],
			["BEST BOWLING", bb.statistic if bb else "—", "%s · %s" % [bb.name, bb.teamName] if bb else "No bowling figures yet"]]:
		var v := W.vbox(0)
		v.add_child(_kick(c[0]))
		v.add_child(_t(c[1], 25, INK, _serif(800), false))
		v.add_child(_t(c[2], 14, SOFT, _serif(500)))
		cells.append(v)
	_col.add_child(_columns(cells))
	_col.add_child(_gap(8))
	_col.add_child(_rule(1))
	_col.add_child(_gap(16))

func _lead_story() -> void:
	var top := W.hbox(12)
	var cat := _t(e.category, 14, Color("fff8ec"), _sans(600), false)
	var sb := UITheme.box(RED_INK, 0)
	sb.content_margin_left = 12; sb.content_margin_right = 12; sb.content_margin_top = 3; sb.content_margin_bottom = 3
	cat.add_theme_stylebox_override("normal", sb)
	top.add_child(cat)
	top.add_child(W.spacer())
	top.add_child(_t("THE MATCH REPORT · %s" % " v ".join(e.teams.map(func(t): return t.abbreviation)), 14, SOFT, _sans(500), false))
	_col.add_child(top)
	_col.add_child(_gap(6))
	var hl: String = e.headline
	var h := _t(hl, 70 if hl.length() <= 62 else (58 if hl.length() <= 90 else 48), INK, _serif(900))
	h.add_theme_constant_override("line_spacing", -10)
	_col.add_child(h)
	_col.add_child(_gap(6))
	_col.add_child(_t(e.subheadline, 23, SOFT, _serif(500)))
	_col.add_child(_gap(14))
	_col.add_child(_rule(1))
	_col.add_child(_gap(14))
	var cells := []
	var potm = e.spotlight.playerOfMatch
	if potm:
		var pv := W.vbox(6)
		pv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		pv.add_child(_photo(potm.name, Vector2(250, 312)))
		pv.add_child(_t("%s, player of the match: %s." % [potm.name, _potm_text(potm)], 15, SOFT, _serif(600)))
		pv.custom_minimum_size.x = 250
		pv.set_meta("ratio", 1.0)
		cells.append(pv)
	for c in [["FIRST INNINGS", e.report.firstInnings], ["THE CHASE", e.report.secondInnings], ["TURNING POINT", e.report.turningPoint]]:
		var v := W.vbox(6)
		v.add_child(_kick(c[0]))
		v.add_child(_t(c[1], 19, Color("363229"), _serif(480)))
		cells.append(v)
	_col.add_child(_columns(cells))
	_col.add_child(_gap(12))
	_col.add_child(_rule(1, HAIR))
	_col.add_child(_gap(8))
	_col.add_child(_t(e.report.result, 22, RED_INK, _serif(700)))

func _potm_text(p: Dictionary) -> String:
	var bits := []
	if int(p.get("balls", 0)) > 0: bits.append("%d off %d" % [int(p.runs), int(p.balls)])
	if int(p.get("wickets", 0)) > 0: bits.append("%d/%d" % [int(p.wickets), int(p.conceded)])
	if int(p.get("catches", 0)) > 0: bits.append("%d catch%s" % [int(p.catches), "" if int(p.catches) == 1 else "es"])
	return ", ".join(bits) if bits.size() else p.teamName

func _spotlight() -> void:
	_section("THE FIGURES BEHIND THE STORY", "Player spotlight")
	var sp: Dictionary = e.spotlight
	var cells := []
	for c in [["PLAYER OF THE MATCH", sp.playerOfMatch, _potm_text(sp.playerOfMatch) if sp.playerOfMatch else "", "No award recorded"],
			["BEST BAT", sp.bestBatting, sp.bestBatting.statistic if sp.bestBatting else "", "No batting performance recorded"],
			["BEST BOWLING", sp.bestBowling, sp.bestBowling.statistic if sp.bestBowling else "", "No bowling performance recorded"]]:
		var h := W.hbox(16)
		if c[1]: h.add_child(_photo(c[1].name, Vector2(104, 128)))
		var v := W.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(_kick(c[0]))
		v.add_child(_t(c[1].name if c[1] else "Not recorded", 25, INK, _serif(800)))
		v.add_child(_t("%s · %s" % [c[1].teamName, c[2]] if c[1] else c[3], 15, SOFT, _serif(500)))
		h.add_child(v)
		cells.append(h)
	_col.add_child(_columns(cells))
	_col.add_child(_gap(10))
	_col.add_child(_t(sp.turningPoint, 18, SOFT, _serif(600)))

func _people() -> void:
	_section("SCORECARD-LED COMMENTARY", "The people behind the numbers")
	var cells := []
	for hl in e.playerHeadlines:
		var v := W.vbox(4)
		v.add_child(_kick(hl.category))
		v.add_child(_t(hl.text, 21, INK, _serif(700)))
		v.add_child(_t("%s · %s" % [hl.playerName, hl.teamName], 14, FAINT, _serif(500)))
		cells.append(v)
	_col.add_child(_columns(cells))

func _around() -> void:
	_section("THE SEASON SO FAR", "Around the tournament")
	var pts := W.vbox(6)
	pts.add_child(_t("Points table", 22, INK, _serif(800)))
	var k := 0
	for r in e.standings:
		k += 1
		pts.add_child(_line("%02d" % k, r.name, "%d W · %d L" % [int(r.w), int(r.l)], "%d PTS" % int(r.pts)))
	var cells := [pts]
	for b in [["Orange Cap · runs", e.leaders.topRunScorers], ["Purple Cap · wickets", e.leaders.topWicketTakers]]:
		var v := W.vbox(6)
		v.add_child(_t(b[0], 22, INK, _serif(800)))
		if b[1].is_empty(): v.add_child(_t("No qualifying figures recorded yet.", 16, SOFT))
		for i in b[1].size(): v.add_child(_line("%02d" % (i + 1), b[1][i].name, b[1][i].teamName, b[1][i].statistic))
		cells.append(v)
	_col.add_child(_columns(cells, 26))
	_col.add_child(_gap(16))
	_col.add_child(_rule(1, HAIR))
	_col.add_child(_gap(8))
	var line := W.hbox(40)
	for c in [["TOURNAMENT PROGRESS", e.tournamentProgress], ["UPCOMING FIXTURE", e.upcomingFixture]]:
		var v := W.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(_kick(c[0]))
		v.add_child(_t(c[1], 18, INK, _serif(600)))
		line.add_child(v)
	_col.add_child(line)

func _line(n: String, name: String, small: String, value: String) -> Control:
	var h := W.hbox(10)
	var a := _t(n, 15, RED_INK, _sans(600), false)
	a.custom_minimum_size.x = 26
	h.add_child(a)
	var v := W.vbox(-4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nm := _t(name, 18, INK, _serif(700), false)
	nm.clip_text = true
	v.add_child(nm)
	var sm := _t(small, 13, FAINT, _serif(500), false)
	sm.clip_text = true
	v.add_child(sm)
	h.add_child(v)
	var b := _t(value, 18, INK, _sans(600), false, HORIZONTAL_ALIGNMENT_RIGHT)
	b.custom_minimum_size.x = 84
	h.add_child(b)
	return h

func _scorecards() -> void:
	_section("THE COMPLETE RECORD", "Full match scorecard")
	_scorecard = _col.get_child(_col.get_child_count() - 3)
	var cells := []
	for i in 2: cells.append(_innings(i))
	_col.add_child(_columns(cells, 26))

func _cells(values: Array, widths: Array, head := false, dim := false) -> Control:
	var h := W.hbox(6)
	for i in values.size():
		var l := _t(str(values[i]), 13 if head else (14 if i == 1 and widths[1] < 0 else 16), FAINT if head or dim else (INK if i == 0 else SOFT), _sans(500) if head else (_serif(700) if i == 0 else _serif(500)), false,
			HORIZONTAL_ALIGNMENT_LEFT if widths[i] <= 0 else HORIZONTAL_ALIGNMENT_RIGHT)
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if widths[i] <= 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.size_flags_stretch_ratio = 1.0 if i == 0 else 1.15
		else: l.custom_minimum_size.x = widths[i]
		h.add_child(l)
	return h

func _innings(i: int) -> Control:
	var inn: Dictionary = e.matchResult.innings[i]
	var v := W.vbox(3)
	var head := W.hbox(8)
	var tv := W.vbox(-4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(_kick("FIRST INNINGS" if i == 0 else "SECOND INNINGS"))
	var tn := _t(_team_name(int(inn.battingTeamIndex)), 26, INK, _serif(800), false)
	tn.clip_text = true
	tv.add_child(tn)
	head.add_child(tv)
	var sv := W.vbox(-6)
	sv.add_child(_t("%d/%d" % [int(inn.score), int(inn.wickets)], 34, INK, _serif(900), false, HORIZONTAL_ALIGNMENT_RIGHT))
	sv.add_child(_t("%s overs" % Gazette.overs_text(int(inn.legalBalls)), 14, SOFT, _serif(500), false, HORIZONTAL_ALIGNMENT_RIGHT))
	head.add_child(sv)
	v.add_child(head)
	v.add_child(_rule(1))
	var bw := [0, -1, 36, 36, 34, 34, 62]
	v.add_child(_cells(["BATTER", "DISMISSAL", "R", "B", "4s", "6s", "SR"], bw, true))
	for c in inn.battingStats:
		var how := Gazette.dismissal_text(inn, c)
		var sr := "%.1f" % (int(c.runs) * 100.0 / int(c.balls)) if int(c.balls) else "—"
		v.add_child(_cells([c.name, how, "", "", "", "", ""], bw, false, true) if how == "did not bat" else _cells([c.name, how, int(c.runs), int(c.balls), int(c.fours), int(c.sixes), sr], bw))
	v.add_child(_rule(1, HAIR))
	var eb: Dictionary = inn.extrasBreakdown
	v.add_child(_t("EXTRAS %d (W %d, NB %d, B %d, LB %d)   ·   TOTAL %d/%d%s" % [int(inn.extras), int(eb.wides), int(eb.noBalls), int(eb.byes), int(eb.legByes), int(inn.score), int(inn.wickets),
		"   ·   TARGET %d" % int(e.matchResult.target) if i == 1 else ""], 14, SOFT, _sans(500)))
	v.add_child(_gap(10))
	v.add_child(_t("Bowling · %s" % _team_name(int(inn.bowlingTeamIndex)), 18, INK, _serif(800)))
	var ow := [0, 56, 56, 56, 70]
	v.add_child(_cells(["BOWLER", "O", "R", "W", "ECON"], ow, true))
	for n in inn.bowlingStats:
		var f: Dictionary = inn.bowlingStats[n]
		if int(f.balls) == 0: continue
		v.add_child(_cells([n, Gazette.overs_text(int(f.balls)), int(f.runs), int(f.wickets), "%.2f" % (int(f.runs) * 6.0 / int(f.balls))], ow))
	v.add_child(_gap(10))
	v.add_child(_t("Fall of wickets", 18, INK, _serif(800)))
	if inn.wicketsLog.is_empty(): v.add_child(_t("No wickets fell.", 16, SOFT))
	var k := 0
	for w in inn.wicketsLog:
		k += 1
		var at := str(int(w.teamScore)) if w.get("teamScore") != null else "—"
		v.add_child(_t("%d–%s  %s  (%s overs · %s)" % [k, at, w.batter, Gazette.fow_over(int(w.ball)), w.dismissal], 15, SOFT, _serif(500)))
	return v

# ------------------------------------------------------------------ bound volumes
func _toggle_archive() -> void:
	if _archive:
		AudioManager.play("ui_back")
		_archive.queue_free()
		_archive = null
		return
	_archive = Control.new()
	_archive.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_archive.z_index = 30
	add_child(_archive)
	var dim := ColorRect.new()
	dim.color = Color(0.017, 0.02, 0.027, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(ev): if ev is InputEventMouseButton and ev.pressed: _toggle_archive())
	_archive.add_child(dim)
	var pnl := W.panel("The bound volumes", "Every saved Gazette, newest first. Choose one to read it.", "")
	var p: PanelContainer = pnl[0]
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.042, 0.05, 0.068, 1.0), 18, Color(UITheme.GOLD, 0.6), 1, 24))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(1200, 800)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_archive.add_child(p)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 590
	pnl[1].add_child(sc)
	var v := W.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(v)
	var all: Array = Career.editions().duplicate()
	all.reverse()
	var seen := {}
	for x in all:
		if not seen.has(x.tournamentId):
			seen[x.tournamentId] = true
			v.add_child(UITheme.label(String(x.tournamentName).to_upper(), 16, UITheme.GOLD, UITheme.display))
		v.add_child(_volume(x))
	var foot := W.hbox(10)
	foot.add_child(UITheme.label("%d edition%s saved on this device" % [all.size(), "" if all.size() == 1 else "s"], 14, UITheme.MUTED))
	foot.add_child(W.spacer())
	foot.add_child(W.small_button("CLOSE ARCHIVE", _toggle_archive))
	pnl[1].add_child(foot)
	_archive.modulate.a = 0.0
	_archive.create_tween().tween_property(_archive, "modulate:a", 1.0, 0.2)

func _volume(x: Dictionary) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 82
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var on: bool = x.id == e.id
	b.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.GOLD, 0.14) if on else Color(1, 1, 1, 0.04), 10, Color(UITheme.GOLD, 0.8 if on else 0.12), 1))
	b.add_theme_stylebox_override("hover", UITheme.box(Color(UITheme.GOLD, 0.2), 10, UITheme.GOLD, 1))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(UITheme.GOLD, 0.3), 10, UITheme.GOLD, 1))
	var v := W.vbox(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 16; v.offset_right = -16; v.offset_top = 6; v.offset_bottom = -6
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var score := " · ".join(x.matchResult.innings.map(func(i):
		var nm := ""
		for t in x.teams: if int(t.index) == int(i.battingTeamIndex): nm = t.abbreviation
		return "%s %d/%d" % [nm, int(i.score), int(i.wickets)]))
	for c in [["EDITION %02d · %s%s" % [int(x.editionNumber), date_text(x.playedAt), "  ·  🏆 THE FINAL" if x.isTournamentFinal else ""], 12, UITheme.GOLD, UITheme.display],
			[x.headline, 19, UITheme.TEXT, _serif(700)], [score, 13, UITheme.MUTED, UITheme.body]]:
		var l := UITheme.label(c[0], c[1], c[2], c[3])
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	b.pressed.connect(func(): _show_edition(x))
	return b

func _show_edition(x: Dictionary) -> void:
	AudioManager.play("card_reveal", 1.0, -4.0)
	_toggle_archive()
	e = x
	if _back_to == "" and x.tournamentId == Game.state.tournamentId: Game.state.gazetteId = x.id
	_scroll.scroll_vertical = 0
	_print_page()
	var old := body.get_child(1)
	body.remove_child(old)
	old.queue_free()
	body.add_child(_bar())
	_desk.modulate.a = 0.0
	_desk.create_tween().tween_property(_desk, "modulate:a", 1.0, 0.35)
