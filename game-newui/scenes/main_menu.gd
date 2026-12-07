extends Control
## Cinematic main menu (original components/home-screen.tsx, upgraded).
## First visit: floodlights strike on, title slams in. Later visits: quick entrance.

static var _seen_intro := false

var backdrop: Backdrop
var _stage: Control
var _gold: ShaderMaterial
var _plat: ShaderMaterial
var _title_letters: Array[Label] = []
var _hero: VBoxContainer
var _rail: VBoxContainer
var _cards: HBoxContainer
var _footer: Array[Control] = []
var _intro_running := false
var _sheen_t := 0.0
var _star_portrait: TextureRect
var _star_name: Label
var _star_ovr: Label
var _star_role: Label
var _menu: VBoxContainer
var _star_idx := 0
var _stars: Array = []

func _ready() -> void:
	# a player in someone else's online game keeps that game's place
	if MatchNet.mode() != "client": Game.state.screen = "home"
	backdrop = Backdrop.create("res://assets/backgrounds/stadium-hero.png", 0.38)
	add_child(backdrop)
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_gold = ShaderMaterial.new()
	_gold.shader = load("res://shaders/gold_text.gdshader")
	# CLASH in crimson metal, CRICKET in platinum
	_gold.set_shader_parameter("top_color", Vector4(1.0, 0.5, 0.54, 1))
	_gold.set_shader_parameter("mid_color", Vector4(0.84, 0.13, 0.2, 1))
	_gold.set_shader_parameter("low_color", Vector4(0.42, 0.04, 0.09, 1))
	_gold.set_shader_parameter("line_color", Vector4(1.0, 0.55, 0.6, 1))
	_gold.set_shader_parameter("sheen_color", Vector4(1.0, 0.9, 0.92, 1))
	_plat = ShaderMaterial.new()
	_plat.shader = _gold.shader
	_plat.set_shader_parameter("top_color", Vector4(1.0, 1.0, 1.0, 1))
	_plat.set_shader_parameter("mid_color", Vector4(0.88, 0.9, 0.95, 1))
	_plat.set_shader_parameter("low_color", Vector4(0.56, 0.6, 0.68, 1))
	_plat.set_shader_parameter("line_color", Vector4(1, 1, 1, 1))
	_plat.set_shader_parameter("sheen_color", Vector4(0.9, 0.92, 1.0, 1))
	_plat.set_shader_parameter("glow", 1.0)
	_build_hero()
	_build_rail()
	_build_cards()
	_build_footer()
	_stars = PlayerDB.all().filter(func(p): return p.f1 and PlayerDB.portrait(p.name) != null)
	_stars.shuffle()
	_cycle_star()
	if _seen_intro: _quick_entrance()
	else: _cinematic_intro()
	if MatchNet.mode() == "client": _online_guard.call_deferred()

## A player in someone else's online game can't start their own season from
## here (it would mix the two games): go back to the game or leave it.
func _online_guard() -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 80
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cc)
	var pnl := W.panel("You're in an online game")
	pnl[0].custom_minimum_size.x = 720
	pnl[0].add_theme_stylebox_override("panel", UITheme.box(Color(0.066, 0.078, 0.106, 0.99), 18, Color(UITheme.GOLD, 0.5), 1, 24))
	cc.add_child(pnl[0])
	var l := UITheme.label("Room %s · hosted by %s. Leave the game to play your own seasons on this laptop." % [Net.code, Net.lobby.get("hostName", "")], 17, UITheme.SILVER)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pnl[1].add_child(l)
	var h := W.hbox(14)
	h.add_child(W.small_button("BACK TO THE GAME", func():
		var sc := String(Game.state.get("screen", ""))
		var path := MatchNet.HUB
		if sc == "auction": path = "res://scenes/auction.tscn"
		elif Router.SCREENS.get(sc, "") in MatchNet.FLOW and Game.state.get("activeMatch") is Dictionary: path = Router.SCREENS[sc]
		Router.go(path), true))
	h.add_child(W.small_button("LEAVE GAME", func():
		Net.leave()
		Router.go("res://scenes/main_menu.tscn")))
	pnl[1].add_child(h)
	add_child(layer)
	FX.pop(pnl[0], 0.9, 0.3)

