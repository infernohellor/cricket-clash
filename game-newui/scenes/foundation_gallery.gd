extends Control
## Showcase screen (until the Phase 3 menu replaces it).
## Intro: dark stadium -> floodlights strike on one by one -> stadium wakes up
## -> CRICKET CLASH slams in letter by letter with a gold sheen -> cards are
## dealt face-down and flipped -> panels rise. Click / any key skips the intro.

const TITLE := "CRICKET CLASH"

var backdrop: Backdrop
var _stage: Control           # everything that shakes on big moments
var _letters: Array[Label] = []
var _gold: ShaderMaterial
var _eyebrow: Label
var _tagline: Label
var _top_buttons: HBoxContainer
var _cards_layer: Control
var _panels: HBoxContainer
var _intro_running := false
var _sheen_t := 0.0
# match centre
var _score_a: Label
var _score_b: Label
var _overs_a: Label
var _overs_b: Label
var _name_a: Label
var _name_b: Label
var _bar_a: ColorRect
var _bar_b: ColorRect
var _status: Label
var _chips: HBoxContainer
var _play_btn: FancyButton
var _skip_btn: FancyButton
var _sim: MatchSim
var _sim_teams: Array = []
var _skip_match := false
# save / sound
var _save_label: Label
var _sound_idx := 0

func _ready() -> void:
	backdrop = Backdrop.create()
	add_child(backdrop)
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage)
	_build_title()
	_cards_layer = Control.new()
	_cards_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cards_layer.position = Vector2(0, 262)
	_cards_layer.size = Vector2(1920, 480)
	_stage.add_child(_cards_layer)
	_build_panels()
	play_intro()

# ------------------------------------------------------------------ layout
func _build_title() -> void:
	_eyebrow = UITheme.label("THE AUCTION  ·  THE SQUAD  ·  THE GLORY", 20, UITheme.GOLD, UITheme.display)
	_eyebrow.position = Vector2(84, 52)
	_stage.add_child(_eyebrow)
	var row := HBoxContainer.new()
	row.position = Vector2(76, 62)
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(row)
	_gold = ShaderMaterial.new()
	_gold.shader = load("res://shaders/gold_text.gdshader")
	var font := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	for ch in TITLE:
		var l := UITheme.label(ch if ch != " " else "  ", 132, Color.WHITE, font)
		l.material = _gold
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
		_letters.append(l)
	_tagline = UITheme.label("Build a franchise. Win the auction. Lift the trophy.", 22, Color(UITheme.TEXT, 0.85))
	_tagline.position = Vector2(86, 232)
	_stage.add_child(_tagline)
	_top_buttons = HBoxContainer.new()
	_top_buttons.add_theme_constant_override("separation", 14)
	_top_buttons.position = Vector2(1920 - 84 - 520, 70)
	_top_buttons.custom_minimum_size = Vector2(520, 0)
	_top_buttons.alignment = BoxContainer.ALIGNMENT_END
	_stage.add_child(_top_buttons)
	var replay := FancyButton.make("REPLAY INTRO")
	replay.pressed.connect(play_intro)
	_top_buttons.add_child(replay)
	var shuffle := FancyButton.make("DEAL NEW CARDS", true)
	shuffle.pressed.connect(deal_cards)
	_top_buttons.add_child(shuffle)
	await get_tree().process_frame
	var r := _letters[0].get_global_rect()
	_gold.set_shader_parameter("y_top", r.position.y + r.size.y * 0.2)
	_gold.set_shader_parameter("y_bottom", r.end.y - r.size.y * 0.16)

