class_name MatchUI
extends RefCounted
## Shared pieces for the match-day screens.

## Original SmartSpendingMatchBanner: each side's first-match bonus status.
static func bonus_banner(s: Dictionary) -> Control:
	var m := MatchFlow.am(s)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.058, 0.069, 0.094, 0.9), 16, UITheme.EDGE, 1))
	var h := W.hbox(22)
	p.add_child(W.margin(h, 16))
	var t := W.vbox(0)
	t.add_child(UITheme.label("✦ SEASON OPENER EDGE", 12, UITheme.GOLD, UITheme.display))
	t.add_child(UITheme.label("SMART SPENDING BONUS", 22, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	t.add_child(UITheme.label("Applies to each team's first completed match only. Never changes player ratings.", 13, UITheme.MUTED))
	t.custom_minimum_size.x = 420
	h.add_child(t)
	for idx in [int(m.home), int(m.away)]:
		var team: Dictionary = s.teams[idx]
		var r = team.get("smartSpending")
		var b: Dictionary = MatchFlow.team_bonus(s, idx)
		var active: bool = b.chemistry > 0 or b.tactical > 0
		var used: bool = r is Dictionary and r.get("firstMatchCompleted", false)
		var applied: bool = r is Dictionary and r.get("applied", false) and not used
		var title := ""
		if active: title = _labels(b.chemistry, b.tactical)
		elif used: title = "Bonus used in the first match"
		elif applied: title = "Bonus consumed at first-match kickoff"
		elif r is Dictionary and r.get("eligible", false): title = _labels(int(r.chemistry), int(r.tactical)) if (int(r.chemistry) or int(r.tactical)) else "No bonus earned"
		else: title = "No eligible reward"
		# "active" first: the original marked the bonus as applied at kickoff and
		# then showed "BONUS ALREADY USED" for the very match it applies to
		var sub := "ACTIVE THIS MATCH" if active else ("FIRST MATCH COMPLETE" if used else ("BONUS ALREADY USED" if applied else "FIRST-MATCH STATUS"))
		var box := W.hbox(10)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(W.crest(team.abbreviation, Color(team.color), 40))
		var bv := W.vbox(0)
		bv.add_child(UITheme.label(team.name, 16, UITheme.TEXT, UITheme.display))
		bv.add_child(UITheme.label(sub, 11, UITheme.GREEN if active else UITheme.MUTED, UITheme.display))
		bv.add_child(UITheme.label(title, 14, UITheme.GOLD_LIGHT if active else UITheme.SILVER))
		box.add_child(bv)
		h.add_child(box)
	return p

static func _labels(chem: int, tac: int) -> String:
	var parts := []
	if chem: parts.append("+1 Team Chemistry")
	if tac: parts.append("+1 Tactical Rating")
	return " · ".join(parts)

## "CSK  vs  MI" strip used at the top of match-prep screens.
static func versus_strip(s: Dictionary, home: int, away: int, size := 48.0) -> Control:
	var h := W.hbox(16)
	for k in 2:
		var t: Dictionary = s.teams[home if k == 0 else away]
		if k == 1:
			var vs := UITheme.label("VS", 20, UITheme.GOLD, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
			h.add_child(vs)
		h.add_child(W.crest(t.abbreviation, Color(t.color), size))
		var v := W.vbox(0)
		v.add_child(UITheme.label(t.name, 20, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600)))
		v.add_child(UITheme.label(t.participant, 12, UITheme.MUTED))
		h.add_child(v)
	return h

## Small portrait + name chip.
static func player_chip(p: Dictionary, sub := "", color := UITheme.TEXT) -> Control:
	var h := W.hbox(10)
	h.add_child(SquadView.thumb(p, 38))
	var v := W.vbox(0)
	v.add_child(UITheme.label(p.name, 16, color, UITheme.display))
	if sub != "": v.add_child(UITheme.label(sub, 12, UITheme.MUTED))
	h.add_child(v)
	return h

## A clickable selection card (portrait, name, role line, rating).
static func select_card(p: Dictionary, selected: bool, accent: Color, sub: String, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = false
	b.custom_minimum_size = Vector2(0, 76)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg := UITheme.NAVY.lerp(accent, 0.22 if selected else 0.04)
	b.add_theme_stylebox_override("normal", UITheme.box(Color(bg, 0.95), 12, (accent.lightened(0.3) * 1.2) if selected else Color(1, 1, 1, 0.1), 2 if selected else 1))
	b.add_theme_stylebox_override("hover", UITheme.box(Color(bg.lightened(0.06), 0.97), 12, accent.lightened(0.3), 2))
	b.add_theme_stylebox_override("pressed", UITheme.box(Color(bg, 0.95), 12, accent, 2))
	var h := W.hbox(12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 12; h.offset_right = -14
	var th := SquadView.thumb(p, 52)
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(th)
	var v := W.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UITheme.label(p.name, 18, UITheme.TEXT, UITheme.display))
	var sl := UITheme.label(sub, 12, UITheme.MUTED)
	sl.clip_text = true
	v.add_child(sl)
	h.add_child(v)
	var o := UITheme.label(str(p.overall), 26, UITheme.GOLD_LIGHT if selected else UITheme.SILVER, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(o)
	if selected:
		var tick := UITheme.label("✓", 22, accent.lightened(0.4) * 1.2, UITheme.display)
		tick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(tick)
	for c in h.get_children(): if c is Control: c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	b.pressed.connect(func():
		AudioManager.play("tick", 1.1)
		cb.call())
	return b