# ------------------------------------------------------------------ layout
func _build_hero() -> void:
	# Obsidian shade behind the left column keeps the menu readable over the stadium.
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	var shade_col := Color("120508")
	g.gradient.set_color(0, Color(shade_col, 0.9))
	g.gradient.add_point(0.55, Color(shade_col, 0.55))
	g.gradient.set_color(g.gradient.get_point_count() - 1, Color(shade_col, 0.0))
	g.fill_to = Vector2(1, 0)
	shade.texture = g
	shade.position = Vector2.ZERO
	shade.size = Vector2(1150, 1080)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(shade)
	_hero = W.vbox(0)
	_hero.position = Vector2(110, 92)
	_hero.custom_minimum_size.x = 900
	_stage.add_child(_hero)
	var eyebrow := W.hbox(14)
	var bar := ColorRect.new()
	bar.color = UITheme.GOLD
	bar.custom_minimum_size = Vector2(40, 4)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eyebrow.add_child(bar)
	eyebrow.add_child(UITheme.label("THE ULTIMATE AUCTION EXPERIENCE", 20, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 4)))
	_hero.add_child(eyebrow)
	var font := UITheme.heading(700)
	for word in ["CRICKET", "CLASH"]:
		_hero.add_child(_title_row(word, font))
	var tag := W.hbox(18)
	tag.add_child(UITheme.label("BUILD.  BID.  PLAY.", 30, UITheme.TEXT, UITheme.spaced(font, 2)))
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.25)
	sep.custom_minimum_size = Vector2(1, 26)
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag.add_child(sep)
	tag.add_child(UITheme.label("Pick your squad. Own the auction. Rule the cricketing world.", 18, Color(UITheme.TEXT, 0.7)))
	_hero.add_child(tag)
	var gap := Control.new(); gap.custom_minimum_size.y = 34
	_hero.add_child(gap)
	_menu = W.vbox(0)
	_hero.add_child(_menu)
	var items := []
	if _can_continue():
		items.append(["CONTINUE SEASON", _continue_hint(), _continue])
	items.append(["NEW SEASON", "Teams, purse, overs and pool", func(): Game.prepare_new_season(["real"]); Router.go("res://scenes/setup.tscn")])
	items.append(["QUICK PLAY", "Your last settings · straight to the teams", _quick_play])
	items.append(["PLAYER COLLECTION", "%d players · filter, sort, compare" % PlayerDB.all().size(), func():
		load("res://scenes/collection.gd").return_to = "res://scenes/main_menu.tscn"
		Router.go("res://scenes/collection.tscn")])
	items.append(["MULTIPLAYER", ("In room %s" % Net.code) if Net.online() else ("Resume your online game · or host / join" if not Net.saved_online_game().is_empty() else "Host or join · one laptop each"), func(): Router.go("res://scenes/lobby.tscn" if Net.online() else "res://scenes/online.tscn")])
	items.append(["SETTINGS", "Sound, graphics, speed", func(): Router.go("res://scenes/settings.tscn")])
	for i in items.size():
		var m := MenuItem.make("%02d" % (i + 1), items[i][0], items[i][1], i == 0)
		m.pressed.connect(items[i][2])
		_menu.add_child(m)
	var gap2 := Control.new(); gap2.custom_minimum_size.y = 18
	_hero.add_child(gap2)
	var links := W.hbox(10)
	_hero.add_child(links)
	var extra := [["HOW TO PLAY", _how_to_play], ["TROPHY ROOM", func(): Router.go("res://scenes/trophy_room.tscn")]]
	if not OS.has_feature("web"): extra.append(["QUIT", func(): get_tree().quit()])
	for e in extra:
		var b := Button.new()
		b.text = e[0]
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_override("font", UITheme.spaced(UITheme.heading(600), 2))
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_color_override("font_color", UITheme.MUTED)
		b.add_theme_color_override("font_hover_color", UITheme.GOLD_LIGHT)
		b.add_theme_color_override("font_focus_color", UITheme.GOLD_LIGHT)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		for st in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxEmpty.new()
			sb.content_margin_left = 14; sb.content_margin_right = 14; sb.content_margin_top = 6; sb.content_margin_bottom = 6
			b.add_theme_stylebox_override(st, sb)
		b.mouse_entered.connect(func(): AudioManager.play("ui_hover"))
		b.pressed.connect(func(): AudioManager.play("ui_click"); e[1].call())
		links.add_child(b)
	_menu.get_child(0).grab_focus.call_deferred()

