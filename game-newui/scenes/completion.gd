extends ScreenBase
## Auction summary (original 'completion' screen + SmartSpendingReport).

func _build() -> void:
	var s := Game.state
	s.screen = "completion"
	var size := int(s.config.squadSize)
	var full: bool = s.teams.all(func(t): return CricketRules.is_squad_complete(t.squad.size(), size))
	set_header("BACK TO THE AUCTION FLOOR", "res://scenes/auction.tscn", "🏆  AUCTION SUMMARY", "SQUADS COMPLETE" if full else "AUCTION POOL EXHAUSTED",
		"Every participating team reached its configured squad size." if full else "AUCTION POOL EXHAUSTED — SOME SQUADS ARE INCOMPLETE.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var v := W.vbox(18)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	if not s.config.scoutMode: v.add_child(_smart_report(s, size))
	else:
		var note := W.panel("Secret objectives remain in play", "Scout Mode replaces the Smart Spending bonus. Card outcomes are declassified after the final.", "", Color("3ee6c1"))
		v.add_child(note[0])
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	v.add_child(grid)
	for t in s.teams: grid.add_child(_team_card(t, size, s.unsold.size()))
	var foot := W.hbox(16)
	if s.pool.size() > 0:
		foot.add_child(UITheme.label("%d unauctioned players remain in the pool." % s.pool.size(), 17, UITheme.SILVER))
	foot.add_child(W.spacer())
	foot.add_child(W.small_button("REVIEW SQUADS", func(): Router.go("res://scenes/squads.tscn")))
	foot.add_child(W.small_button("COMPARE TEAMS", func(): Router.go("res://scenes/comparison.tscn")))
	var go := FancyButton.make("GO TO FIXTURES  →", true, 300)
	go.pressed.connect(func(): Router.go("res://scenes/fixtures.tscn"))
	foot.add_child(go)
	v.add_child(foot)
	Career.record_auction(s)
	AudioManager.play("fanfare", 1.0, -4.0)
	_celebrate.call_deferred()

func _celebrate() -> void:
	await get_tree().create_timer(0.5).timeout
	if not is_inside_tree(): return
	var cols: Array = Game.state.teams.map(func(t): return Color(t.color).lightened(0.25))
	cols.append(UITheme.GOLD_LIGHT)
	FX.confetti(stage, cols, 160)

## SMART SPENDING REPORT (original component, same reward labels).
func _smart_report(s: Dictionary, size: int) -> Control:
	var pnl := W.panel("SMART SPENDING REPORT", "Efficient purse management earns a subtle edge in each team's first match only.", "✦")
	var v: VBoxContainer = pnl[1]
	v.add_child(UITheme.label("POST-AUCTION FINANCIAL REVIEW", 13, UITheme.GOLD, UITheme.display))
	var row := W.hbox(14)
	row.set_meta("stagger", true)
	v.add_child(row)
	var k := 0
	for t in s.teams:
		var b: Dictionary = t.get("smartSpending", {})
		var col := Color(t.color)
		var reward := _reward_label(t, b, size)
		var has: bool = b.get("eligible", false) and (int(b.get("chemistry", 0)) > 0 or int(b.get("tactical", 0)) > 0)
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sb := UITheme.box(Color(UITheme.NAVY.lerp(col, 0.16 if has else 0.08), 0.95), 14, (UITheme.GOLD * 1.2) if has else Color(col, 0.45), 2 if has else 1, 14 if has else 0)
		p.add_theme_stylebox_override("panel", sb)
		var c := W.vbox(6)
		p.add_child(W.margin(c, 14))
		var h := W.hbox(8)
		h.add_child(W.crest(t.abbreviation, col, 34))
		var nv := W.vbox(-2)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var nm := UITheme.label(t.name, 15, UITheme.TEXT, UITheme.display)
		nm.clip_text = true
		nv.add_child(nm)
		var complete := CricketRules.is_squad_complete(t.squad.size(), size)
		nv.add_child(UITheme.label("%s · %d/%d" % ["SQUAD COMPLETE" if complete else "SQUAD INCOMPLETE", t.squad.size(), size], 11, UITheme.GREEN if complete else UITheme.MUTED, UITheme.display))
		h.add_child(nv)
		if has: h.add_child(UITheme.label("🏆", 22, UITheme.GOLD))
		c.add_child(h)
		var pct = b.get("remainingPursePercent")
		for pair in [["Original purse", CricketRules.format_currency(b.get("originalPurse", 0))], ["Total spent", CricketRules.format_currency(b.get("totalSpent", 0))],
				["Remaining purse", CricketRules.format_currency(b.get("remainingPurse", 0))], ["Remaining", "—" if pct == null else "%.1f%%" % pct]]:
			var r := W.hbox(4)
			r.add_child(UITheme.label(pair[0], 13, UITheme.MUTED))
			r.add_child(W.spacer())
			r.add_child(UITheme.label(pair[1], 15, UITheme.TEXT, UITheme.display))
			c.add_child(r)
		var meter := _PctBar.new()
		meter.custom_minimum_size.y = 8
		meter.target = 0.0 if pct == null else clampf(pct / 100.0, 0, 1)
		meter.color = UITheme.GOLD if has else col.lightened(0.2)
		meter.delay = 0.4 + k * 0.12
		c.add_child(meter)
		c.add_child(UITheme.label("SMART SPENDING BONUS", 11, UITheme.MUTED, UITheme.display))
		var rl := UITheme.label(reward, 15, UITheme.GOLD_LIGHT if has else UITheme.SILVER, UITheme.display)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD
		c.add_child(rl)
		if has: c.add_child(UITheme.label("UNLOCKED · FIRST MATCH ONLY", 11, UITheme.GREEN, UITheme.display))
		if b.get("automaticallyAssignedPlayers", false):
			c.add_child(UITheme.label("Automatic player assignments make this team ineligible.", 12, UITheme.RED))
		row.add_child(p)
		k += 1
	return pnl[0]

static func _reward_label(t: Dictionary, b: Dictionary, size: int) -> String:
	if not b.get("eligible", false):
		if not CricketRules.is_squad_complete(t.squad.size(), size): return "No bonus · squad incomplete"
		if b.get("validAuctionTransactions", true) == false: return "No bonus · auction records incomplete"
		return "No bonus · eligibility checks not met"
	var ch := int(b.get("chemistry", 0)); var ta := int(b.get("tactical", 0))
	if ch and ta: return "+1 Team Chemistry · +1 Tactical Rating"
	if ch: return "+1 Team Chemistry"
	if ta: return "+1 Tactical Rating"
	return "No bonus · below 5% remaining"

func _team_card(t: Dictionary, size: int, unsold: int) -> Control:
	var col := Color(t.color)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UITheme.box(Color(0.057, 0.067, 0.092, 0.9), 16, Color(col, 0.5), 1, 12)
	sb.border_width_top = 4
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(10)
	p.add_child(W.margin(v, 18))
	var h := W.hbox(12)
	h.add_child(W.crest(t.abbreviation, col, 52))
	var nv := W.vbox(0)
	nv.add_child(UITheme.label(t.name, 22, UITheme.TEXT, UITheme.display))
	nv.add_child(UITheme.label("%d/%d PLAYERS · %s LEFT" % [t.squad.size(), size, CricketRules.format_currency(t.budget)], 13, UITheme.GOLD, UITheme.display))
	h.add_child(nv)
	v.add_child(h)
	for pair in [["Remaining squad slots", str(maxi(0, size - t.squad.size()))], ["Unsold players", str(unsold)]]:
		var r := W.hbox(4)
		r.add_child(UITheme.label(pair[0], 15, UITheme.MUTED))
		r.add_child(W.spacer())
		r.add_child(UITheme.label(pair[1], 18, UITheme.TEXT, UITheme.display))
		v.add_child(r)
	var faces := HFlowContainer.new()
	faces.add_theme_constant_override("h_separation", 6)
	faces.add_theme_constant_override("v_separation", 6)
	for pl in t.squad:
		var th := SquadView.thumb(pl, 46)
		th.tooltip_text = "%s · %s · %d" % [pl.name, pl.role, pl.overall]
		th.mouse_filter = Control.MOUSE_FILTER_PASS
		faces.add_child(th)
	v.add_child(faces)
	return p

class _PctBar extends Control:
	var target := 0.0
	var color := Color.WHITE
	var delay := 0.0
	var _v := 0.0
	func _ready() -> void:
		create_tween().tween_property(self, "_v", target, 1.0 / FX.spd()).set_delay(delay).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.08), 4), Rect2(Vector2.ZERO, size))
		if _v > 0.003: draw_style_box(UITheme.box(color * 1.2, 4), Rect2(Vector2.ZERO, Vector2(size.x * _v, size.y)))
