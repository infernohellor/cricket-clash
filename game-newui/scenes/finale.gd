extends ScreenBase
## The championship ceremony. Scout Mode keeps the original
## ScoutModeFinaleScreen (champion, then the declassified intelligence
## report); every tournament now gets a trophy presentation and an awards
## stage. Also shows the report of an archived Scout tournament.

## Set by the Scout archives screen to show an older tournament.
static var archive_id := ""

var _arc := ""              # archived tournament being shown ("" = current)
var _stage_id := "champion" # champion | awards | files
var _content: VBoxContainer
var _foot: HBoxContainer
var _final: Dictionary      # {winner, home, away, homeScore, ..., comment}
var _teams: Array
var _assignments: Array
var _scout := false
var _tid := ""

func _music() -> String: return "anthem"
func _crowd() -> float: return 2.0

func _build() -> void:
	var s := Game.state
	_arc = archive_id
	if _arc != "":
		var a := Career.scout_archive(_arc)
		if a.is_empty():
			Router.go.call_deferred("res://scenes/scout_archives.tscn")
			return
		_final = a.finalResult
		_teams = a.teams
		_assignments = a.assignments
		_scout = true
		_tid = _arc
		_stage_id = "champion"
	else:
		if MatchFlow.champion(s) < 0 and not s.scout.get("finalResult"):
			Router.go.call_deferred("res://scenes/fixtures.tscn")
			return
		s.screen = "finale"
		_scout = s.scout.get("enabled", false)
		_tid = s.tournamentId
		_teams = s.scout.finalTeams if _scout and s.scout.get("finalTeams") else s.teams
		_final = s.scout.finalResult if _scout and s.scout.get("finalResult") else s.lastResult
		_assignments = s.scout.get("assignments", []) if _scout else []
	_back_target = "res://scenes/scout_archives.tscn" if _arc != "" else "res://scenes/fixtures.tscn"
	header.add_child(W.back_link("SCOUT ARCHIVES" if _arc != "" else "FIXTURES", _back))
	_content = W.vbox(14)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_content)
	_foot = W.hbox(12)
	body.add_child(_foot)
	_render()

func _back() -> void:
	archive_id = ""
	super._back()

func _declassified() -> bool:
	if _arc != "": return Career.scout_archive(_arc).get("declassified", false)
	return Game.state.scout.get("declassified", false)

func _stages() -> Array:
	var l := ["champion"]
	if not Career.season(_tid).is_empty(): l.append("awards")
	if _scout: l.append("files")
	return l

func _go_stage(id: String) -> void:
	_stage_id = id
	AudioManager.play("whoosh", 1.0, -6.0)
	_render()

func _render() -> void:
	for c in _content.get_children(): c.queue_free()
	for c in _foot.get_children():
		_foot.remove_child(c)
		c.queue_free()
	match _stage_id:
		"champion": _champion_stage()
		"awards": _awards_stage()
		"files": _files_stage()
	var st := _stages()
	_foot.add_child(UITheme.label("STAGE %02d / %02d" % [st.find(_stage_id) + 1, st.size()], 15, UITheme.GOLD, UITheme.display))
	_foot.add_child(W.spacer())
	if _arc == "":
		var ed := Career.edition(Game.state.get("gazetteId", ""))
		if not ed.is_empty(): _foot.add_child(W.small_button("📰 THE GAZETTE", func(): Router.go("res://scenes/gazette.tscn")))
		_foot.add_child(W.small_button("MAIN MENU", func(): Router.go("res://scenes/main_menu.tscn")))
	_foot.add_child(W.small_button("RETURN TO ARCHIVES" if _arc != "" else "RETURN TO FIXTURES", _back))
	var i := st.find(_stage_id)
	if i > 0: _foot.add_child(W.small_button("←  PREVIOUS", func(): _go_stage(st[i - 1])))
	if i + 1 < st.size():
		var nxt: String = st[i + 1]
		var label := "SEASON AWARDS  →"
		if nxt == "files": label = "THE INTELLIGENCE REPORT  →" if _declassified() else "DECLASSIFY THE INTELLIGENCE  →"
		var go := FancyButton.make(label, true, 320)
		go.pressed.connect(func():
			if nxt == "files" and not _declassified(): Game.declassify(_tid)
			_go_stage(nxt))
		_foot.add_child(go)
	elif _arc == "" and MatchNet.mode() != "client":
		var ns := FancyButton.make("START A NEW SEASON  →", true, 300)
		ns.pressed.connect(func(): Game.prepare_new_season(["real"]); Router.go("res://scenes/setup.tscn"))
		_foot.add_child(ns)

