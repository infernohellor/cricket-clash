class_name PlayerCard
extends Control
## Premium player card: portrait, OVR, role, nationality, BAT/BOWL/FIELD bars,
## key attributes, rarity frame + holo foil, hover tilt, entrance + rating reveal.
## Usage: PlayerCard.create(player_dict) -> add_child -> animate_in(delay)

signal pressed(card: PlayerCard)

const SIZE := Vector2(300, 440)

var player: Dictionary = {}
var team_color := Color.TRANSPARENT
var selected := false: set = set_selected
var interactive := true
var shown_ovr := 0.0
var _bars := 1.0           # 0..1 bar fill (animated on reveal)
var _hover := 0.0
var _foil: ColorRect
var _portrait: TextureRect
var _sparkles: GPUParticles2D
var _rar: Dictionary
var _hover_tween: Tween
var show_back := false: set = set_show_back
var _window: Panel
var _rays: ColorRect
var _idle := false
var _rest_y := 0.0
var _t := 0.0
var _phase := randf() * TAU

static func create(p: Dictionary, color := Color.TRANSPARENT) -> PlayerCard:
	var c := PlayerCard.new()
	c.player = p
	c.team_color = color
	return c

func _ready() -> void:
	UITheme.fonts()
	custom_minimum_size = SIZE
	size = SIZE
	pivot_offset = SIZE / 2
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rar = UITheme.rarity(player)
	shown_ovr = player.overall
	# Portrait sits in a clipped window so it never spills past the frame.
	var window := Panel.new()
	window.position = Vector2(16, 58); window.size = Vector2(SIZE.x - 32, 218)
	window.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	window.add_theme_stylebox_override("panel", UITheme.box(Color.WHITE, 12))
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(window)
	_window = window
	var glow := ColorRect.new()  # coloured light behind the player
	glow.size = window.size
	glow.material = _radial_material(_rar.glow)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(glow)
	var tex := PlayerDB.portrait(player.name)
	if tex:
		_portrait = TextureRect.new()
		_portrait.texture = tex
		_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_portrait.size = window.size + Vector2(0, 40)
		_portrait.position = Vector2(0, -6)
		_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		window.add_child(_portrait)
	else:
		# No photo in the original assets: draw a stylised silhouette + monogram.
		var sil := Control.new()
		sil.size = window.size
		sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var col: Color = _rar.a
		var ini := PlayerDB.initials(player.name)
		sil.draw.connect(func():
			var cx := sil.size.x / 2
			sil.draw_circle(Vector2(cx, 92), 46, Color(col, 0.22))
			sil.draw_colored_polygon(PackedVector2Array([Vector2(cx - 92, 230), Vector2(cx - 78, 170), Vector2(cx - 30, 142), Vector2(cx + 30, 142), Vector2(cx + 78, 170), Vector2(cx + 92, 230)]), Color(col, 0.18))
			sil.draw_string(UITheme.display, Vector2(0, 112), ini, HORIZONTAL_ALIGNMENT_CENTER, sil.size.x, 52, Color(col, 0.9)))
		window.add_child(sil)
	var fade := ColorRect.new()  # fade portrait into the name plate
	fade.size = window.size
	fade.material = _bottom_fade_material()
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(fade)
	_foil = ColorRect.new()
	_foil.size = SIZE
	_foil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/card_foil.gdshader")
	var strength: float = {"icon": 1.0, "legend": 0.6, "elite": 0.45, "pro": 0.3}.get(_rar.id, 0.18)
	m.set_shader_parameter("strength", strength if Settings.visual_effects and not Settings.low() else 0.0)
	m.set_shader_parameter("tint", _rar.a)
	m.set_shader_parameter("card_size", SIZE)
	m.set_shader_parameter("speed", 0.18 + randf() * 0.1)
	_foil.material = m
	add_child(_foil)
	if _rar.id in ["icon", "legend"] and Settings.visual_effects and not Settings.low():
		_sparkles = _make_sparkles()
		add_child(_sparkles)
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))

