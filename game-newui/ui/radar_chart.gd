class_name RadarChart
extends Control
## Six-axis attribute radar (original player-radar-chart.tsx values), grows in.

var values: Array = []   # [{label, value}]
var color := UITheme.GOLD
var overall := 0
var grow := 0.0

func setup(p: Dictionary, c: Color) -> RadarChart:
	values = CricketRules.radar_values(p)
	overall = CricketRules.calculate_player_overall(p)
	color = c
	custom_minimum_size = Vector2(360, 330)
	return self

func play(delay := 0.0) -> void:
	grow = 0.0
	create_tween().tween_property(self, "grow", 1.0, 0.9 / Settings.animation_speed).set_delay(delay).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _process(_d: float) -> void:
	queue_redraw()

func _pt(i: int, scale: float, radius: float, center: Vector2) -> Vector2:
	var a := -PI / 2 + i * PI / 3
	return center + Vector2(cos(a), sin(a)) * radius * scale

func _draw() -> void:
	if values.is_empty(): return
	var c := size / 2 + Vector2(0, 6)
	var radius := minf(size.x, size.y) * 0.34
	for s in [0.25, 0.5, 0.75, 1.0]:
		var ring := PackedVector2Array()
		for i in 7: ring.append(_pt(i % 6, s, radius, c))
		draw_polyline(ring, Color(1, 1, 1, 0.08 if s < 1.0 else 0.18), 1.0, true)
	for i in 6: draw_line(c, _pt(i, 1.0, radius, c), Color(1, 1, 1, 0.08), 1.0, true)
	var poly := PackedVector2Array()
	for i in 6: poly.append(_pt(i, values[i].value / 100.0 * grow, radius, c))
	if grow > 0.02:
		draw_colored_polygon(poly, Color(color, 0.22))
		var outline := poly.duplicate(); outline.append(poly[0])
		draw_polyline(outline, color * 1.25, 2.5, true)
		for p in poly: draw_circle(p, 4.5, color * 1.4)
	for i in 6:
		var a := -PI / 2 + i * PI / 3
		var lp := c + Vector2(cos(a), sin(a)) * (radius + 30)
		var text := "%s %d" % [values[i].label, int(values[i].value * minf(1.0, grow))]
		var w := UITheme.display.get_string_size(text, 0, -1, 13).x
		draw_string(UITheme.display, lp - Vector2(w / 2, -5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.SILVER)
	draw_string(UITheme.display, c + Vector2(-40, 12), str(int(overall * minf(1.0, grow))), HORIZONTAL_ALIGNMENT_CENTER, 80, 34, Color(1.3, 0.42, 0.49))
