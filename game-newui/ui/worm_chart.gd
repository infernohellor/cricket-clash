class_name WormChart
extends Control
## Runs against balls for both innings ("the worm"), wickets marked, with the
## target line in a chase.

var total_balls := 30
var series: Array = []      # [{color, name, points: [[balls, runs, wicket]]}]
var target := 0

func set_data(p_total: int, p_series: Array, p_target := 0) -> void:
	total_balls = maxi(6, p_total)
	series = p_series
	target = p_target
	queue_redraw()

func _draw() -> void:
	var f := UITheme.display
	var r := Rect2(40, 10, size.x - 52, size.y - 40)
	var top := 12
	for s in series:
		for p in s.points: top = maxi(top, int(p[1]))
	top = maxi(top, target)
	var step := 5
	for c in [5, 10, 20, 25, 50, 100]:
		step = c
		if top / float(c) <= 4.2: break
	var ymax := float(ceili((top + 0.5) / step) * step)
	var at := func(b: float, v: float) -> Vector2: return Vector2(r.position.x + r.size.x * b / total_balls, r.end.y - r.size.y * v / ymax)
	var v := 0
	while v <= ymax:
		var y: float = at.call(0, v).y
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(1, 1, 1, 0.14 if v == 0 else 0.07), 1)
		draw_string(f, Vector2(0, y + 5), str(v), HORIZONTAL_ALIGNMENT_RIGHT, 32, 14, UITheme.MUTED)
		v += step
	var overs := total_balls / 6
	var every := 1 if overs <= 5 else (2 if overs <= 10 else 5)
	for o in range(every, overs + 1, every):
		draw_string(f, Vector2(at.call(o * 6, 0).x - 20, size.y - 8), str(o), HORIZONTAL_ALIGNMENT_CENTER, 40, 14, UITheme.MUTED)
	if target > 0:
		var ty: float = at.call(0, target).y
		draw_dashed_line(Vector2(r.position.x, ty), Vector2(r.end.x, ty), Color(UITheme.GOLD_LIGHT, 0.8), 1.5, 7.0)
	for s in series:
		var pts := PackedVector2Array([at.call(0, 0)])
		for p in s.points: pts.append(at.call(p[0], p[1]))
		var col := Color(s.color).lightened(0.3)
		if pts.size() > 1:
			draw_polyline(pts, Color(0, 0, 0, 0.5), 6.0, true)
			draw_polyline(pts, col, 3.0, true)
		for p in s.points:
			if p[2]:
				var q: Vector2 = at.call(p[0], p[1])
				draw_circle(q, 6.5, Color(0.033, 0.039, 0.054))
				draw_circle(q, 5.0, UITheme.RED)
		draw_circle(pts[-1], 4.5, col)