func _continue_hint() -> String:
	var s := SaveManager.load_state(SaveManager.AUTOSAVE)
	var where := {"auction": "Auction in progress", "fixtures": "Season hub", "match": "Match in progress", "lineup": "Lineups", "pool": "Pool builder", "franchises": "Team pick", "setup": "Game settings"}
	var hint: String = where.get(String(s.get("screen", "")), "Pick up where you left off")
	if s.get("online") is Dictionary and not s.online.is_empty(): hint += " · online game (resume it from MULTIPLAYER)"
	return hint

## Quick play: the last game settings and a fresh balanced pool, straight to the team pick.
func _quick_play() -> void:
	Game.prepare_new_season(["real"])
	if not Game.requirements_valid(): Game.configure_count(Game.cfg().teamCount)
	Game.state.selectedPool = AuctionPacks.make_balanced_pack(PlayerDB.all(), 60, randi() & 0x7FFFFFFF)
	Game.sync_franchises_to_count()
	Router.go("res://scenes/franchises.tscn")

## Right column: the star player showcase (opens a star auction season).
func _build_rail() -> void:
	_rail = W.vbox(20)
	_rail.position = Vector2(1920 - 110 - 560, 96)
	_rail.custom_minimum_size.x = 560
	_stage.add_child(_rail)
	var card := Control.new()
	card.custom_minimum_size = Vector2(560, 600)
	card.clip_contents = true
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_rail.add_child(card)
	var bg := Panel.new()
	bg.size = Vector2(560, 600)
	bg.add_theme_stylebox_override("panel", UITheme.box(Color(0.056, 0.067, 0.091, 0.94), 6, Color(1, 1, 1, 0.1), 1, 18))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(bg)
	var slab := Control.new()
	slab.size = Vector2(560, 600)
	slab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slab.draw.connect(func():
		slab.draw_polygon(PackedVector2Array([Vector2(300, 0), Vector2(560, 0), Vector2(560, 600), Vector2(140, 600)]),
			PackedColorArray([Color(UITheme.GOLD, 0.95), Color(UITheme.GOLD_DEEP, 0.9), Color(UITheme.GOLD_DEEP, 0.2), Color(UITheme.GOLD, 0.35)]))
		slab.draw_line(Vector2(282, 0), Vector2(122, 600), Color(1.5, 0.4, 0.48, 0.9), 2.0, true))
	card.add_child(slab)
	_star_portrait = TextureRect.new()
	_star_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_star_portrait.position = Vector2(230, 0)
	_star_portrait.size = Vector2(330, 440)
	_star_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fade := ShaderMaterial.new()
	fade.shader = load("res://shaders/edge_fade.gdshader")
	_star_portrait.material = fade
	card.add_child(_star_portrait)
	var top := W.vbox(0)
	top.position = Vector2(34, 30)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(top)
	top.add_child(UITheme.label("STAR LOT", 18, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 4)))
	_star_ovr = UITheme.label("", 110, Color.WHITE, UITheme.heading(700))
	top.add_child(_star_ovr)
	var ovr := UITheme.label("OVERALL", 16, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 3))
	ovr.position.y = -18
	top.add_child(ovr)
	var info := W.vbox(2)
	info.position = Vector2(34, 326)
	info.custom_minimum_size.x = 500
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(info)
	_star_role = UITheme.label("", 16, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 3))
	info.add_child(_star_role)
	_star_name = UITheme.label("", 51, Color.WHITE, UITheme.heading(700))
	_star_name.add_theme_constant_override("line_spacing", -16)
	info.add_child(_star_name)
	var stars := PlayerDB.all().filter(func(p): return p.f1).size()
	info.add_child(UITheme.label("%d STARS GO TO SEALED BIDS · ONE SECRET BID EACH" % stars, 15, UITheme.SILVER, UITheme.display))
	var cta := Panel.new()
	cta.position = Vector2(0, 540)
	cta.size = Vector2(560, 60)
	var cta_sb := UITheme.box(UITheme.GOLD, 0)
	cta_sb.corner_radius_bottom_left = 6; cta_sb.corner_radius_bottom_right = 6
	cta.add_theme_stylebox_override("panel", cta_sb)
	cta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(cta)
	var cta_l := UITheme.label("START A STAR AUCTION", 24, Color.WHITE, UITheme.spaced(UITheme.heading(700), 2))
	cta_l.position = Vector2(34, 13)
	cta.add_child(cta_l)
	var arrow := UITheme.label("→", 30, Color.WHITE, UITheme.heading(700))
	arrow.position = Vector2(500, 8)
	cta.add_child(arrow)
	card.mouse_entered.connect(func():
		AudioManager.play("ui_hover")
		cta_sb.bg_color = UITheme.GOLD_LIGHT
		cta.queue_redraw()
		create_tween().tween_property(arrow, "position:x", 510.0, 0.18)
		create_tween().tween_property(_star_portrait, "scale", Vector2(1.04, 1.04), 0.3).set_trans(Tween.TRANS_CUBIC))
	card.mouse_exited.connect(func():
		cta_sb.bg_color = UITheme.GOLD
		cta.queue_redraw()
		create_tween().tween_property(arrow, "position:x", 500.0, 0.18)
		create_tween().tween_property(_star_portrait, "scale", Vector2.ONE, 0.3))
	_star_portrait.pivot_offset = Vector2(165, 160)
	card.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play("ui_click")
			Game.prepare_new_season(["real", "f1"])
			Router.go("res://scenes/setup.tscn"))