func _build_panels() -> void:
	_panels = HBoxContainer.new()
	_panels.position = Vector2(80, 770)
	_panels.size = Vector2(1760, 270)
	_panels.add_theme_constant_override("separation", 20)
	_stage.add_child(_panels)
	# --- MATCH CENTRE (live scoreboard)
	var mp := _panel("MATCH CENTRE", 2.3)
	var board := HBoxContainer.new()
	board.add_theme_constant_override("separation", 26)
	mp.add_child(board)
	var teams := VBoxContainer.new()
	teams.add_theme_constant_override("separation", 6)
	teams.custom_minimum_size.x = 430
	board.add_child(teams)
	var ra := _team_row(teams)
	_bar_a = ra[0]; _name_a = ra[1]; _score_a = ra[2]; _overs_a = ra[3]
	var rb := _team_row(teams)
	_bar_b = rb[0]; _name_b = rb[1]; _score_b = rb[2]; _overs_b = rb[3]
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	board.add_child(right)
	right.add_child(UITheme.label("THIS INNINGS", 13, UITheme.MUTED, UITheme.display))
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 6)
	_chips.custom_minimum_size.y = 40
	right.add_child(_chips)
	_status = UITheme.label("Press PLAY MATCH: a full 5-over game, ball by ball, on the ported engine.", 17, UITheme.SILVER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	_status.custom_minimum_size.x = 400
	right.add_child(_status)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 12)
	mp.add_child(btns)
	_play_btn = FancyButton.make("PLAY MATCH", true, 220)
	_play_btn.pressed.connect(play_match)
	btns.add_child(_play_btn)
	_skip_btn = FancyButton.make("SKIP TO RESULT", false, 200)
	_skip_btn.disabled = true
	_skip_btn.pressed.connect(func(): _skip_match = true)
	btns.add_child(_skip_btn)
	_reset_board()
	# --- SAVE
	var sp := _panel("SAVE GAME", 1.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	sp.add_child(row)
	var sv := FancyButton.make("SAVE")
	sv.pressed.connect(_save)
	row.add_child(sv)
	var ld := FancyButton.make("LOAD")
	ld.pressed.connect(_load)
	row.add_child(ld)
	_save_label = UITheme.label("Progress is saved to local save slots.", 15, UITheme.MUTED)
	_save_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	sp.add_child(_save_label)
	# --- SOUND
	var ap := _panel("SOUND", 1.0)
	var test := FancyButton.make("PLAY NEXT SOUND")
	test.pressed.connect(_next_sound.bind(test))
	ap.add_child(test)
	ap.add_child(_slider("Music", Settings.music_volume, _set_music))
	ap.add_child(_slider("Effects", Settings.sfx_volume, _set_sfx))

func _set_music(v: float) -> void:
	Settings.music_volume = v
	Settings.save()

func _set_sfx(v: float) -> void:
	Settings.sfx_volume = v
	Settings.save()

func _panel(title: String, ratio: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = ratio
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.068, 0.092, 0.78), 18, Color(UITheme.GOLD, 0.22), 1, 18))
	_panels.add_child(p)
	var m := MarginContainer.new()
	for s in ["left", "right", "top", "bottom"]: m.add_theme_constant_override("margin_" + s, 20)
	p.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	m.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var dot := ColorRect.new()
	dot.custom_minimum_size = Vector2(4, 16)
	dot.color = UITheme.GOLD * 1.3
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(dot)
	head.add_child(UITheme.label(title, 16, UITheme.GOLD, UITheme.display))
	v.add_child(head)
	return v

