extends ScreenBase
## Team comparison (original TeamComparisonScreen): six strength categories
## for two match squads (first XI), with "the edge". Informative only.
## Before a match it compares the two sides; from the squad room you can
## pick any two teams.

const LABELS := [["batting", "Batting strength"], ["bowling", "Bowling strength"], ["allRounder", "All-rounder strength"],
	["fielding", "Fielding strength"], ["wicketkeeping", "Wicketkeeping strength"], ["overall", "Overall squad strength"]]

var home := 0
var away := 1
var _panel_holder: VBoxContainer
var _pickers: Array = []
var _prematch := false

func _place() -> String: return "pitch"

func _build() -> void:
	var s := Game.state
	var m = s.get("activeMatch")
	_prematch = m is Dictionary and m.has("home")
	if _prematch:
		s.screen = "comparison"
		home = int(m.home); away = int(m.away)
		set_header("BACK TO FIXTURES", "res://scenes/fixtures.tscn", "\ue170  PRE-MATCH ANALYSIS · %s" % _stage_name(m.fixtureId), "Know the matchup.")
		if not s.config.scoutMode: body.add_child(MatchUI.bonus_banner(s))
		body.add_child(_holder())
		var go := W.hbox(14)
		go.add_child(W.spacer())
		if MatchNet.mode() == "client":
			go.add_child(UITheme.label("THE HOST OPENS THE LINEUPS · YOU PICK YOUR OWN TEAM ON THIS LAPTOP", 16, UITheme.GOLD_LIGHT, UITheme.display))
		else:
			var b := FancyButton.make("SET THE LINEUPS  →", true, 340)
			b.pressed.connect(func(): Router.go("res://scenes/lineup.tscn"))
			go.add_child(b)
		body.add_child(go)
		_render()
		return
	set_header("BACK TO THE SQUAD ROOM", "res://scenes/squads.tscn", "\ue170  PRE-MATCH ANALYSIS", "Know the matchup.", "Squad ratings for the players taking the field.")
	var pick := W.hbox(14)
	var names: Array = s.teams.map(func(t): return t.name)
	for side in 2:
		pick.add_child(UITheme.label("HOME" if side == 0 else "AWAY", 14, UITheme.MUTED, UITheme.display))
		var o := W.option(names, home if side == 0 else away)
		o.custom_minimum_size.x = 360
		o.item_selected.connect(func(i):
			if side == 0: home = i
			else: away = i
			_render())
		pick.add_child(o)
		_pickers.append(o)
	body.add_child(pick)
	body.add_child(_holder())
	_render()

## The comparison sits in a scroll area, so on any screen size the buttons
## under it stay visible.
func _holder() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel_holder = W.vbox(0)
	_panel_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_panel_holder)
	return sc

## Leaving the pre-match screen backwards cancels the match (original onBack).
func _back() -> void:
	if _prematch:
		Game.state.activeMatch = null
		Game.state.screen = "fixtures"
	super._back()

static func _stage_name(fid: String) -> String:
	if fid == "playoff:final": return "CHAMPIONSHIP FINAL"
	if fid.begins_with("playoff:semi"): return "SEMI-FINAL"
	if fid.begins_with("league:"): return "LEAGUE MATCH %d" % (int(fid.substr(7)) + 1)
	return "FRIENDLY"

func _xi(i: int) -> Array:
	if _prematch: return MatchFlow.ordered_team(Game.state, i).squad.slice(0, 11)
	return Game.state.teams[i].squad.slice(0, 11)

