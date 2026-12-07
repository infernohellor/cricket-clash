class_name CardInspector
extends Control
## Full player profile overlay: frosted background, big card, radar chart,
## every match attribute with animated bars, strengths and weaknesses, this
## season, the career so far and past auctions. Click anywhere / Esc to close.

signal closed

var player: Dictionary
var _content: Control
var _dim: ColorRect

static func open(parent: Control, p: Dictionary) -> CardInspector:
	var ci := CardInspector.new()
	ci.player = p
	parent.add_child(ci)
	return ci

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 40
	_dim = FX.frosted(self)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	FX.set_frost(_dim, 0.0)
	create_tween().tween_method(func(v): FX.set_frost(_dim, v), 0.0, 1.0, 0.3 / FX.spd())
	AudioManager.play("whoosh", 0.9, -4.0)
	var rar := UITheme.rarity(player)
	_content = Control.new()
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	var center := get_viewport_rect().size / 2
	# --- big card on the left
	var holder := Control.new()
	holder.position = Vector2(center.x - 790, center.y - 330)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(holder)
	var card := PlayerCard.create(player)
	card.interactive = false
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.scale = Vector2(1.36, 1.36)
	holder.add_child(card)
	card.reveal(0.0, Vector2(-300, 0))
	# --- details column
	var col := VBoxContainer.new()
	col.position = Vector2(center.x - 310, center.y - 470)
	col.custom_minimum_size = Vector2(1060, 0)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(col)
	var tag := UITheme.label("%s  ·  %s  ·  %s" % [rar.name, player.role.to_upper(), player.get("nationality", "India").to_upper()], 18, rar.a, UITheme.display)
	col.add_child(tag)
	var name_l := UITheme.label(player.name.to_upper(), 76, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	col.add_child(name_l)
	col.add_child(UITheme.label("%s batter  ·  %s  ·  Base price %s" % [player.style, player.bowl, CricketRules.format_currency(player.price)], 18, UITheme.MUTED))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 40)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	var radar := RadarChart.new().setup(player, rar.a)
	row.add_child(radar)
	radar.play(0.35)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 7)
	row.add_child(grid)
	var attrs := [["Timing", "timing"], ["Power", "power"], ["Technique", "technique"], ["Shot selection", "shotSelection"],
		["vs Pace", "againstPace"], ["vs Spin", "againstSpin"], ["Running", "runningBetweenWickets"], ["Pressure", "pressureHandling"],
		["Accuracy", "accuracy"], ["Pace", "pace"], ["Swing", "swing"], ["Spin", "spin"], ["Variation", "variation"], ["Death bowling", "deathBowling"],
		["Catching", "catching"], ["Keeping", "wicketkeeping"]]
	for i in attrs.size():
		grid.add_child(_attr_row(attrs[i][0], int(player.get(attrs[i][1], 0)), 0.3 + i * 0.03))
	col.add_child(_traits())
	col.add_child(_record())
	var hint := UITheme.label("CLICK ANYWHERE OR PRESS ESC TO CLOSE", 14, Color(UITheme.MUTED, 0.8), UITheme.display)
	col.add_child(hint)
	for i in col.get_child_count():
		var c: Control = col.get_child(i)
		c.modulate.a = 0
		c.create_tween().tween_property(c, "modulate:a", 1.0, 0.35 / FX.spd()).set_delay((0.1 + i * 0.07) / FX.spd())

const BAT_TRAITS := [["Timing", "timing"], ["Power", "power"], ["Technique", "technique"], ["Shot selection", "shotSelection"], ["vs Pace", "againstPace"], ["vs Spin", "againstSpin"], ["Running", "runningBetweenWickets"], ["Pressure", "pressureHandling"]]
const BOWL_TRAITS := [["Accuracy", "accuracy"], ["Variation", "variation"], ["Control", "control"], ["Death bowling", "deathBowling"], ["Pressure", "pressureHandling"]]
const PACE_TRAITS := [["Pace", "pace"], ["Swing", "swing"], ["Seam", "seam"]]

## The attributes that matter for this player's job, best first.
static func job_traits(p: Dictionary) -> Array:
	var l := []
	if p.role != "Bowler": l += BAT_TRAITS
	if p.role == "Bowler" or p.role == "All-rounder":
		l += BOWL_TRAITS + ([["Spin", "spin"]] if CricketRules.is_spin_style(String(p.get("bowl", ""))) else PACE_TRAITS)
	if p.role == "Wicketkeeper": l += [["Keeping", "wicketkeeping"], ["Reflexes", "reflexes"]]
	l += [["Catching", "catching"]]
	var seen := {}
	var out := []
	for t in l:
		if seen.has(t[0]) or not p.has(t[1]): continue
		seen[t[0]] = true
		out.append([t[0], int(p[t[1]])])
	out.sort_custom(func(a, b): return a[1] > b[1] if a[1] != b[1] else a[0] < b[0])
	return out

