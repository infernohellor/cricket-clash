class_name ScreenBase
extends Control
## Common frame for every inner screen: dimmed living stadium, back link,
## eyebrow + big headline + subtitle, a body area, staggered entrance
## animation, Esc = back, and an autosave on arrival.

var backdrop: Backdrop
var stage: Control        # shakeable layer
var body: VBoxContainer   # put screen content here
var header: VBoxContainer
var _back_target := ""

## Override in subclasses.
func _build() -> void: pass
## Which place a screen is in (kept from v0.7; every screen uses the stadium).
func _place() -> String: return "stadium"
## Music loop for this screen ("" = crowd only) and how loud the crowd is (dB).
func _music() -> String: return "menu_theme"
func _crowd() -> float: return 0.0
func _back() -> void:
	if _back_target != "": Router.go(_back_target)

## Back link / Esc. A player in an online match has no way back on the
## host's screens: they get the online menu instead.
func _go_back() -> void:
	if MatchNet.mode() == "client" and Router.current_path in MatchNet.FLOW:
		MatchNet.client_menu(self)
		return
	_back()

func _ready() -> void:
	backdrop = Backdrop.create("res://assets/backgrounds/stadium-hero.png", 0.72)
	add_child(backdrop)
	stage = Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 80)
	m.add_theme_constant_override("margin_right", 80)
	m.add_theme_constant_override("margin_top", 34)
	m.add_theme_constant_override("margin_bottom", 34)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(m)
	var col := W.vbox(18)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(col)
	header = W.vbox(2)
	col.add_child(header)
	body = W.vbox(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(body)
	AudioManager.play_music(_music())
	AudioManager.play_ambience("stadium_loop")
	AudioManager.ambience_level(_crowd(), 1.5)
	_build()
	_animate_in()
	Game.autosave()

func set_header(back_text: String, back_target: String, eyebrow: String, title: String, subtitle := "") -> void:
	_back_target = back_target
	var player_menu := MatchNet.mode() == "client" and Router.current_path in MatchNet.FLOW
	header.add_child(W.back_link("MENU" if player_menu else back_text, _go_back))
	# Eyebrow: crimson bar + tracked caps (leading emoji dropped for the clean look).
	var clean := RegEx.create_from_string("^[^A-Za-z0-9]+").sub(eyebrow, "")
	var row := W.hbox(12)
	var bar := ColorRect.new()
	bar.color = UITheme.GOLD
	bar.custom_minimum_size = Vector2(34, 4)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(UITheme.label(clean, 17, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 3)))
	header.add_child(row)
	header.add_child(UITheme.label(title.to_upper(), 66, UITheme.TEXT, UITheme.heading(700)))
	if subtitle != "":
		header.add_child(UITheme.label(subtitle, 19, Color(UITheme.TEXT, 0.72)))

var _edge_bar: ColorRect
## Dress the screen in a franchise's colours: the background is washed in it
## and a bar of it runs along the top edge.
func team_colors(col: Color, strength := 0.5) -> void:
	backdrop.tint_to(col, strength)
	if _edge_bar == null:
		_edge_bar = ColorRect.new()
		_edge_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		_edge_bar.offset_bottom = 6
		_edge_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_edge_bar.color = Color(col, 0.0)
		add_child(_edge_bar)
	_edge_bar.create_tween().tween_property(_edge_bar, "color", col.lightened(0.1), 0.5)

func _animate_in() -> void:
	await get_tree().process_frame
	for i in header.get_child_count():
		FX.slide_in(header.get_child(i), Vector2(-50, 0), i * 0.05, 0.45)
	var k := 0
	for c in _animated_children(body):
		FX.slide_in(c, Vector2(0, 60), 0.15 + k * 0.08, 0.55)
		k += 1

## The direct children of body (and of a single HBox inside it) slide in one by one.
func _animated_children(n: Control) -> Array:
	var out := []
	for c in n.get_children():
		if c is HBoxContainer and c.get_child_count() > 1 and c.get_meta("stagger", false):
			out.append_array(c.get_children())
		elif c is Control:
			out.append(c)
	return out

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel") and not get_tree().root.get_children().any(func(n): return n is CardInspector):
		AudioManager.play("ui_back")
		_go_back()
		get_viewport().set_input_as_handled()
