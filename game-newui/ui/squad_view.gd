class_name SquadView
extends RefCounted
## Squad card used by the auction's Team squads tab, the Squad Room and the
## auction summary (original squad-card markup in page.tsx).

const ROLE_TAGS := {"Batter": "BAT", "Wicketkeeper": "WK", "All-rounder": "AR", "Bowler": "BWL"}

## Round player thumbnail (portrait, or initials when there is no photo).
static func thumb(p: Dictionary, size := 42.0) -> Control:
	var holder := Panel.new()
	holder.custom_minimum_size = Vector2(size, size)
	holder.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var rar := UITheme.rarity(p)
	holder.add_theme_stylebox_override("panel", UITheme.box(Color(rar.b, 0.9), int(size / 2), rar.a, 2))
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tex := PlayerDB.portrait(p.name)
	if tex:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		var ts := tex.get_size()
		t.size = ts * maxf(size / ts.x, size / ts.y)
		t.position = Vector2((size - t.size.x) / 2, (size - t.size.y) * 0.08)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(t)
	else:
		var l := UITheme.label(PlayerDB.initials(p.name), int(size * 0.36), rar.a, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(size, size)
		holder.add_child(l)
	return holder

## What a squad still needs: {text, level = "ok" | "need" | "bad"}. "bad" means
## it can no longer fill every role, or is nearly full without a bowler.
static func gaps(team: Dictionary, size: int, req: Dictionary) -> Dictionary:
	var sq: Array = team.squad
	var left := maxi(0, size - sq.size())
	var miss := []
	var total := 0
	for r in CricketRules.ROLES:
		var n := int(req.get(r, 0)) - AuctionEngine.role_count(team, r)
		if n <= 0: continue
		total += n
		miss.append("%d %s" % [n, ROLE_TAGS[r]])
	var bowlers := sq.filter(MatchFlow.is_bowling_option).size()
	var late := sq.size() >= 2 and left <= ceili(size * 0.4)
	if late and bowlers == 0: return {text = "NO BOWLERS", level = "bad"}
	if late and AuctionEngine.role_count(team, "Wicketkeeper") == 0 and int(req.get("Wicketkeeper", 0)) > 0: return {text = "NO KEEPER", level = "bad"}
	if total > left and sq.size() > 0: return {text = "SHORT OF " + " · ".join(miss), level = "bad"}
	if total > 0: return {text = "NEEDS " + " · ".join(miss), level = "need"}
	return {text = "ROLES FILLED" if left > 0 else "SQUAD READY", level = "ok"}

static func gap_color(level: String) -> Color:
	return {"bad": Color(1.0, 0.45, 0.42), "need": Color(1, 0.78, 0.4)}.get(level, UITheme.GREEN)

static func role_chips(team: Dictionary, req: Dictionary) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	for r in CricketRules.ROLES:
		var have := AuctionEngine.role_count(team, r)
		var need := int(req.get(r, 0))
		var met := have >= need
		row.add_child(W.tag("%s %d/%d" % [ROLE_TAGS[r], have, need], UITheme.GREEN if met else UITheme.MUTED, 12))
	return row

static func extended_chips(team: Dictionary) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var sq: Array = team.squad
	var avg := 0
	if sq.size():
		var tot := 0
		for p in sq: tot += int(p.overall)
		avg = CricketRules.jround(float(tot) / sq.size())
	var fast := sq.filter(func(p): return p.role == "Bowler" and not CricketRules.is_spin_style(p.bowl)).size()
	var spin := sq.filter(func(p): return p.role == "Bowler" and CricketRules.is_spin_style(p.bowl)).size()
	var opts := sq.filter(func(p): return p.role == "Bowler" or p.role == "All-rounder").size()
	for t in ["AVG %d" % avg, "BAT %d" % AuctionEngine.role_count(team, "Batter"), "WK %d" % AuctionEngine.role_count(team, "Wicketkeeper"),
			"AR %d" % AuctionEngine.role_count(team, "All-rounder"), "FAST %d" % fast, "SPIN %d" % spin, "BOWL OPTIONS %d" % opts]:
		row.add_child(W.tag(t, UITheme.SILVER, 11))
	return row

## final_badge: READY / n of size badge (Squad Room); otherwise n/size.
static func card(team: Dictionary, size: int, req: Dictionary, extended := true, final_badge := false, max_rows := 0) -> PanelContainer:
	var col := Color(team.color)
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := UITheme.box(Color(0.057, 0.068, 0.093, 0.9), 16, Color(col, 0.55), 1, 12)
	sb.border_width_top = 4
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(10)
	p.add_child(W.margin(v, 16))
	var head := W.hbox(12)
	head.add_child(W.crest(team.abbreviation, col, 50))
	var names := W.vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UITheme.label(team.name, 20, UITheme.TEXT, UITheme.display)
	n.clip_text = true
	names.add_child(n)
	names.add_child(UITheme.label("%s · %s REMAINING" % [String(team.participant).to_upper(), CricketRules.format_currency(team.budget)], 12, UITheme.GOLD, UITheme.display))
	head.add_child(names)
	var count: int = team.squad.size()
	var complete := count >= size and CricketRules.ROLES.all(func(r): return AuctionEngine.role_count(team, r) >= int(req.get(r, 0)))
	if final_badge:
		head.add_child(W.tag("READY" if complete else "%d/%d" % [count, size], UITheme.GREEN if complete else UITheme.GOLD, 15))
	else:
		head.add_child(UITheme.label("%d/%d" % [count, size], 24, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	v.add_child(head)
	v.add_child(role_chips(team, req))
	if extended: v.add_child(extended_chips(team))
	v.add_child(W.divider())
	var gap := gaps(team, size, req)
	var gl := UITheme.label(("\ue197 " if gap.level == "bad" else ("✓ " if gap.level == "ok" else "")) + gap.text, 18, gap_color(gap.level), UITheme.display)
	v.add_child(gl)
	var list := W.vbox(6)
	v.add_child(list)
	if team.squad.is_empty():
		list.add_child(UITheme.label("No players signed yet.", 15, UITheme.MUTED))
	if max_rows == 0:
		# cards in batting-to-bowling order
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		for r in CricketRules.ROLES:
			for pl in team.squad:
				if pl.role == r: flow.add_child(player_tile(pl, Vector2(98, 132)))
		list.add_child(flow)
		return p
	var shown := 0
	for pl in team.squad:
		if max_rows > 0 and shown >= max_rows:
			list.add_child(UITheme.label("+ %d more" % (team.squad.size() - shown), 13, UITheme.MUTED, UITheme.display))
			break
		list.add_child(player_row(pl))
		shown += 1
	return p

## Player as a small card: picture, rating, role stripe and surname.
static func player_tile(pl: Dictionary, size := Vector2(104, 138), click := true) -> Control:
	var rar := UITheme.rarity(pl)
	var role: Color = UITheme.ROLE_COLORS.get(pl.role, UITheme.SILVER)
	var p := Panel.new()
	p.custom_minimum_size = size
	p.add_theme_stylebox_override("panel", UITheme.box(UITheme.NAVY.lerp(rar.b, 0.6), 5))
	p.tooltip_text = "%s · %s · OVR %d" % [pl.name, pl.role, int(pl.overall)]
	var tex := PlayerDB.portrait(pl.name)
	if tex == null:
		var ini := UITheme.label(PlayerDB.initials(pl.name), int(size.x * 0.38), Color(rar.a, 0.9), UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
		ini.size = Vector2(size.x, size.y * 0.72)
		ini.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ini.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(ini)
	var big := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	var over := Control.new()
	over.size = size
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var last := String(pl.name).split(" ")[-1].to_upper()
	over.draw.connect(func():
		var bar := 34.0
		if tex:      # drawn cropped (clipping nodes are slow on built-in GPUs)
			var dst := Rect2(1, 1, size.x - 2, size.y - bar - 2)
			var ts := tex.get_size()
			var sc := maxf(dst.size.x / ts.x, dst.size.y / ts.y)
			var src := dst.size / sc
			over.draw_texture_rect_region(tex, dst, Rect2(Vector2((ts.x - src.x) / 2, (ts.y - src.y) * 0.12), src))
		over.draw_rect(Rect2(0, size.y - bar - 4, size.x, bar + 4), Color(0.026, 0.031, 0.042, 0.9))
		over.draw_rect(Rect2(0, size.y - bar - 4, size.x, 4), role)
		var fs := 18
		while fs > 12 and UITheme.display.get_string_size(last, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8: fs -= 1
		over.draw_string(UITheme.display, Vector2(0, size.y - 10), last, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color.WHITE)
		over.draw_style_box(UITheme.box(Color(0.026, 0.031, 0.042, 0.88), 7), Rect2(4, 4, 40, 32))
		over.draw_string(big, Vector2(4, 29), str(int(pl.overall)), HORIZONTAL_ALIGNMENT_CENTER, 40, 23, rar.a)
		over.draw_style_box(UITheme.box(Color(0, 0, 0, 0), 5, Color(rar.a, 0.8), 2), Rect2(Vector2.ZERO, size)))
	p.add_child(over)
	if click:
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.mouse_entered.connect(func(): p.modulate = Color(1.15, 1.15, 1.15))
		p.mouse_exited.connect(func(): p.modulate = Color.WHITE)
		p.gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				AudioManager.play("ui_click")
				CardInspector.open(p.get_tree().current_scene, pl))
	return p

static func player_row(pl: Dictionary) -> Control:
	var row := PanelContainer.new()
	var normal := UITheme.box(Color(1, 1, 1, 0.03), 10)
	row.add_theme_stylebox_override("panel", normal)
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.tooltip_text = "Open the player card"
	var h := W.hbox(10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(W.margin(h, 6))
	h.add_child(thumb(pl, 38))
	var t := W.vbox(-2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := UITheme.label(pl.name, 16, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 600))
	nm.clip_text = true
	t.add_child(nm)
	t.add_child(UITheme.label(pl.role, 12, UITheme.ROLE_COLORS.get(pl.role, UITheme.MUTED), UITheme.display))
	h.add_child(t)
	var o := UITheme.label(str(pl.overall), 22, UITheme.rarity(pl).a, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	o.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(o)
	for c in h.get_children(): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.mouse_entered.connect(func(): row.add_theme_stylebox_override("panel", UITheme.box(Color(1, 0.85, 0.4, 0.08), 10, UITheme.EDGE, 1)))
	row.mouse_exited.connect(func(): row.add_theme_stylebox_override("panel", normal))
	row.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play("ui_click")
			CardInspector.open(row.get_tree().current_scene, pl))
	return row
