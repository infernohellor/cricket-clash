class_name StageBanner
extends Control
## Broadcast "stage card" for tournament moments (QUALIFIED, PLAYOFFS, THE
## FINAL, match intros): a dark band wipes across between crimson rules, the
## title lands, the teams fade in, then the band wipes away. Purely visual:
## never blocks input and removes itself.

signal done

const IN := 0.35
const OUT := 0.35

var eyebrow := ""
var title := ""
var teams: Array = []     # team indices shown side by side
var pairs: Array = []     # [[home, away], ...] shown as "A  VS  B"
var footer := ""
var hold := 2.2
var accent := UITheme.GOLD
var sound := "impact"
var _t := 0.0
var _content: VBoxContainer
var _title: Label

static func show_on(parent: Control, opts: Dictionary) -> StageBanner:
	var b := StageBanner.new()
	for k in opts: b.set(k, opts[k])
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.z_index = 45
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(b)
	return b

## Seconds on screen.
func length() -> float: return (IN + hold + OUT) / FX.spd()

func _ready() -> void:
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	_content = W.vbox(12)
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(_content)
	if eyebrow != "":
		_content.add_child(UITheme.label(eyebrow.to_upper(), 18, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 4), HORIZONTAL_ALIGNMENT_CENTER))
	_title = UITheme.label(title.to_upper(), 112, UITheme.TEXT, UITheme.heading(700), HORIZONTAL_ALIGNMENT_CENTER)
	_title.add_theme_constant_override("shadow_offset_y", 6)
	_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_content.add_child(_title)
	for p in pairs:
		var row := W.hbox(26)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(_chip(int(p[0])))
		row.add_child(UITheme.label("VS", 26, accent * 1.25, UITheme.heading(700)))
		row.add_child(_chip(int(p[1])))
		_content.add_child(row)
	# two teams per row so long franchise names fit on small laptops
	for r in range(0, teams.size(), 2):
		var row := W.hbox(40)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for i in teams.slice(r, r + 2): row.add_child(_chip(int(i)))
		_content.add_child(row)
	if footer != "":
		_content.add_child(UITheme.label(footer, 17, UITheme.MUTED, null, HORIZONTAL_ALIGNMENT_CENTER))
	_content.modulate.a = 0.0
	if sound != "": AudioManager.play(sound, 1.0, -3.0)

func _chip(i: int) -> Control:
	var h := W.hbox(12)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ts: Array = Game.state.teams
	if i < 0 or i >= ts.size(): return h
	var t: Dictionary = ts[i]
	var crest := W.crest(String(t.get("abbreviation", "")), Color(t.color), 42)
	h.add_child(crest)
	var l := UITheme.label(String(t.name).to_upper(), 30, UITheme.TEXT, UITheme.heading(700))
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	return h

static func _ease(x: float) -> float: return 1.0 - pow(1.0 - clampf(x, 0, 1), 3.0)

func _process(d: float) -> void:
	_t += d * FX.spd()
	if _t >= IN + hold + OUT:
		done.emit()
		queue_free()
		return
	var show := clampf((_t - IN * 0.6) / 0.25, 0, 1) * (1.0 - clampf((_t - IN - hold) / (OUT * 0.6), 0, 1))
	_content.modulate.a = show
	_title.pivot_offset = _title.size / 2
	_title.scale = Vector2.ONE * lerpf(1.22, 1.0, _ease((_t - IN * 0.6) / 0.35))
	queue_redraw()

func _draw() -> void:
	var enter := _ease(_t / IN)
	var leave := clampf((_t - IN - hold) / OUT, 0, 1)
	leave *= leave
	var fade := enter * (1.0 - leave)
	# (the canvas is linear HDR: a few % of light left behind the band shows
	# as ~25 % on screen, so the band is close to opaque)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45 * fade))
	var h := maxf(280.0, _content.size.y + 110.0)
	var y := (size.y - h) / 2
	var x0 := size.x * leave
	var x1 := size.x * enter
	if x1 - x0 < 1.0: return
	draw_rect(Rect2(x0, y, x1 - x0, h), Color(0.035, 0.043, 0.063, 0.99))
	draw_rect(Rect2(x0, y - 5, x1 - x0, 5), Color(accent.r * 1.3, accent.g * 1.3, accent.b * 1.3))
	draw_rect(Rect2(x0, y + h, x1 - x0, 2), Color(accent, 0.7))
	# a soft light sweep across the band once it has landed
	var sw := clampf((_t - IN) / 0.9, 0, 1)
	if sw > 0.0 and sw < 1.0:
		var sx := lerpf(x0 - 200, x1 + 200, sw)
		var a := 0.03 * (1.0 - absf(sw - 0.5) * 2.0)
		var w := 140.0
		for side in [-1.0, 1.0]:
			var xa := clampf(sx, x0, x1)
			var xb := clampf(sx + side * w, x0, x1)
			if absf(xb - xa) < 1.0: continue
			var c0 := Color(1, 0.85, 0.88, a)
			var c1 := Color(1, 0.85, 0.88, 0.0)
			draw_polygon(PackedVector2Array([Vector2(xa, y), Vector2(xb, y), Vector2(xb, y + h), Vector2(xa, y + h)]), PackedColorArray([c0, c1, c1, c0]))
