extends ScreenBase
## The trophy room: achievements, the roll of champions and career records
## across every season played on this device.

const Gaz := preload("res://scenes/gazette.gd")
const ScoutArchives := preload("res://scenes/scout_archives.gd")
const TABS := ["ACHIEVEMENTS", "ROLL OF CHAMPIONS", "CAREER RECORDS"]

static var tab := 0
var _holder: VBoxContainer

func _build() -> void:
	set_header("MAIN MENU", "res://scenes/main_menu.tscn", "🏆  THE TROPHY ROOM", "Honours & records.", "Everything won on this device, across every season.")
	var bar := W.hbox(10)
	var seg := W.Segmented.new(TABS, tab)
	seg.picked.connect(func(i): tab = i; _show_tab())
	bar.add_child(seg)
	bar.add_child(W.spacer())
	var eds := Career.editions()
	if eds.size():
		bar.add_child(W.small_button("📰 GAZETTE ARCHIVE · %d" % eds.size(), func():
			Gaz.open_id = eds[-1].id
			Gaz.return_to = "res://scenes/trophy_room.tscn"
			Router.go("res://scenes/gazette.tscn")))
	if Career.data().scoutArchives.size():
		bar.add_child(W.small_button("🗂 SCOUT ARCHIVES · %d" % Career.data().scoutArchives.size(), func():
			ScoutArchives.return_to = "res://scenes/trophy_room.tscn"
			Router.go("res://scenes/scout_archives.tscn")))
	body.add_child(bar)
	_holder = W.vbox(12)
	_holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_holder)
	_show_tab(false)

func _show_tab(animate := true) -> void:
	for c in _holder.get_children():
		_holder.remove_child(c)
		c.queue_free()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := W.vbox(14)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	if tab == 0: _progress()
	_holder.add_child(scroll)
	match tab:
		0: _achievements(v)
		1: _champions(v)
		2: _records(v)
	if animate:
		_holder.modulate.a = 0.0
		_holder.create_tween().tween_property(_holder, "modulate:a", 1.0, 0.25)

func _progress() -> void:
	var got := Achievements.LIST.filter(func(a): return Career.has(a.id)).size()
	var h := W.hbox(16)
	h.add_child(UITheme.label("%d / %d UNLOCKED" % [got, Achievements.LIST.size()], 22, UITheme.GOLD_LIGHT, UITheme.display))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = Achievements.LIST.size()
	bar.custom_minimum_size.y = 12
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bar)
	bar.ready.connect(func(): bar.create_tween().tween_property(bar, "value", got, 0.9).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT))
	_holder.add_child(h)

func _achievements(v: VBoxContainer) -> void:
	for group in ["AUCTION", "MATCH", "TOURNAMENT", "SCOUT MODE"]:
		v.add_child(UITheme.label(group, 17, UITheme.GOLD, UITheme.display))
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 12)
		g.add_theme_constant_override("v_separation", 12)
		v.add_child(g)
		for a in Achievements.LIST:
			if a.group == group: g.add_child(_badge(a))

func _badge(a: Dictionary) -> Control:
	var on := Career.has(a.id)
	var col: Color = Achievements.TIERS[a.tier]
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(300, 112)
	p.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.NAVY.lerp(col, 0.14), 0.95) if on else Color(0.041, 0.049, 0.067, 0.75), 14, Color(col, 0.8) if on else Color(1, 1, 1, 0.08), 2 if on else 1, 8 if on else 0))
	var h := W.hbox(14)
	p.add_child(W.margin(h, 14))
	h.add_child(Career._icon(a, 60, not on))
	var t := W.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.add_child(UITheme.label(a.title, 20, UITheme.TEXT if on else UITheme.MUTED, UITheme.display))
	var d := UITheme.label(a.desc, 14, UITheme.SILVER if on else Color(UITheme.MUTED, 0.85))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	t.add_child(d)
	if on:
		var got: Dictionary = Career.data().achievements[a.id]
		if String(got.detail) != "":
			var l := UITheme.label(got.detail, 13, col)
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			t.add_child(l)
		p.tooltip_text = "Unlocked %s\n%s" % [Gaz.date_text(got.at), got.detail]
	h.add_child(t)
	return p

