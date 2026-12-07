class_name FX
extends RefCounted
## Shared animation + effect helpers so every screen moves the same way.

static func spd() -> float:
	return Settings.animation_speed

## Screen/element shake. Works on any CanvasItem with a position.
static func shake(node: CanvasItem, strength := 12.0, duration := 0.35) -> void:
	if not Settings.visual_effects or not is_instance_valid(node): return
	var origin: Vector2 = node.get_meta("shake_origin", node.position)
	node.set_meta("shake_origin", origin)
	var t := node.create_tween()
	var steps := 8
	for i in steps:
		var falloff := 1.0 - float(i) / steps
		t.tween_property(node, "position", origin + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * falloff, duration / steps)
	t.tween_property(node, "position", origin, duration / steps)
	t.finished.connect(func(): if is_instance_valid(node): node.remove_meta("shake_origin"))

## Full-screen colour flash on `parent` (fades out).
static func flash(parent: Node, color := Color(1, 1, 1, 0.6), duration := 0.45) -> void:
	if not Settings.visual_effects: return
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(r)
	var t := r.create_tween()
	t.tween_property(r, "modulate:a", 0.0, duration).set_ease(Tween.EASE_OUT)
	t.finished.connect(r.queue_free)

## Pop a control: quick overshoot scale.
static func pop(c: Control, amount := 1.25, duration := 0.35) -> void:
	c.pivot_offset = c.size / 2
	c.scale = Vector2.ONE * amount
	c.create_tween().tween_property(c, "scale", Vector2.ONE, duration / spd()).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

## Fade + slide a control in from an offset.
static func slide_in(c: Control, from := Vector2(0, 40), delay := 0.0, duration := 0.5) -> void:
	if not Settings.visual_effects: from = Vector2.ZERO   # reduced motion: fade only
	var target := c.position
	c.position = target + from
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel()
	t.tween_property(c, "position", target, duration / spd()).set_delay(delay / spd()).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, duration * 0.7 / spd()).set_delay(delay / spd())

## Count a label up/down to a number.
static func count_to(l: Label, from: float, to: float, duration := 0.6, fmt := "%d") -> void:
	stop_count(l)
	var tw := l.create_tween()
	l.set_meta("count_tween", tw)
	tw.tween_method(func(v: float): l.text = fmt % int(round(v)), from, to, duration / spd()).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)

## One-shot particle burst. kind: "sparks" (fast radial), "confetti" (falling), "embers" (rising)
static func burst(parent: Node, pos: Vector2, color := Color(1.6, 0.51, 0.61), amount := 60, kind := "sparks") -> void:
	if not Settings.visual_effects: return
	var p := GPUParticles2D.new()
	p.one_shot = true
	p.amount = maxi(4, amount / 3) if Settings.low() else amount
	p.explosiveness = 0.95 if kind != "embers" else 0.6
	p.lifetime = 1.1 if kind == "sparks" else 2.2
	p.position = pos
	p.z_index = 50
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0)
	pm.spread = 180.0 if kind == "sparks" else 70.0
	match kind:
		"sparks":
			pm.initial_velocity_min = 260; pm.initial_velocity_max = 620
			pm.gravity = Vector3(0, 420, 0)
			pm.damping_min = 120; pm.damping_max = 220
			pm.scale_min = 1.0; pm.scale_max = 3.0
		"confetti":
			pm.initial_velocity_min = 300; pm.initial_velocity_max = 700
			pm.gravity = Vector3(0, 520, 0)
			pm.angular_velocity_min = -400; pm.angular_velocity_max = 400
			pm.scale_min = 3.0; pm.scale_max = 6.0
			pm.hue_variation_min = -0.5; pm.hue_variation_max = 0.5
		_:
			pm.initial_velocity_min = 40; pm.initial_velocity_max = 160
			pm.gravity = Vector3(0, -60, 0)
			pm.scale_min = 1.0; pm.scale_max = 2.5
	var ramp := Gradient.new()
	ramp.set_color(0, color); ramp.set_color(1, Color(color.r, color.g, color.b, 0))
	var gt := GradientTexture1D.new(); gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.texture = PlayerCard._dot_texture() if kind != "confetti" else _square()
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)