func _team_row(parent: Control) -> Array:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	parent.add_child(h)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(6, 46)
	h.add_child(bar)
	var n := UITheme.label("", 26, UITheme.TEXT, UITheme.display)
	n.custom_minimum_size.x = 110
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(n)
	var s := UITheme.label("0/0", 40, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	s.custom_minimum_size.x = 140
	h.add_child(s)
	var o := UITheme.label("", 18, UITheme.MUTED, UITheme.display)
	o.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(o)
	return [bar, n, s, o]

func _slider(text: String, value: float, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	var l := UITheme.label(text.to_upper(), 14, UITheme.MUTED, UITheme.display)
	l.custom_minimum_size.x = 80
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 1
	s.step = 0.05
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(cb)
	h.add_child(s)
	return h

# ------------------------------------------------------------------ intro
func play_intro() -> void:
	if _intro_running: return
	_intro_running = true
	AudioManager.stop_music()
	AudioManager.stop_ambience()
	for l in _letters: l.modulate.a = 0.0
	for n in [_eyebrow, _tagline, _top_buttons, _panels]: n.modulate.a = 0.0
	for c in _cards_layer.get_children(): c.queue_free()
	backdrop.brightness = 0.08
	backdrop.set_power(0.0)
	await get_tree().create_timer(0.35).timeout
	await backdrop.power_on(1.3)
	# the stadium wakes up
	AudioManager.play("cheer", 1.0, -10.0)
	AudioManager.play_ambience("stadium_loop")
	AudioManager.play_music("menu_theme")
	create_tween().tween_property(backdrop, "brightness", 1.0, 0.9 / FX.spd()).set_trans(Tween.TRANS_SINE)
	FX.flash(self, Color(0.8, 0.9, 1.0, 0.35), 0.6)
	await get_tree().create_timer(0.35 / FX.spd()).timeout
	await _slam_title()
	deal_cards()
	await get_tree().create_timer(1.4 / FX.spd()).timeout
	_panels.modulate.a = 1.0
	for i in _panels.get_child_count():
		FX.slide_in(_panels.get_child(i), Vector2(0, 90), i * 0.12, 0.6)
	_top_buttons.modulate.a = 1.0
	FX.slide_in(_top_buttons, Vector2(60, 0), 0.2, 0.5)
	await get_tree().create_timer(0.8 / FX.spd()).timeout
	_intro_running = false
	Engine.time_scale = 1.0

func _slam_title() -> void:
	var s := FX.spd()
	for i in _letters.size():
		var l := _letters[i]
		l.pivot_offset = l.size / 2
		l.scale = Vector2(2.4, 2.4)
		l.rotation = randf_range(-0.3, 0.3)
		var d := i * 0.045 / s
		var t := l.create_tween().set_parallel()
		t.tween_property(l, "modulate:a", 1.0, 0.12 / s).set_delay(d)
		t.tween_property(l, "scale", Vector2.ONE, 0.36 / s).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(l, "rotation", 0.0, 0.36 / s).set_delay(d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if TITLE[i] != " " and i % 2 == 0:
			var pitch := 0.7 + i * 0.03
			get_tree().create_timer(d + 0.1 / s).timeout.connect(func(): AudioManager.play("tick", pitch, -8.0))
	await get_tree().create_timer((_letters.size() * 0.045 + 0.32) / s).timeout
	AudioManager.play("hammer", 0.8)
	FX.shake(_stage, 10, 0.3)
	FX.burst(_stage, Vector2(560, 150), Color(1.8, 1.3, 0.5), 90, "sparks")
	_sheen_t = 0.0
	_eyebrow.modulate.a = 1.0
	FX.slide_in(_eyebrow, Vector2(-40, 0), 0.0, 0.5)
	_tagline.modulate.a = 1.0
	FX.slide_in(_tagline, Vector2(0, 20), 0.15, 0.5)

func _input(e: InputEvent) -> void:
	# any click or key during the intro fast-forwards it
	if _intro_running and ((e is InputEventMouseButton and e.pressed) or (e is InputEventKey and e.pressed)):
		Engine.time_scale = 8.0
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	# gold sheen glides across the title every five seconds
	_sheen_t += delta / maxf(0.01, Engine.time_scale)
	var cycle := fmod(_sheen_t, 5.0)
	_gold.set_shader_parameter("sheen", lerpf(-300.0, 1500.0, clampf(cycle / 1.4, 0, 1)))

# ------------------------------------------------------------------ cards
func deal_cards() -> void:
	for c in _cards_layer.get_children(): c.queue_free()
	var players: Array = PlayerDB.all()
	var picks := []
	# one of every tier so each frame treatment shows
	for cat in ["EMERGING", "PROFESSIONAL", "ELITE", "SUPERSTAR"]:
		var pool := players.filter(func(p): return not p.f1 and PlayerDB.category(p) == cat)
		pool.shuffle()
		# show players with photos first (36 of the 76 have none in the original files)
		pool.sort_custom(func(a, b): return PlayerDB.portrait(a.name) != null and PlayerDB.portrait(b.name) == null)
		if pool.size(): picks.append(pool[0])
	var f1 := players.filter(func(p): return p.f1)
	f1.shuffle()
	picks.append(f1[0])
	# display order puts the Icon (star) card in the centre; it is revealed last
	var order := [picks[0], picks[2], picks[4], picks[3], picks[1]]
	var gap := 40.0
	var total := order.size() * PlayerCard.SIZE.x + (order.size() - 1) * gap
	var x0 := (1920 - total) / 2
	var reveal_order := [0, 4, 1, 3, 2]
	for i in order.size():
		var card := PlayerCard.create(order[i])
		_cards_layer.add_child(card)
		card.position = Vector2(x0 + i * (PlayerCard.SIZE.x + gap), 10)
		card.pressed.connect(func(c): CardInspector.open(self, c.player))
		card.reveal(0.12 + reveal_order.find(i) * 0.22, Vector2(0, 520))

# ------------------------------------------------------------------ live match
func _random_team(f: Dictionary, exclude: Array) -> Dictionary:
	var pool := PlayerDB.all().filter(func(p): return not exclude.has(p.id))
	pool.shuffle()
	var squad := []
	for role in ["Batter", "Batter", "Wicketkeeper", "Batter", "All-rounder", "All-rounder", "Batter", "Bowler", "Bowler", "Bowler", "Bowler"]:
		for p in pool:
			if p.role == role and not squad.any(func(q): return q.id == p.id):
				squad.append(p.duplicate())
				break
	for p in squad:
		if p.role == "Wicketkeeper":
			p.isStartingWicketkeeper = true
			break
	return {name = f.name, abbreviation = f.abbreviation, color = f.color, squad = squad}

func _reset_board() -> void:
	var fr := Franchises.LIST.duplicate()
	fr.shuffle()
	var a := _random_team(fr[0], [])
	var b := _random_team(fr[1], a.squad.map(func(p): return p.id))
	_sim_teams = [a, b]
	for pair in [[a, _bar_a, _name_a, _score_a, _overs_a], [b, _bar_b, _name_b, _score_b, _overs_b]]:
		pair[1].color = Color(pair[0].color)
		pair[2].text = pair[0].abbreviation
		pair[3].text = "—"
		pair[4].text = "YET TO BAT"
		pair[3].modulate = Color.WHITE
	for c in _chips.get_children(): c.queue_free()

func play_match() -> void:
	if _sim and not _sim.finished: return
	_reset_board()
	var a: Dictionary = _sim_teams[0]
	var b: Dictionary = _sim_teams[1]
	_sim = MatchSim.new().setup(a, b, 0, 1, 5)
	_skip_match = false
	_play_btn.disabled = true
	_skip_btn.disabled = false
	_score_a.text = "0/0"
	_overs_a.text = "0.0 OV"
	_status.text = "%s bat first on a %s pitch." % [a.name, _sim.pitch]
	AudioManager.play("coin")
	var shown := [0, 0]
	while not _sim.finished:
		var e := _sim.step()
		var inn: int = e.innings - 1
		var score_l: Label = _score_a if inn == 0 else _score_b
		var overs_l: Label = _overs_a if inn == 0 else _overs_b
		if not _skip_match:
			_add_chip(e)
			FX.count_to(score_l, shown[inn], e.score, 0.25, "%d/" + str(e.wickets))
			overs_l.text = "%s OV" % MatchSim.format_overs(e.legalBalls)
			_status.text = "%s  ·  %s to %s" % [e.outcome, e.bowler, e.batter]
			await _celebrate(e)
			if not is_inside_tree(): return
		shown[inn] = e.score
		if e.inningsComplete and not e.matchComplete:
			FX.stop_count(score_l)
			score_l.text = "%d/%d" % [e.score, e.wickets]
			overs_l.text = "%s OV" % MatchSim.format_overs(e.legalBalls)
			if not _skip_match:
				FX.caption(self, "INNINGS BREAK", UITheme.TEXT, 90, 0.8)
				_status.text = "%s need %d to win." % [b.name, e.score + 1]
				await get_tree().create_timer(1.3 / FX.spd()).timeout
				for c in _chips.get_children(): c.queue_free()
			_score_b.text = "0/0"
			_overs_b.text = "0.0 OV"
	var r := _sim.result
	FX.stop_count(_score_a)
	FX.stop_count(_score_b)
	_score_a.text = "%d/%d" % [r.homeScore, r.homeWickets]
	_score_b.text = "%d/%d" % [r.awayScore, r.awayWickets]
	_overs_a.text = "%s OV" % MatchSim.format_overs(r.innings[0].legalBalls)
	_overs_b.text = "%s OV" % MatchSim.format_overs(r.innings[1].legalBalls)
	var win_label: Label = _score_a if r.winner == 0 else _score_b
	var lose_label: Label = _score_b if r.winner == 0 else _score_a
	win_label.modulate = Color(1.5, 1.25, 0.6)
	lose_label.modulate = Color(0.6, 0.65, 0.75)
	FX.pop(win_label, 1.35)
	var potm: Array = r.playerStats.filter(func(p): return p.playerOfMatch)
	_status.text = "%s\nPlayer of the match: %s" % [r.comment, potm[0].name if potm.size() else "-"]
	AudioManager.play("fanfare")
	AudioManager.play("roar", 1.0, -6.0)
	var team_col := Color(_sim_teams[r.winner].color)
	FX.confetti(self, [UITheme.GOLD, Color.WHITE, team_col.lightened(0.2), UITheme.GOLD_LIGHT, team_col])
	FX.caption(self, str(_sim_teams[r.winner].abbreviation) + " WIN!", UITheme.GOLD_LIGHT, 150, 1.4)
	Game.state.lastPreviewMatch = r.comment
	_play_btn.disabled = false
	_skip_btn.disabled = true

func _add_chip(e: Dictionary) -> void:
	var txt: String
	var col: Color
	var big: bool = e.kind == "wicket" or (e.kind == "runs" and e.runs >= 4)
	match e.kind:
		"wicket":
			txt = "W"; col = UITheme.RED
		"wide":
			txt = "WD"; col = Color("56627e")
		"no-ball":
			txt = "NB"; col = Color("c4582c")
		_:
			txt = str(e.runs) if e.runs > 0 else "•"
			col = UITheme.GOLD if e.runs == 6 else (UITheme.CYAN if e.runs == 4 else (Color("223152") if e.runs == 0 else Color("3e5a8a")))
	var chip := Label.new()
	chip.text = txt
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.custom_minimum_size = Vector2(38, 38)
	chip.add_theme_font_override("font", UITheme.display)
	chip.add_theme_font_size_override("font_size", 17)
	chip.add_theme_color_override("font_color", UITheme.BG if big else UITheme.TEXT)
	chip.add_theme_stylebox_override("normal", UITheme.box(col * (1.25 if big else 1.0), 19))
	_chips.add_child(chip)
	FX.pop(chip, 1.6, 0.4)
	while _chips.get_child_count() > 13:
		var old := _chips.get_child(0)
		_chips.remove_child(old)
		old.queue_free()

func _celebrate(e: Dictionary) -> void:
	var s := FX.spd()
	if e.kind == "runs" and e.runs == 6:
		AudioManager.play("bat_big")
		AudioManager.play("roar", 1.0, -8.0)
		FX.caption(self, "SIX!", UITheme.GOLD_LIGHT * 1.08, 170)
		FX.burst(self, Vector2(960, 440), Color(1.8, 1.4, 0.5), 110, "sparks")
		FX.shake(_stage, 14, 0.4)
		await get_tree().create_timer(1.1 / s).timeout
	elif e.kind == "runs" and e.runs == 4:
		AudioManager.play("bat_big", 1.1)
		AudioManager.play("cheer", 1.0, -10.0)
		FX.caption(self, "FOUR!", UITheme.CYAN * 1.05, 140, 0.45)
		await get_tree().create_timer(0.75 / s).timeout
	elif e.kind == "wicket":
		AudioManager.play("stumps")
		AudioManager.play("groan", 1.0, -6.0)
		FX.flash(self, Color(1, 0.1, 0.15, 0.35), 0.5)
		FX.caption(self, "WICKET!", UITheme.RED * 1.05, 150, 0.6)
		var how: String = ("c " + str(e.fielder)) if e.dismissal == "caught" and e.fielder else ("b " + str(e.bowler))
		_status.text = "%s  ·  %s" % [e.outcome, how]
		FX.shake(_stage, 10, 0.3)
		await get_tree().create_timer(1.0 / s).timeout
	else:
		if e.runs > 0: AudioManager.play("bat_hit", 1.0 + randf() * 0.1, -6.0)
		await get_tree().create_timer(0.11 / s).timeout

# ------------------------------------------------------------------ save / sound
func _save() -> void:
	Game.state.previewSavedAt = Time.get_time_string_from_system()
	var ok := SaveManager.save_state("preview", Game.state, "Foundation preview")
	_save_label.text = ("Saved at %s." % Game.state.previewSavedAt) if ok else "Save failed."
	AudioManager.play("ui_confirm")

func _load() -> void:
	var s := SaveManager.load_state("preview")
	if s.size():
		_save_label.text = "Loaded the save from %s.\nLast result: %s" % [s.get("previewSavedAt", "?"), s.get("lastPreviewMatch", "none yet")]
	else:
		_save_label.text = "No save yet. Press SAVE first."

func _next_sound(btn: Button) -> void:
	var names := AudioManager.names().filter(func(n): return n not in ["menu_theme", "stadium_loop", "auction_theme", "anthem"])
	var n: String = names[_sound_idx % names.size()]
	_sound_idx += 1
	AudioManager.play(n)
	btn.text = "♪ " + n.to_upper().replace("_", " ")