func _traits() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := job_traits(player)
	h.add_child(UITheme.label("STRENGTHS", 13, UITheme.GREEN, UITheme.display))
	for t in l.slice(0, 3): h.add_child(W.tag("%s %d" % [t[0], t[1]], UITheme.GREEN, 13))
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	h.add_child(gap)
	h.add_child(UITheme.label("WEAKNESSES", 13, UITheme.RED, UITheme.display))
	var weak := l.filter(func(t): return t[1] < 78).slice(-2)
	weak.reverse()
	if weak.is_empty(): h.add_child(UITheme.label("None for the role", 14, UITheme.MUTED))
	for t in weak: h.add_child(W.tag("%s %d" % [t[0], t[1]], UITheme.RED, 13))
	return h

func _record() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := Game.state
	var season := []
	for st in s.playerStats:
		if st.name != player.name: continue
		season = [["Runs", "%d off %d" % [int(st.runs), int(st.balls)]], ["Wickets", str(int(st.wickets))],
			["Economy", "%.2f" % (st.conceded / float(st.overs)) if float(st.overs) > 0 else "—"], ["Player of the match", str(int(st.awards))]]
	var t := SeasonAwards.team_of(s, player.name)
	h.add_child(_box("THIS SEASON" + (" · " + String(t.abbreviation) if not t.is_empty() else ""), season, "No matches played this season."))
	var c: Dictionary = Career.totals().get(player.name, {})
	var career := []
	if not c.is_empty():
		career = [["Matches", "%d · %d title%s" % [c.matches, c.titles, "" if c.titles == 1 else "s"]],
			["Runs", "%d · best %s" % [c.runs, "%d%s" % [c.hs, "" if c.hsOut else "*"] if c.hs >= 0 else "—"]],
			["Average / SR", "%s / %s" % ["%.1f" % (c.runs / float(c.outs)) if c.outs else "—", "%.1f" % (c.runs * 100.0 / c.balls) if c.balls else "—"]],
			["Wickets", "%d · best %s" % [c.wickets, "%d/%d" % [c.bestW, c.bestR] if c.bestW >= 0 else "—"]]]
	h.add_child(_box("CAREER", career, "No career matches yet."))
	var sales := []
	for r in s.auctionRecords:
		if r.playerName == player.name and r.status == "SOLD" and not Career.data().auctions.any(func(a): return a.tournamentId == s.tournamentId):
			sales.append([String(r.winningTeam), CricketRules.format_currency(int(r.finalPrice))])
	for x in Career.sales_of(player.name): sales.append([x.team, CricketRules.format_currency(x.price)])
	h.add_child(_box("AUCTION HISTORY" + (" · %d SALES" % sales.size() if sales.size() > 4 else ""), sales.slice(0, 4), "Not sold in an auction yet. Base price %s." % CricketRules.format_currency(player.price)))
	return h

func _box(title: String, rows: Array, empty: String) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(345, 150)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.042, 0.05, 0.068, 0.75), 12, Color(UITheme.GOLD, 0.3), 1))
	var v := W.vbox(2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := W.margin(v, 12)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(m)
	v.add_child(UITheme.label(title, 13, UITheme.GOLD, UITheme.display))
	if rows.is_empty():
		var l := UITheme.label(empty, 14, UITheme.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		v.add_child(l)
	for r in rows:
		var h := W.hbox(8)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var a := UITheme.label(r[0], 14, UITheme.SILVER)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a.clip_text = true
		h.add_child(a)
		h.add_child(UITheme.label(r[1], 15, UITheme.TEXT, UITheme.display))
		v.add_child(h)
	return p

func _attr_row(label: String, value: int, delay: float) -> Control:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(300, 22)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UITheme.label(label.to_upper(), 13, UITheme.MUTED, UITheme.display)
	l.custom_minimum_size.x = 120
	h.add_child(l)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(130, 8)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = 100
	var col := UITheme.GREEN if value >= 85 else (UITheme.AMBER if value >= 65 else (Color("ff7a45") if value >= 45 else Color(UITheme.MUTED, 0.6)))
	bar.add_theme_stylebox_override("fill", UITheme.box(col, 4))
	h.add_child(bar)
	bar.create_tween().tween_property(bar, "value", value, 0.7 / FX.spd()).set_delay(delay / FX.spd()).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	var v := UITheme.label(str(value), 15, UITheme.TEXT, UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT)
	v.custom_minimum_size.x = 34
	h.add_child(v)
	return h

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed: close()

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()      # do not also leave the screen
		close()

func close() -> void:
	if is_queued_for_deletion() or get_meta("closing", false): return
	set_meta("closing", true)
	AudioManager.play("ui_back")
	var t := create_tween().set_parallel()
	t.tween_property(_content, "modulate:a", 0.0, 0.2)
	t.tween_method(func(v): FX.set_frost(_dim, v), 1.0, 0.0, 0.25)
	await t.finished
	closed.emit()
	queue_free()