func _render() -> void:
	for c in _panel_holder.get_children(): c.queue_free()
	var s := Game.state
	if s.teams.size() < 2: return
	var h: Dictionary = s.teams[home]
	var a: Dictionary = s.teams[away]
	var hs := CricketRules.calculate_team_comparison(_xi(home))
	var as_ := CricketRules.calculate_team_comparison(_xi(away))
	var short := _short_handed(hs, as_, h, a)
	var pnl := PanelContainer.new()
	pnl.add_theme_stylebox_override("panel", UITheme.box(Color(0.05, 0.059, 0.081, 0.88), 22, UITheme.EDGE, 1, 20))
	var v := W.vbox(2 if _prematch else 12)
	pnl.add_child(W.margin(v, 14 if _prematch else 26))
	var heads := W.hbox(20)
	heads.add_child(_head(h, false))
	heads.add_child(W.spacer())
	heads.add_child(UITheme.label("VS", 40, UITheme.GOLD, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	heads.add_child(W.spacer())
	heads.add_child(_head(a, true))
	v.add_child(heads)
	var cols := W.hbox(0)
	cols.add_child(UITheme.label(h.abbreviation, 14, Color(h.color).lightened(0.4), UITheme.display))
	cols.add_child(W.spacer())
	cols.add_child(UITheme.label("ATTRIBUTE", 14, UITheme.MUTED, UITheme.display))
	cols.add_child(W.spacer())
	cols.add_child(UITheme.label(a.abbreviation, 14, Color(a.color).lightened(0.4), UITheme.display))
	if not _prematch: v.add_child(cols)      # the crests above already say it
	var best := ""
	var best_diff := -1
	var k := 0
	for pair in LABELS:
		var key: String = pair[0]
		var hv: int = hs[key]; var av: int = as_[key]
		if key != "overall" and absi(hv - av) > best_diff:
			best_diff = absi(hv - av); best = key
		v.add_child(_row(pair[1], hv, av, Color(h.color), Color(a.color), k))
		k += 1
	var label: String = ""
	for pair in LABELS: if pair[0] == best: label = String(pair[1]).to_lower().replace(" strength", "")
	var hb: int = hs[best]; var ab: int = as_[best]
	var summary := ("%s has the stronger %s." % [h.abbreviation, label]) if hb > ab else (("%s has the stronger %s." % [a.abbreviation, label]) if ab > hb else "The squads are evenly matched across these categories.")
	var edge := W.hbox(14)
	edge.add_child(UITheme.label("\ue170", 24, UITheme.GOLD))
	var ev := W.vbox(0)
	ev.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ev.add_child(UITheme.label("THE EDGE", 12, UITheme.GOLD, UITheme.display))
	ev.add_child(UITheme.label(summary, 24, UITheme.TEXT, UITheme.display))
	edge.add_child(ev)
	edge.add_child(W.tag("ⓘ INFORMATIVE ONLY", UITheme.MUTED, 12))
	v.add_child(edge)
	var note := W.hbox(14)
	note.add_child(UITheme.label("Scores are calculated from this match's selected squad and do not affect delivery outcomes." if short == "" else "Scores are for information. Fielding with fewer players does change the match:", 13, UITheme.MUTED))
	if short != "": note.add_child(W.tag(short, Color(1, 0.72, 0.4), 13))
	v.add_child(note)
	_panel_holder.add_child(pnl)
	pnl.modulate.a = 0.0
	pnl.create_tween().tween_property(pnl, "modulate:a", 1.0, 0.4 / FX.spd())

func _head(t: Dictionary, right: bool) -> Control:
	var h := W.hbox(14)
	var v := W.vbox(0)
	v.add_child(UITheme.label("%s · MATCH SQUAD" % String(t.participant).to_upper(), 12, UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(UITheme.label(t.name, 30, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(UITheme.label("%d PLAYERS SELECTED" % _xi(Game.state.teams.find(t)).size(), 13, UITheme.GOLD, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT))
	var cr := W.crest(t.abbreviation, Color(t.color), 56 if _prematch else 70)
	if right:
		h.add_child(v); h.add_child(cr)
	else:
		h.add_child(cr); h.add_child(v)
	return h

func _row(label: String, hv: int, av: int, hc: Color, ac: Color, k: int) -> Control:
	var v := W.vbox(0 if _prematch else 2)
	var h := W.hbox(14)
	var fs := 22 if _prematch else 30
	var hl := UITheme.label(str(hv), fs, (hc.lightened(0.4) * 1.2) if hv > av else UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	hl.custom_minimum_size.x = 60
	h.add_child(hl)
	var bar := _Duel.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = 18 if _prematch else 22
	var scale := float(maxi(1, maxi(hv, av)))
	bar.left = hv / scale; bar.right = av / scale
	bar.lc = hc; bar.rc = ac
	bar.delay = 0.15 + k * 0.08
	h.add_child(bar)
	var al := UITheme.label(str(av), fs, (ac.lightened(0.4) * 1.2) if av > hv else UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_RIGHT)
	al.custom_minimum_size.x = 60
	h.add_child(al)
	v.add_child(h)
	var sub := W.hbox(0)
	sub.add_child(UITheme.label(label, 15, UITheme.SILVER, UITheme.display))
	sub.add_child(W.spacer())
	var d := absi(hv - av)
	sub.add_child(UITheme.label("LEVEL" if d == 0 else "%d PT%s DIFFERENCE" % [d, "" if d == 1 else "S"], 13, UITheme.MUTED, UITheme.display))
	v.add_child(sub)
	return v

## Cuts the fielding (and overall) score of a side with fewer players, the way
## the match does. Returns the warning line, or "" for level sides.
func _short_handed(hs: Dictionary, as_: Dictionary, h: Dictionary, a: Dictionary) -> String:
	var xh := {squad = _xi(home)}
	var xa := {squad = _xi(away)}
	for pair in [[hs, h, xh, xa], [as_, a, xa, xh]]:
		var txt := MatchSim.short_text(pair[2], pair[3])
		if txt == "" or pair[2].squad.is_empty(): continue
		var r: Dictionary = pair[0]
		var was: int = r.fielding
		r.fielding = CricketRules.jround(was * CricketRules.short_handed(MatchSim.on_ground(pair[3]) - MatchSim.on_ground(pair[2])).field)
		r.overall = maxi(0, int(r.overall) - CricketRules.jround((was - r.fielding) * 0.15))
		return "%s · %s" % [pair[1].abbreviation, txt]
	return ""

## Two meters growing out from the centre line.
class _Duel extends Control:
	var left := 0.0
	var right := 0.0
	var lc := Color.WHITE
	var rc := Color.WHITE
	var delay := 0.0
	var _g := 0.0
	func _ready() -> void:
		create_tween().tween_property(self, "_g", 1.0, 0.8 / FX.spd()).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		var mid := size.x / 2
		var half := mid - 4
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.06), 6), Rect2(Vector2.ZERO, size))
		var lw := half * left * _g
		var rw := half * right * _g
		if lw > 1: _bar(Rect2(Vector2(mid - 2 - lw, 4), Vector2(lw, size.y - 8)), lc, true)
		if rw > 1: _bar(Rect2(Vector2(mid + 2, 4), Vector2(rw, size.y - 8)), rc, false)
		draw_rect(Rect2(Vector2(mid - 1, 0), Vector2(2, size.y)), UITheme.GOLD)
	## Team-colour bar: darker toward the centre, a bright tip at the end.
	func _bar(r: Rect2, c: Color, to_left: bool) -> void:
		draw_style_box(UITheme.box(Color(c.darkened(0.35), 0.9), 5), r)
		var tw := minf(r.size.x, 60.0)
		var tip := Rect2(Vector2(r.position.x if to_left else r.end.x - tw, r.position.y), Vector2(tw, r.size.y))
		draw_style_box(UITheme.box(c, 5), tip)
		draw_rect(Rect2(r.position, Vector2(r.size.x, 2)), Color(1, 1, 1, 0.18))