static var _sq: Texture2D
static func _square() -> Texture2D:
	if _sq: return _sq
	var img := Image.create(6, 3, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_sq = ImageTexture.create_from_image(img)
	return _sq

## Rotating light-ray burst behind something (star reveals). Returns the node.
static func rays(parent: Control, center: Vector2, radius := 320.0, color := Color(1, 0.8, 0.35), intensity := 1.0) -> ColorRect:
	var r := ColorRect.new()
	r.size = Vector2(radius, radius) * 2
	r.position = center - Vector2(radius, radius)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/rays.gdshader")
	m.set_shader_parameter("ray_color", color)
	m.set_shader_parameter("intensity", intensity)
	r.material = m
	parent.add_child(r)
	return r

## Big animated caption ("SIX!", "WICKET!") that punches in and fades.
static func caption(parent: Control, text: String, color: Color, size := 140, hold := 0.7) -> Label:
	var l := UITheme.label(text, size, color, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_constant_override("outline_size", 22)
	l.add_theme_color_override("font_outline_color", Color(0.017, 0.02, 0.027, 0.8))
	l.add_theme_constant_override("shadow_offset_y", 8)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	l.size = Vector2(parent.size.x, size * 1.4)
	l.position = Vector2(0, parent.size.y / 2 - l.size.y / 2)
	l.pivot_offset = l.size / 2
	l.scale = Vector2(2.6, 2.6)
	l.modulate.a = 0
	var t := l.create_tween()
	t.set_parallel()
	t.tween_property(l, "scale", Vector2.ONE, 0.32 / spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 1.0, 0.12 / spd())
	t.chain().tween_interval(hold / spd())
	t.chain().tween_property(l, "modulate:a", 0.0, 0.3 / spd())
	t.parallel().tween_property(l, "scale", Vector2(1.15, 1.15), 0.3 / spd())
	t.finished.connect(l.queue_free)
	return l

## Draw every effect once, hidden under an opaque cover, so the GPU prepares
## its pipelines (and big caption glyphs) before play instead of stalling on
## the first SOLD, confetti or card. Takes a few frames.
static func warm_up(parent: Control) -> void:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(host)
	var stars := PlayerDB.all().filter(func(p): return p.f1)
	if stars.size():
		var c := PlayerCard.create(stars[0])
		c.position = Vector2(200, 200)
		host.add_child(c)
	burst(host, Vector2(600, 400), Color(1.6, 0.51, 0.61), 20, "sparks")
	burst(host, Vector2(700, 400), Color(1.6, 0.51, 0.61), 20, "embers")
	confetti(host, [UITheme.GOLD, Color.WHITE], 30)
	caption(host, "GO! SOLD 0123456789 MS", Color(1.4, 0.45, 0.53), 110, 0.1)
	caption(host, "GO!", Color(0.4, 2.0, 0.7), 170, 0.1)
	var fr := frosted(host)
	set_frost(fr, 0.5)
	var cover := ColorRect.new()
	cover.color = Color(0.036, 0.043, 0.058, 1)
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(cover)
	for i in 4: await parent.get_tree().process_frame
	host.queue_free()

## Full-screen frosted-glass dimmer (blurs what is behind it). On "low"
## graphics it is a plain navy dim: no screen copy, no blur.
static func frosted(parent: Control) -> ColorRect:
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Settings.low():
		dim.color = Color(0.033, 0.039, 0.054, 0.0)
	else:
		var bb := BackBufferCopy.new()
		bb.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
		parent.add_child(bb)
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/frosted.gdshader")
		dim.material = m
	parent.add_child(dim)
	return dim

static func set_frost(dim: ColorRect, v: float) -> void:
	if dim.material is ShaderMaterial: (dim.material as ShaderMaterial).set_shader_parameter("amount", v)
	else: dim.color.a = 0.9 * v

## Cancel a running count_to on this label (call before setting final text).
static func stop_count(l: Label) -> void:
	if not l.has_meta("count_tween"): return
	var old = l.get_meta("count_tween")
	if old is Tween and old.is_valid(): old.kill()
	l.remove_meta("count_tween")

## Confetti rain from the top edge of `parent` in the given colours.
static func confetti(parent: Control, colors: Array, amount := 180) -> void:
	if not Settings.visual_effects: return
	var p := GPUParticles2D.new()
	p.one_shot = true
	p.amount = maxi(10, amount / 3) if Settings.low() else amount
	p.lifetime = 4.0
	p.explosiveness = 0.75
	p.position = Vector2(parent.size.x / 2, -20)
	p.z_index = 30
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(parent.size.x / 2, 10, 0)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 25.0
	pm.initial_velocity_min = 120; pm.initial_velocity_max = 320
	pm.gravity = Vector3(0, 260, 0)
	pm.damping_min = 20; pm.damping_max = 60
	pm.angular_velocity_min = -360; pm.angular_velocity_max = 360
	pm.angle_min = -180; pm.angle_max = 180
	pm.scale_min = 1.6; pm.scale_max = 3.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array()
	g.colors = PackedColorArray()
	for i in colors.size(): g.add_point(float(i) / maxi(1, colors.size() - 1), colors[i])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE); fade.add_point(0.8, Color.WHITE); fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	p.texture = _square()
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