## Two small tiles under the showcase: your season and the table.
func _build_cards() -> void:
	_cards = W.hbox(20)
	_cards.custom_minimum_size = Vector2(560, 0)
	_rail.add_child(_cards)
	var hs := _has_season()
	var leader = _leader()
	var team_title := "No season yet"
	var team_sub := "Squads appear after an auction"
	if hs:
		var top: Dictionary = Game.state.teams.duplicate().reduce(func(a, b): return a if a.squad.size() >= b.squad.size() else b)
		team_title = top.name
		team_sub = "%d players · %s left" % [top.squad.size(), CricketRules.format_currency(top.budget)]
	_feature_card("FRANCHISE HQ" if hs else "YOUR SEASON", team_title, team_sub, UITheme.SILVER, _open_hq)
	_feature_card("LEADERBOARD", leader.name if leader else "No table yet", ("%d points · full table" % leader.points) if leader else "Play matches to climb", UITheme.SILVER, _open_hub)

func _feature_card(eyebrow: String, title: String, sub: String, accent: Color, cb: Callable) -> void:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := UITheme.box(Color(0.056, 0.067, 0.091, 0.9), 6, Color(1, 1, 1, 0.1), 1, 12)
	sb.border_width_top = 3
	sb.border_color = Color(1, 1, 1, 0.12)
	p.add_theme_stylebox_override("panel", sb)
	var copy := W.vbox(2)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(W.margin(copy, 20))
	copy.add_child(UITheme.label(eyebrow, 15, accent, UITheme.spaced(UITheme.heading(700), 3)))
	var t := UITheme.label(title, 28, UITheme.TEXT, UITheme.heading(700))
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	t.custom_minimum_size.x = 200
	copy.add_child(t)
	var sl := UITheme.label(sub, 15, UITheme.MUTED)
	sl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sl.custom_minimum_size.x = 200
	copy.add_child(sl)
	p.mouse_entered.connect(func():
		AudioManager.play("ui_hover")
		sb.border_color = UITheme.GOLD_LIGHT
		sb.bg_color = Color(0.1, 0.07, 0.085, 0.94))
	p.mouse_exited.connect(func():
		sb.border_color = Color(1, 1, 1, 0.12)
		sb.bg_color = Color(0.056, 0.067, 0.091, 0.9))
	p.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			AudioManager.play("ui_click")
			cb.call())
	_cards.add_child(p)