func _champions(v: VBoxContainer) -> void:
	var list: Array = Career.data().seasons.duplicate()
	list.reverse()
	if list.is_empty():
		v.add_child(UITheme.label("Finish a tournament and its champions are recorded here.", 20, UITheme.MUTED))
		return
	for s in list:
		var c: Dictionary = s.champion
		var p := PanelContainer.new()
		var sb := UITheme.box(Color(UITheme.NAVY.lerp(Color(c.color), 0.18), 0.95), 16, Color(UITheme.GOLD, 0.5), 1, 10)
		sb.border_width_left = 5
		p.add_theme_stylebox_override("panel", sb)
		var h := W.hbox(18)
		p.add_child(W.margin(h, 16))
		var tr := TextureRect.new()
		tr.texture = load("res://assets/backgrounds/trophy.png")
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(60, 80)
		h.add_child(tr)
		h.add_child(W.crest(c.abbreviation, Color(c.color), 60))
		var t := W.vbox(0)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(UITheme.label("%s · %s · %d TEAMS · %d OVERS%s" % [String(s.tournamentName).to_upper(), Gaz.date_text(s.at).to_upper(), int(s.teamCount), int(s.overs), " · SCOUT MODE" if s.scout else ""], 13, UITheme.GOLD, UITheme.display))
		t.add_child(UITheme.label("%s  ·  %s" % [c.name, c.participant], 28, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		t.add_child(UITheme.label("Beat %s · %s" % [s.runnerUp.name, s.comment], 15, UITheme.SILVER))
		h.add_child(t)
		var aw := W.vbox(2)
		aw.custom_minimum_size.x = 420
		for a in s.awards:
			if a.id in ["orange", "purple", "mvp"] and a.player != "":
				aw.add_child(UITheme.label("%s  ·  %s  ·  %s" % [a.label, a.player, a.value], 14, UITheme.GOLD_LIGHT))
		h.add_child(aw)
		var ed := Career.edition_for(s.tournamentId, "playoff:final")
		if ed.is_empty(): ed = Career.edition_for(s.tournamentId, "league:0")
		if not ed.is_empty():
			h.add_child(W.small_button("📰 THE FINAL", func():
				Gaz.open_id = ed.id
				Gaz.return_to = "res://scenes/trophy_room.tscn"
				Router.go("res://scenes/gazette.tscn")))
		v.add_child(p)

func _records(v: VBoxContainer) -> void:
	var all := Career.totals().values()
	if all.is_empty():
		v.add_child(UITheme.label("Career records start with your first finished match.", 20, UITheme.MUTED))
		return
	var sr := func(p): return p.runs * 100.0 / p.balls if p.balls else 0.0
	var eco := func(p): return p.conceded * 6.0 / p.ballsBowled if p.ballsBowled else INF
	var boards := [
		["Most runs", func(p): return p.runs, func(p): return p.runs > 0, func(p): return "%d" % p.runs],
		["Highest score", func(p): return p.hs, func(p): return p.hs > 0, func(p): return "%d%s" % [p.hs, "" if p.hsOut else "*"]],
		["Most wickets", func(p): return p.wickets, func(p): return p.wickets > 0, func(p): return "%d" % p.wickets],
		["Best bowling", func(p): return p.bestW * 1000 - p.bestR, func(p): return p.bestW > 0, func(p): return "%d/%d" % [p.bestW, p.bestR]],
		["Most sixes", func(p): return p.sixes, func(p): return p.sixes > 0, func(p): return "%d" % p.sixes],
		["Best strike rate (60+ balls)", sr, func(p): return p.balls >= 60, func(p): return "%.1f" % sr.call(p)],
		["Best economy (60+ balls)", func(p): return -eco.call(p), func(p): return p.ballsBowled >= 60, func(p): return "%.2f" % eco.call(p)],
		["Player of the match", func(p): return p.potm, func(p): return p.potm > 0, func(p): return "%d" % p.potm],
		["Titles", func(p): return p.titles, func(p): return p.titles > 0, func(p): return "%d" % p.titles],
	]
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 14)
	g.add_theme_constant_override("v_separation", 14)
	v.add_child(g)
	for b in boards:
		var pnl := W.panel(b[0], "", "")
		pnl[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pnl[0].size_flags_vertical = Control.SIZE_EXPAND_FILL
		pnl[0].custom_minimum_size.x = 400
		var l: Array = all.filter(b[2])
		l.sort_custom(func(x, y):
			var a: float = b[1].call(x)
			var c: float = b[1].call(y)
			return a > c if a != c else x.name < y.name)
		if l.is_empty(): pnl[1].add_child(UITheme.label("No one yet.", 15, UITheme.MUTED))
		for i in mini(5, l.size()):
			var x: Dictionary = l[i]
			var h := W.hbox(10)
			var n := UITheme.label("%d" % (i + 1), 16, UITheme.GOLD, UITheme.display)
			n.custom_minimum_size.x = 20
			h.add_child(n)
			var pl := PlayerDB.by_name(x.name)
			if not pl.is_empty(): h.add_child(SquadView.thumb(pl, 34))
			var nm := UITheme.label(x.name, 17, UITheme.TEXT)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			h.add_child(nm)
			h.add_child(UITheme.label(b[3].call(x), 20, UITheme.GOLD_LIGHT, UITheme.display))
			var row := PanelContainer.new()
			row.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			row.add_child(h)
			if not pl.is_empty():
				row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				for c in row.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.gui_input.connect(func(ev):
					if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
						AudioManager.play("ui_click")
						CardInspector.open(self, pl))
			pnl[1].add_child(row)
		g.add_child(pnl[0])