func _team(i: int) -> Dictionary:
	return _teams[i] if i >= 0 and i < _teams.size() else {name = "Finalist", abbreviation = "—", color = "#d6a84c", participant = ""}

func _head(eyebrow: String, title: String, sub := "") -> void:
	var v := W.vbox(0)
	v.add_child(UITheme.label(eyebrow, 17, UITheme.GOLD, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UITheme.label(title, 54, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER))
	if sub != "": v.add_child(UITheme.label(sub, 18, Color(UITheme.TEXT, 0.75), null, HORIZONTAL_ALIGNMENT_CENTER))
	_content.add_child(v)

# ------------------------------------------------------------------ 1: the trophy
func _champion_stage() -> void:
	var w := _team(int(_final.winner))
	var l := _team(int(_final.away) if int(_final.winner) == int(_final.home) else int(_final.home))
	var col := Color(w.color)
	var pedestal := Control.new()
	pedestal.custom_minimum_size.y = 400
	pedestal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(W.spacer(false))
	_content.add_child(pedestal)
	var trophy := TextureRect.new()
	trophy.texture = load("res://assets/backgrounds/trophy.png")
	trophy.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trophy.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trophy.size = Vector2(300, 390)
	trophy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedestal.add_child(trophy)
	var v := W.vbox(2)
	v.add_child(UITheme.label("TOURNAMENT CHAMPIONS", 20, UITheme.GOLD, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	var name := UITheme.label(w.name.to_upper(), 84, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(name)
	if String(w.get("participant", "")) != "": v.add_child(UITheme.label("LED BY %s" % String(w.participant).to_upper(), 20, UITheme.GOLD_LIGHT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UITheme.label("Runner-up · %s" % l.name, 18, UITheme.SILVER, null, HORIZONTAL_ALIGNMENT_CENTER))
	_content.add_child(v)
	var scores := W.hbox(20)
	scores.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in 2:
		var t := _team(int(_final.home) if k == 0 else int(_final.away))
		var p := PanelContainer.new()
		var won: bool = t.name == w.name
		p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(Color(t.color), 0.2), 0.95), 14, UITheme.GOLD if won else Color(1, 1, 1, 0.15), 2 if won else 1, 10))
		var h := W.hbox(16)
		p.add_child(W.margin(h, 14))
		h.add_child(W.crest(t.abbreviation, Color(t.color), 46))
		var nm := UITheme.label(t.name, 20, UITheme.TEXT, UITheme.display)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(nm)
		h.add_child(UITheme.label("%d/%d" % ([int(_final.homeScore), int(_final.homeWickets)] if k == 0 else [int(_final.awayScore), int(_final.awayWickets)]), 38, UITheme.GOLD_LIGHT if won else UITheme.SILVER, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		scores.add_child(p)
	_content.add_child(scores)
	_content.add_child(UITheme.label(_final.comment, 20, UITheme.TEXT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	if _scout and not _declassified():
		_content.add_child(UITheme.label("THE TROPHY IS DECIDED.   THE SCOUTING FILES REMAIN SEALED.", 14, Color("3ee6c1"), UITheme.typewriter, HORIZONTAL_ALIGNMENT_CENTER))
	_content.add_child(W.spacer(false))
	_present(pedestal, trophy, name, col)

func _present(pedestal: Control, trophy: TextureRect, name: Label, col: Color) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(trophy): return
	var c := pedestal.size / 2
	if Settings.visual_effects:
		var rays := FX.rays(pedestal, c, 420, Color(1.0, 0.78, 0.32), 0.8)
		pedestal.move_child(rays, 0)
		rays.modulate.a = 0.0
		rays.create_tween().tween_property(rays, "modulate:a", 1.0, 1.2).set_delay(0.5)
	trophy.position = c - trophy.size / 2
	trophy.pivot_offset = trophy.size / 2
	trophy.scale = Vector2(0.4, 0.4)
	trophy.modulate.a = 0.0
	var y := trophy.position.y
	trophy.position.y = y + 160
	var t := trophy.create_tween().set_parallel()
	t.tween_property(trophy, "position:y", y, 0.9 / FX.spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(trophy, "scale", Vector2.ONE, 0.9 / FX.spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(trophy, "modulate:a", 1.0, 0.4 / FX.spd())
	AudioManager.play("fanfare")
	AudioManager.play("roar", 1.0, -8.0)
	await t.finished
	if not is_instance_valid(trophy): return
	FX.pop(name, 1.12, 0.6)
	FX.confetti(stage, [col.lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 220)
	FX.burst(stage, pedestal.global_position + c, Color(1.8, 1.4, 0.6), 90, "sparks")
	# gentle float
	if not Settings.low():
		var fl := trophy.create_tween().set_loops()
		fl.tween_property(trophy, "position:y", y - 8, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fl.tween_property(trophy, "position:y", y + 4, 1.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

# ------------------------------------------------------------------ 2: awards
const AWARD_COLORS := {"orange": Color("ff8c3a"), "purple": Color("a66bff"), "mvp": Color("f3b941"), "sixes": Color("4cc9f0"), "sr": Color("37d67a"), "eco": Color("8fd3ff"), "best": Color("ff7a45")}

func _awards_stage() -> void:
	var season := Career.season(_tid)
	_head(String(season.tournamentName).to_upper(), "SEASON AWARDS", "The individual honours of the tournament.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	var v := W.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var by := {}
	for a in season.awards: by[a.id] = a
	var top := W.hbox(16)
	var k := 0
	for id in ["orange", "mvp", "purple"]:
		top.add_child(_award_card(by[id], true, k))
		k += 1
	v.add_child(top)
	var rest := W.hbox(14)
	for id in ["sixes", "sr", "eco", "best"]:
		rest.add_child(_award_card(by[id], false, k))
		k += 1
	v.add_child(rest)

func _award_card(a: Dictionary, big: bool, k: int) -> Control:
	var col: Color = AWARD_COLORS[a.id]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UITheme.box(Color(UITheme.NAVY.lerp(col, 0.1), 0.95), 18, Color(col, 0.75), 2 if big else 1, 14)
	sb.border_width_top = 5
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(W.margin(v, 16))
	v.add_child(UITheme.label(a.label, 20 if big else 15, col.lightened(0.25), UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	var pl := PlayerDB.by_name(a.player)
	if not pl.is_empty():
		var th := SquadView.thumb(pl, 170.0 if big else 84.0)
		th.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(th)
	else:
		var gap := Control.new()
		gap.custom_minimum_size.y = 170 if big else 84
		v.add_child(gap)
	var n := UITheme.label(a.player if a.player != "" else "Not awarded", 32 if big else 21, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(n)
	v.add_child(UITheme.label(a.value, 20 if big else 16, UITheme.GOLD_LIGHT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER))
	var tm := UITheme.label(a.team, 14, UITheme.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER)
	tm.clip_text = true
	v.add_child(tm)
	p.modulate.a = 0.0
	p.ready.connect(func():
		await get_tree().create_timer((0.15 + k * 0.22) / FX.spd()).timeout
		if not is_instance_valid(p): return
		AudioManager.play("card_reveal", 0.9 + k * 0.05, -5.0)
		p.create_tween().tween_property(p, "modulate:a", 1.0, 0.25)
		FX.pop(p, 1.08, 0.5))
	return p

# ------------------------------------------------------------------ 3: the files (Scout Mode)
const TEAL := Color("3ee6c1")

func _outcome(a: Dictionary) -> String:
	match a.cardId:
		"breakout-star":
			var boost := "No hidden player boost was assigned."
			if a.get("hiddenImprovement") and a.get("hiddenAttribute"):
				boost = "Hidden edge: +%d %s; original OVR %s." % [int(a.hiddenImprovement), "bowling skill" if a.hiddenAttribute == "bowlingSkill" else "batting skill", str(a.get("targetOriginalOverall", "—"))]
			return "%s Target: %s. %s" % [boost, a.get("targetPlayerName", "No eligible target was available"), a.get("resultDetails", "The target was not purchased by the recipient.")]
		"underdog-project":
			var l := []
			for i in a.qualifyingPlayerIds.size():
				var id: String = a.qualifyingPlayerIds[i]
				l.append("%s (base OVR %s)" % [a.qualifyingPlayerNames[i] if i < a.qualifyingPlayerNames.size() else id, str(a.qualifyingPlayerOveralls.get(id, "—"))])
			var done := "Completed in %s." % _match_name(a.underdogCompletedMatchId) if a.get("underdogCompletedMatchId") else "No league win completed the objective."
			return "%s. %s" % [", ".join(l) if l.size() else "No qualifying players remained in the squad", done]
		"pookie-sabanth-deal":
			var sg = a.get("sponsoredSigning")
			if sg is Dictionary: return "%s · %s paid by %s." % [sg.playerName, CricketRules.format_currency(sg.winningBidLakhs), sg.get("sponsoringSource", "Pookie Sabanth")]
			return a.get("resultDetails", "No eligible sponsored signing was completed.")
	var trig := "Triggered by the defeat in %s." % _match_name(a.comebackTriggerMatchId) if a.get("comebackTriggerMatchId") else "No completed league defeat triggered the clause."
	var use := "The temporary boost was used in %s." % _match_name(a.comebackAppliedMatchId) if a.get("comebackAppliedMatchId") else "The temporary boost was not used."
	return "%s %s" % [trig, use]

## "league:2" -> "league match 3"
static func _match_name(id) -> String:
	var t := String(id)
	if t.begins_with("league:"): return "league match %d" % (int(t.substr(7)) + 1)
	if t.begins_with("playoff:semi-"): return "semi-final %s" % t.substr(13)
	if t == "playoff:final": return "the final"
	return "a friendly"

func _files_stage() -> void:
	_head("STAGE %02d · SECRET OBJECTIVES REVEALED" % _stages().size(), "CLASSIFIED FILES — DECLASSIFIED",
		"The championship belongs to %s; the most successful scout is a separate honour." % _team(int(_final.winner)).name)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	var v := W.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	var k := 0
	for a in _assignments:
		g.add_child(_file_card(a, k))
		k += 1
	var counts := {}
	for a in _assignments:
		if a.status in ["SUCCESS", "ACTIVATED"]:
			if not counts.has(a.teamId): counts[a.teamId] = {who = "%s · %s" % [a.participantName, _team(int(a.teamIndex)).name], n = 0}
			counts[a.teamId].n += 1
	var best := 0
	for c in counts.values(): best = maxi(best, c.n)
	var top := counts.values().filter(func(c): return c.n == best).map(func(c): return c.who)
	var row := W.hbox(14)
	for c in [["TOURNAMENT CHAMPION", _team(int(_final.winner)).name, "Decided by the championship final.", UITheme.GOLD],
			["MOST SUCCESSFUL SCOUT", " · ".join(top) if top.size() else "No card objectives completed",
			"%d completed card objective%s" % [best, "" if best == 1 else "s"] if best else "The title and the secret objectives are separate achievements.", TEAL]]:
		var pnl := W.panel("", "", "", c[3])
		pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pnl[1].add_child(UITheme.label(c[0], 14, c[3], UITheme.display))
		var n := UITheme.label(c[1], 26, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		n.autowrap_mode = TextServer.AUTOWRAP_WORD
		pnl[1].add_child(n)
		pnl[1].add_child(UITheme.label(c[2], 15, UITheme.MUTED))
		row.add_child(pnl[0])
	v.add_child(row)
	var done := counts.values().map(func(c): return c.who)
	var dl := UITheme.label("PARTICIPANTS WHO COMPLETED AN OBJECTIVE:  %s" % (" · ".join(done) if done.size() else "none"), 15, UITheme.SILVER, UITheme.typewriter)
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(dl)

func _file_card(a: Dictionary, k: int) -> Control:
	var d := ScoutMode.card(a.cardId)
	var t := _team(int(a.teamIndex))
	var won: bool = a.status in ["SUCCESS", "ACTIVATED"]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = 400
	var sb := UITheme.box(Color(0.058, 0.068, 0.093, 0.95), 14, Color(TEAL if won else UITheme.MUTED, 0.6), 1, 10)
	sb.border_width_left = 5
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(8)
	p.add_child(W.margin(v, 16))
	var h := W.hbox(12)
	h.add_child(W.crest(t.abbreviation, Color(t.color), 44))
	var tv := W.vbox(4)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var who := UITheme.label("%s · %s" % [a.participantName, t.name], 13, TEAL, UITheme.display)
	who.clip_text = true
	tv.add_child(who)
	var ti := UITheme.label(d.title, 23, UITheme.TEXT, UITheme.typewriter)
	ti.autowrap_mode = TextServer.AUTOWRAP_WORD
	tv.add_child(ti)
	h.add_child(tv)
	v.add_child(h)
	v.add_child(W.tag("FINAL STATUS · %s" % a.status, UITheme.GREEN if won else UITheme.RED, 15))
	for c in [["SECRET OBJECTIVE", d.objective], ["RESULT", _outcome(a)]]:
		v.add_child(UITheme.label(c[0], 12, UITheme.GOLD, UITheme.display))
		var l := UITheme.label(c[1], 15, UITheme.SILVER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(l)
	if won:
		var r := UITheme.label("✓ " + d.effect, 14, UITheme.GREEN)
		r.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(r)
	p.modulate.a = 0.0
	p.ready.connect(func():
		await get_tree().create_timer((0.15 + k * 0.2) / FX.spd()).timeout
		if not is_instance_valid(p): return
		AudioManager.play("hammer", 1.3, -10.0)
		p.create_tween().tween_property(p, "modulate:a", 1.0, 0.25)
		FX.pop(p, 1.1, 0.4))
	return p