func _build_footer() -> void:
	var tag := UITheme.label("SEASON 01   |   THE AUCTION", 16, Color(UITheme.TEXT, 0.6), UITheme.spaced(UITheme.display, 2))
	tag.position = Vector2(110, 1080 - 64)
	_stage.add_child(tag)
	var credit := UITheme.label("MADE BY SWAYAM", 16, UITheme.GOLD_LIGHT, UITheme.spaced(UITheme.heading(700), 2))
	credit.position = Vector2(110 + tag.get_combined_minimum_size().x + 28, 1080 - 64)
	_stage.add_child(credit)
	var disc := UITheme.label("FICTIONAL IPL PURSES · NO REAL-MONEY PLAY · ALL PLAYER RATINGS ARE FICTIONAL GAME ATTRIBUTES", 14, Color(UITheme.MUTED, 0.85), UITheme.display, HORIZONTAL_ALIGNMENT_RIGHT)
	disc.position = Vector2(1920 - 110 - 900, 1080 - 62)
	disc.size = Vector2(900, 20)
	_stage.add_child(disc)
	_footer = [tag, credit, disc]

# ------------------------------------------------------------------ data helpers
func _has_season() -> bool:
	return Game.state.teams.any(func(t): return t.squad.size() > 0)

func _leader():
	var st: Array = Game.state.standings
	if not st.any(func(s): return s.w > 0 or s.l > 0): return null
	var best = st[0]
	for s in st:
		if s.pts > best.pts: best = s
	return {name = best.name, points = best.pts}

func _can_continue() -> bool:
	if not SaveManager.has_slot(SaveManager.AUTOSAVE): return false
	var s := SaveManager.load_state(SaveManager.AUTOSAVE)
	return s.get("screen", "home") != "home"

func _continue() -> void:
	if Game.load_slot(SaveManager.AUTOSAVE):
		var path: String = Router.SCREENS.get(Game.state.screen, "res://scenes/setup.tscn")
		Router.go(path)

func _open_hq() -> void:
	if _has_season():
		load("res://scenes/hq.gd").return_to = "res://scenes/main_menu.tscn"
		Router.go("res://scenes/hq.tscn")
	else: _not_yet("Your franchise HQ opens after your first auction.")

func _open_squads() -> void:
	if _has_season(): Router.go("res://scenes/squads.tscn")
	else: _not_yet("Squads open after your first auction.")

func _open_hub() -> void:
	if _has_season(): Router.go("res://scenes/fixtures.tscn")
	else: _not_yet("Press CONTINUE to reopen your season." if _can_continue() else "The table opens after your first auction.")

func _not_yet(msg: String) -> void:
	W.toast(self, msg, UITheme.CYAN)

func _cycle_star() -> void:
	if _stars.is_empty() or _star_portrait == null: return
	var p: Dictionary = _stars[_star_idx % _stars.size()]
	_star_idx += 1
	var t := create_tween()
	t.tween_property(_star_portrait, "modulate:a", 0.0, 0.25)
	t.parallel().tween_property(_star_name, "modulate:a", 0.0, 0.25)
	t.tween_callback(func():
		_star_portrait.texture = PlayerDB.portrait(p.name)
		_star_name.text = p.name.to_upper().replace(" ", "\n")
		_star_ovr.text = str(p.overall)
		_star_role.text = String(p.role).to_upper())
	t.tween_property(_star_portrait, "modulate:a", 1.0, 0.35)
	t.parallel().tween_property(_star_name, "modulate:a", 1.0, 0.35)
	get_tree().create_timer(3.2).timeout.connect(func(): if is_inside_tree(): _cycle_star())