func _process(d: float) -> void:
	_t += d
	if _idle and not get_meta("inspecting", false):
		position.y = _rest_y + sin(_t * 1.3 + _phase) * 4.0
	queue_redraw()

func set_selected(v: bool) -> void:
	selected = v
	queue_redraw()

func set_show_back(v: bool) -> void:
	show_back = v
	for n in [_window, _foil, _sparkles]:
		if n: n.visible = not v
	queue_redraw()

## Deal face-down from `from`, then flip to reveal. Star (Icon/Superstar)
## cards get a light-ray burst, sparks and a heavier "star" sound.
func reveal(delay := 0.0, from := Vector2(0, 260)) -> void:
	var s := Settings.animation_speed
	var target := position
	_rest_y = target.y
	show_back = true
	modulate.a = 0.0
	position = target + from
	rotation = randf_range(-0.25, 0.25)
	shown_ovr = 40
	_bars = 0.0
	await get_tree().create_timer(delay / s).timeout
	if not is_inside_tree(): return
	AudioManager.play("whoosh", 1.2 + randf() * 0.2, -8.0)
	var t := create_tween().set_parallel()
	t.tween_property(self, "modulate:a", 1.0, 0.2 / s)
	t.tween_property(self, "position", target, 0.5 / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "rotation", 0.0, 0.5 / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	await t.finished
	await flip()

## Flip over (back -> face) with a squash on the X axis.
func flip() -> void:
	var s := Settings.animation_speed
	var star: bool = _rar.id in ["icon", "legend"]
	if star and Settings.visual_effects and get_parent() is Control:
		_rays = FX.rays(get_parent(), position + SIZE / 2, 300, _rar.glow * 1.3, 0.0)
		_rays.show_behind_parent = false
		get_parent().move_child(_rays, 0)
		var rt := _rays.create_tween()
		rt.tween_method(func(v): (_rays.material as ShaderMaterial).set_shader_parameter("intensity", v), 0.0, 1.4, 0.3 / s)
		rt.tween_method(func(v): (_rays.material as ShaderMaterial).set_shader_parameter("intensity", v), 1.4, 0.22 if _rar.id == "icon" else 0.0, 1.4 / s)
	var t := create_tween()
	t.tween_property(self, "scale", Vector2(0.0, 1.06), 0.14 / s).set_ease(Tween.EASE_IN)
	await t.finished
	show_back = false
	AudioManager.play("star_reveal" if star else "card_reveal", 1.0, -2.0 if star else -6.0)
	if star: FX.burst(get_parent(), position + SIZE / 2, _rar.glow * 1.8, 70, "sparks")
	var t2 := create_tween().set_parallel()
	t2.tween_property(self, "scale", Vector2.ONE * (1.12 if star else 1.0), 0.2 / s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t2.tween_property(self, "shown_ovr", float(player.overall), 0.9 / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t2.tween_property(self, "_bars", 1.0, 0.9 / s).set_delay(0.1 / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	if star: t2.chain().tween_property(self, "scale", Vector2.ONE, 0.35 / s).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	await t2.finished
	_idle = true

func _draw_back(r: Rect2) -> void:
	draw_style_box(UITheme.box(Color("0f1218"), 16), r)
	# guilloche-style diagonal pattern
	for i in range(-20, 30):
		var x := i * 18.0
		draw_line(Vector2(x, 0), Vector2(x + SIZE.y * 0.5, SIZE.y), Color(1, 0.8, 0.4, 0.05), 1.0)
		draw_line(Vector2(x + SIZE.y * 0.5, 0), Vector2(x, SIZE.y), Color(0.5, 0.7, 1, 0.04), 1.0)
	draw_style_box(UITheme.box(Color.TRANSPARENT, 16, UITheme.GOLD, 3), r)
	draw_style_box(UITheme.box(Color.TRANSPARENT, 12, Color(UITheme.GOLD, 0.3), 1), r.grow(-10))
	var c := SIZE / 2
	draw_circle(c, 78, Color("171c26"))
	draw_arc(c, 78, 0, TAU, 64, UITheme.GOLD, 3, true)
	draw_arc(c, 66, 0, TAU, 64, Color(UITheme.GOLD, 0.35), 1, true)
	# stitched seam across the emblem (a cricket ball motif)
	for k in 9:
		var yy := c.y - 56 + k * 14
		draw_line(Vector2(c.x - 9, yy), Vector2(c.x + 9, yy + 4), Color(UITheme.GOLD_LIGHT, 0.6), 2)
	draw_string(UITheme.display, Vector2(0, c.y + 20), "CC", HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 56, Color(1.3, 0.42, 0.49))
	draw_string(UITheme.display, Vector2(0, SIZE.y - 34), "CRICKET CLASH", HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 18, Color(UITheme.GOLD, 0.8))
	var sweep := fmod(_t * 0.4 + _phase, 2.0) - 0.5
	var sx := sweep * SIZE.x * 1.6
	draw_colored_polygon(PackedVector2Array([Vector2(clampf(sx, 8, SIZE.x - 8), 8), Vector2(clampf(sx + 40, 8, SIZE.x - 8), 8), Vector2(clampf(sx - 60, 8, SIZE.x - 8), SIZE.y - 8), Vector2(clampf(sx - 100, 8, SIZE.x - 8), SIZE.y - 8)]), Color(1, 0.9, 0.6, 0.06))

# ------------------------------------------------------------------ animation
func animate_in(delay := 0.0, from := Vector2(0, 80)) -> void:
	var s := Settings.animation_speed
	modulate.a = 0.0
	var target := position
	position += from
	scale = Vector2(0.92, 0.92)
	shown_ovr = 40
	_bars = 0.0
	var t := create_tween().set_parallel()
	t.tween_property(self, "modulate:a", 1.0, 0.35 / s).set_delay(delay / s)
	t.tween_property(self, "position", target, 0.55 / s).set_delay(delay / s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "scale", Vector2.ONE, 0.55 / s).set_delay(delay / s).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "shown_ovr", float(player.overall), 0.8 / s).set_delay((delay + 0.25) / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(self, "_bars", 1.0, 0.8 / s).set_delay((delay + 0.3) / s).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

func animate_out(to := Vector2(0, -60)) -> void:
	var t := create_tween().set_parallel()
	t.tween_property(self, "modulate:a", 0.0, 0.25)
	t.tween_property(self, "position", position + to, 0.3).set_ease(Tween.EASE_IN)
	await t.finished
	queue_free()

func _on_hover(on: bool) -> void:
	if not interactive: return
	if on: AudioManager.play("ui_hover")
	if _hover_tween: _hover_tween.kill()
	_hover_tween = create_tween().set_parallel()
	_hover_tween.tween_property(self, "_hover", 1.0 if on else 0.0, 0.18)
	_hover_tween.tween_property(self, "scale", Vector2.ONE * (1.05 if on else 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	z_index = 5 if on else 0

func _gui_input(e: InputEvent) -> void:
	if not interactive: return
	if e is InputEventMouseMotion:
		# subtle 2.5D tilt toward the mouse
		var rel: Vector2 = (e.position - SIZE / 2) / (SIZE / 2)
		rotation = lerpf(rotation, rel.x * 0.025, 0.4)
		(_foil.material as ShaderMaterial).set_shader_parameter("hover", rel.x * 0.5 + 0.5)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		AudioManager.play("ui_click")
		pressed.emit(self)

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and interactive:
		create_tween().tween_property(self, "rotation", 0.0, 0.2)

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	var r := Rect2(Vector2.ZERO, SIZE)
	# outer glow
	var glow_a := 0.18 + _hover * 0.35 + (0.4 if selected else 0.0)
	for i in 4:
		var g := UITheme.box(Color.TRANSPARENT, 18 + i * 3, Color(_rar.glow, glow_a / (i + 1)), 3)
		draw_style_box(g, r.grow(2 + i * 3))
	if show_back:
		_draw_back(r)
		return
	# body: dark gradient tinted by rarity
	draw_style_box(UITheme.box(Color("0d1015"), 16), r)
	var grad_top: Color = _rar.b.darkened(0.25)
	for i in 24:
		var y := SIZE.y * i / 24.0
		var c: Color = grad_top.lerp(Color("090b0f"), float(i) / 24.0)
		c.a = 0.85
		draw_rect(Rect2(6, maxf(6, y), SIZE.x - 12, SIZE.y / 24.0 + 1), c)
	if team_color.a > 0:
		draw_rect(Rect2(6, 6, SIZE.x - 12, 5), team_color)
	# metallic frame
	# star frames and hovered frames glow (HDR > 1 feeds the bloom)
	var hdr := 1.0 + _hover * 0.35 + (0.25 if _rar.id in ["icon", "legend"] else 0.0)
	var rim: Color = _rar.a * hdr
	rim.a = 1.0
	var frame := UITheme.box(Color.TRANSPARENT, 16, rim, 3)
	draw_style_box(frame, r)
	draw_style_box(UITheme.box(Color.TRANSPARENT, 13, Color(_rar.a, 0.25), 1), r.grow(-6))
	# header: OVR + role + nationality
	var ovr := str(int(round(shown_ovr)))
	draw_string(UITheme.display, Vector2(18, 48), ovr, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, _rar.a)
	draw_string(UITheme.display, Vector2(18 + UITheme.display.get_string_size(ovr, 0, -1, 44).x + 6, 46), "OVR", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(_rar.a, 0.75))
	var role: String = player.role
	var chip_col: Color = UITheme.ROLE_COLORS.get(role, UITheme.SILVER)
	var chip_txt: String = UITheme.ROLE_SHORT.get(role, role)
	var cw := UITheme.display.get_string_size(chip_txt, 0, -1, 14).x + 18
	draw_style_box(UITheme.box(Color(chip_col, 0.18), 6, chip_col, 1), Rect2(SIZE.x - 18 - cw, 18, cw, 24))
	draw_string(UITheme.display, Vector2(SIZE.x - 18 - cw + 9, 36), chip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, chip_col)
	var nat: String = player.get("nationality", "India").to_upper()
	draw_string(UITheme.body, Vector2(SIZE.x - 18 - cw - 8 - UITheme.body.get_string_size(nat, 0, -1, 11).x, 35), nat, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UITheme.MUTED)
	# rarity ribbon
	var rib: String = _rar.name
	draw_style_box(UITheme.box(Color(_rar.b, 0.95), 4, _rar.a, 1), Rect2(16, 254, UITheme.display.get_string_size(rib, 0, -1, 11).x + 16, 20))
	draw_string(UITheme.display, Vector2(24, 269), rib, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, _rar.a)
	# name plate
	var name_size := 24 if player.name.length() < 18 else 20
	draw_string(UITheme.display, Vector2(18, 304), player.name.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 36, name_size, UITheme.TEXT)
	var sub := "%s · %s" % [player.get("style", ""), _short_bowl(player.get("bowl", ""))]
	draw_string(UITheme.body, Vector2(18, 324), sub, HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 36, 12, UITheme.MUTED)
	# stat bars
	var stats := [["BAT", player.batting, UITheme.CYAN], ["BOWL", player.bowling, Color("ff7a45")], ["FIELD", player.fielding, UITheme.GREEN]]
	for i in stats.size():
		var y := 344 + i * 22
		draw_string(UITheme.display, Vector2(18, y + 12), stats[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.MUTED)
		var bar := Rect2(70, y + 2, SIZE.x - 130, 9)
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.07), 4), bar)
		var w := bar.size.x * clampf(stats[i][1] / 100.0, 0, 1) * _bars
		if w > 2: draw_style_box(UITheme.box(stats[i][2], 4), Rect2(bar.position, Vector2(w, bar.size.y)))
		draw_string(UITheme.display, Vector2(SIZE.x - 50, y + 12), str(int(stats[i][1] * _bars)), HORIZONTAL_ALIGNMENT_RIGHT, 32, 14, UITheme.TEXT)
	# key attributes (two strongest relevant)
	var keys := _key_attributes()
	var x := 18.0
	for k in keys:
		var txt := "%s %d" % [k[0], k[1]]
		var w := UITheme.display.get_string_size(txt, 0, -1, 12).x + 14
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.05), 5, Color(1, 1, 1, 0.1), 1), Rect2(x, 410, w, 20))
		draw_string(UITheme.display, Vector2(x + 7, 425), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UITheme.SILVER)
		x += w + 6
	var price := CricketRules.format_currency(player.price)
	draw_string(UITheme.display, Vector2(SIZE.x - 18 - 140, 425), price, HORIZONTAL_ALIGNMENT_RIGHT, 140, 14, UITheme.GOLD)
	if selected:
		draw_style_box(UITheme.box(Color.TRANSPARENT, 16, UITheme.GOLD_LIGHT, 4), r)

func _short_bowl(s: String) -> String:
	return s.replace("Occasional ", "Occ. ").replace("No regular bowling style", "Doesn't bowl").replace("Right-arm", "RA").replace("Left-arm", "LA")

func _key_attributes() -> Array:
	var p := player
	var cands: Array
	match p.role:
		"Bowler": cands = [["ACC", p.accuracy], ["PACE", p.pace], ["SPIN", p.spin], ["SWING", p.swing], ["DEATH", p.deathBowling], ["VAR", p.variation]]
		"Wicketkeeper": cands = [["KEEP", p.wicketkeeping], ["TIME", p.timing], ["POWER", p.power], ["TECH", p.technique]]
		"All-rounder": cands = [["POWER", p.power], ["TIME", p.timing], ["ACC", p.accuracy], ["VAR", p.variation]]
		_: cands = [["TIME", p.timing], ["POWER", p.power], ["TECH", p.technique], ["SHOT", p.shotSelection], ["CLUTCH", p.pressureHandling]]
	cands.sort_custom(func(a, b): return a[1] > b[1])
	return cands.slice(0, 2)

## Shaders are compiled once and shared by every card (compiling a new one
## per card cost ~15 ms and stuttered each new auction lot).
static var _radial_shader: Shader
static var _fade_mat: ShaderMaterial

func _radial_material(c: Color) -> ShaderMaterial:
	if _radial_shader == null:
		_radial_shader = Shader.new()
		_radial_shader.code = "shader_type canvas_item; uniform vec4 c : source_color; void fragment(){ float d = distance(UV, vec2(0.5, 0.45)); COLOR = vec4(mix(c.rgb, vec3(0.02,0.04,0.09), smoothstep(0.0, 0.75, d)), 1.0); }"
	var m := ShaderMaterial.new()
	m.shader = _radial_shader
	m.set_shader_parameter("c", c.darkened(0.35))
	return m

func _bottom_fade_material() -> ShaderMaterial:
	if _fade_mat == null:
		var sh := Shader.new()
		sh.code = "shader_type canvas_item; void fragment(){ COLOR = vec4(0.03,0.05,0.1, smoothstep(0.55, 1.0, UV.y) * 0.95); }"
		_fade_mat = ShaderMaterial.new()
		_fade_mat.shader = sh
	return _fade_mat

func _make_sparkles() -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.amount = 14
	p.lifetime = 2.2
	p.position = SIZE / 2
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(SIZE.x / 2 - 10, SIZE.y / 2 - 10, 0)
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 1.0; pm.scale_max = 2.5
	pm.color = _rar.a
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0)); ramp.add_point(0.3, Color(1, 1, 1, 1)); ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new(); gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.texture = _dot_texture()
	return p

static var _dot: Texture2D
static func _dot_texture() -> Texture2D:
	if _dot: return _dot
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1)); g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g; t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5); t.fill_to = Vector2(1, 0.5)
	t.width = 16; t.height = 16
	_dot = t
	return t