# ------------------------------------------------------------------ how to play
func _how_to_play() -> void:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 40
	add_child(overlay)
	var dim := FX.frosted(overlay)
	dim.create_tween().tween_method(func(v): FX.set_frost(dim, v), 0.0, 1.0, 0.3)
	var pnl := W.panel("How to play", "THE AUCTION · QUICK GUIDE")
	var p: PanelContainer = pnl[0]
	p.custom_minimum_size = Vector2(820, 0)
	overlay.add_child(p)
	var steps := [["01", "Set up your season", "Choose teams, budget, squad size, match format, and each player's controls."],
		["02", "Build the auction pool", "Pick player packs, then choose the IPL franchises and local player names."],
		["03", "Bid and build your squad", "Raise against each other in open bidding. Star players go to sealed bids: one secret bid each, the highest wins."],
		["04", "Set your lineup and play", "Choose your Playing XI, then play fixtures and climb the season table."]]
	for i in steps.size():
		var r := W.hbox(18)
		var n := UITheme.label(steps[i][0], 40, UITheme.GOLD * 1.1, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		n.custom_minimum_size.x = 70
		r.add_child(n)
		var t := W.vbox(2)
		t.add_child(UITheme.label(steps[i][1], 24, UITheme.TEXT, UITheme.display))
		var d := UITheme.label(steps[i][2], 17, UITheme.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD
		d.custom_minimum_size.x = 640
		t.add_child(d)
		r.add_child(t)
		pnl[1].add_child(r)
	var btns := W.hbox(12)
	var go := FancyButton.make("SET UP YOUR GAME  →", true)
	go.pressed.connect(func(): Game.prepare_new_season(["real"]); Router.go("res://scenes/setup.tscn"))
	btns.add_child(go)
	var close := FancyButton.make("CLOSE")
	btns.add_child(close)
	pnl[1].add_child(btns)
	await get_tree().process_frame
	p.position = (Vector2(1920, 1080) - p.size) / 2
	FX.slide_in(p, Vector2(0, 60), 0.0, 0.45)
	var rows: Array = pnl[1].get_children().slice(1)
	for i in rows.size(): FX.slide_in(rows[i], Vector2(40, 0), 0.1 + i * 0.07, 0.4)
	AudioManager.play("whoosh", 0.9, -4.0)
	var shut := func():
		AudioManager.play("ui_back")
		var tw := overlay.create_tween()
		tw.tween_property(overlay, "modulate:a", 0.0, 0.2)
		tw.finished.connect(overlay.queue_free)
	close.pressed.connect(shut)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: shut.call())

# ------------------------------------------------------------------ entrances
func _all_blocks() -> Array:
	return [_hero, _rail] + _footer

func _cinematic_intro() -> void:
	_intro_running = true
	for b in _all_blocks(): b.modulate.a = 0
	for l in _title_letters: l.modulate.a = 0
	backdrop.brightness = 0.08
	backdrop.set_power(0)
	AudioManager.stop_music()
	await get_tree().create_timer(0.4).timeout
	await backdrop.power_on(1.3)
	AudioManager.play("cheer", 1.0, -10.0)
	AudioManager.play_ambience("stadium_loop")
	AudioManager.ambience_level(0.0)
	AudioManager.play_music("menu_theme")
	create_tween().tween_property(backdrop, "brightness", 1.0, 0.9 / FX.spd())
	FX.flash(self, Color(0.9, 0.9, 1.0, 0.3), 0.6)
	_hero.modulate.a = 1
	for i in _hero.get_child_count():
		var c: Control = _hero.get_child(i)
		if i in [1, 2]: continue
		c.modulate.a = 0
	await _slam_title()
	_reveal_hero(0.0)
	_rail.modulate.a = 1
	FX.slide_in(_rail, Vector2(80, 0), 0.25, 0.6)
	for f in _footer:
		f.modulate.a = 1
		FX.slide_in(f, Vector2(0, 20), 0.8, 0.4)
	await get_tree().create_timer(1.2 / FX.spd()).timeout
	_seen_intro = true
	_intro_running = false
	Engine.time_scale = 1.0

## Eyebrow, tagline and links fade in; menu rows slide in (drawn inside the row).
func _reveal_hero(delay: float) -> void:
	var s := FX.spd()
	for i in _hero.get_child_count():
		var c: Control = _hero.get_child(i)
		if i in [1, 2]: continue
		if c == _menu:
			c.modulate.a = 1
			for j in _menu.get_child_count(): (_menu.get_child(j) as MenuItem).appear(delay + 0.12 + j * 0.07)
			continue
		c.modulate.a = 0
		c.create_tween().tween_property(c, "modulate:a", 1.0, 0.4 / s).set_delay((delay + i * 0.05) / s)

func _slam_title() -> void:
	var s := FX.spd()
	for i in _title_letters.size():
		var l := _title_letters[i]
		l.pivot_offset = l.size / 2
		l.scale = Vector2(2.3, 2.3)
		l.rotation = randf_range(-0.25, 0.25)
		var d := i * 0.05 / s
		var t := l.create_tween().set_parallel()
		t.tween_property(l, "modulate:a", 1.0, 0.1 / s).set_delay(d)
		t.tween_property(l, "scale", Vector2.ONE, 0.34 / s).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(l, "rotation", 0.0, 0.34 / s).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		var pitch := 0.7 + i * 0.03
		if i % 2 == 0: get_tree().create_timer(d + 0.08 / s).timeout.connect(func(): AudioManager.play("tick", pitch, -9.0))
	await get_tree().create_timer((_title_letters.size() * 0.05 + 0.3) / s).timeout
	AudioManager.play("hammer", 0.8)
	FX.shake(_stage, 10, 0.3)
	FX.burst(_stage, Vector2(420, 330), Color(1.8, 0.45, 0.5), 100, "sparks")
	_sheen_t = 0.0
	_update_gold_bounds()

func _quick_entrance() -> void:
	backdrop.set_power(6)
	AudioManager.play_music("menu_theme")
	AudioManager.play_ambience("stadium_loop")
	AudioManager.ambience_level(0.0)
	_update_gold_bounds()
	FX.slide_in(_hero, Vector2(-60, 0), 0.0, 0.5)
	_reveal_hero(0.05)
	FX.slide_in(_rail, Vector2(60, 0), 0.1, 0.5)

func _update_gold_bounds() -> void:
	await get_tree().process_frame
	for pair in [[_title_letters[0], _plat], [_title_letters[_title_letters.size() - 1], _gold]]:
		var r: Rect2 = pair[0].get_global_rect()
		pair[1].set_shader_parameter("y_top", r.position.y + r.size.y * 0.22)
		pair[1].set_shader_parameter("y_bottom", r.position.y + r.size.y * 0.74)

func _input(e: InputEvent) -> void:
	if _intro_running and ((e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed)):
		Engine.time_scale = 8.0
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_sheen_t += delta / maxf(0.01, Engine.time_scale)
	var sheen := lerpf(-300.0, 1300.0, clampf(fmod(_sheen_t, 5.0) / 1.4, 0, 1))
	_gold.set_shader_parameter("sheen", sheen)
	_plat.set_shader_parameter("sheen", sheen - 160.0)

## One title word as individually animatable letters in a fixed-height row
## (a big font's line box is much taller than its capitals).
func _title_row(word: String, font: Font) -> Control:
	var size := 173   # Rajdhani (scaled 1.1) caps are 0.707 em
	var row := Control.new()
	row.custom_minimum_size = Vector2(900, 150)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var x := 0.0
	for ch in word:
		var l := UITheme.label(ch, size, Color.WHITE, font)
		l.material = _gold if word == "CLASH" else _plat
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.position = Vector2(x, -41)
		row.add_child(l)
		_title_letters.append(l)
		x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 2
	return row
