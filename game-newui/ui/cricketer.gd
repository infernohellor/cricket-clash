class_name Cricketer
extends RefCounted
## Draws one small articulated cricketer (team kit, cap or helmet, pads, bat)
## on any CanvasItem. Everything is built from a few joints, so a run, a
## bowling action, a drive or a celebration is just a set of angles.
##
## foot: where the figure stands on screen; h: height in pixels.
## Angles are in radians from straight down; positive swings to screen right.

const SKINS := [Color("8d5a3b"), Color("a8714a"), Color("c08a5e"), Color("74462c"), Color("b57a50")]

static func skin_of(n: String) -> Color:
	return SKINS[absi(n.hash()) % SKINS.size()]

static func _v(a: float, l: float) -> Vector2:
	return Vector2(sin(a), cos(a)) * l

## opts: name, role ("fielder" | "keeper" | "batter" | "bowler" | "umpire"),
## face (-1 left, 1 right), t (seconds), k (0..1 progress of the action),
## left (left-handed), lit (extra brightness), fade (alpha)
static func draw(ci: CanvasItem, foot: Vector2, h: float, kit: Color, pose: String, opts := {}) -> void:
	var role: String = opts.get("role", "fielder")
	var t: float = opts.get("t", 0.0)
	var k: float = clampf(opts.get("k", 0.0), 0.0, 1.0)
	var f: float = opts.get("face", 1.0)
	var skin := skin_of(opts.get("name", ""))
	var top := kit
	var legs := kit.darkened(0.28)
	var cap := kit.darkened(0.45)
	var pads := false
	if role == "umpire":
		top = Color(0.93, 0.93, 0.95); legs = Color(0.111, 0.132, 0.18); cap = Color(0.95, 0.95, 0.95)
	elif role == "batter" or role == "keeper": pads = true
	# ---- pose
	var lift := 0.0               # body raised off the ground
	var crouch := 0.0             # hips lowered
	var lean := 0.0               # trunk lean
	var lt := -0.14; var lk := 0.0   # left thigh, left knee bend
	var rt := 0.14; var rk := 0.0
	var la := -0.35; var le := 0.2   # left upper arm, elbow bend
	var ra := 0.35; var re := -0.2
	var bat := INF                # bat angle (INF = no bat)
	var prone := false
	var wave := sin(t * 2.1 + foot.x * 0.05)
	match pose:
		"idle":
			la += wave * 0.04; ra -= wave * 0.04
			if role == "batter": bat = 0.25 * f
		"ready":                  # fielder walking in, hands low
			crouch = 0.07 + wave * 0.012; lean = 0.12 * f
			lt = -0.38; lk = 0.3; rt = 0.38; rk = -0.3
			la = 0.15; le = 0.7; ra = 0.45; re = 0.5
		"keep":
			crouch = 0.15 + wave * 0.01; lt = -0.62; lk = 0.5; rt = 0.62; rk = -0.5
			la = -0.28; le = 0.6; ra = 0.28; re = -0.6
		"run":
			var s := sin(t * 15.0)
			lean = 0.22 * f; lift = absf(s) * 0.03
			lt = s * 0.85; lk = -f * (0.35 + 0.5 * maxf(0, -s * f)); rt = -s * 0.85; rk = -f * (0.35 + 0.5 * maxf(0, s * f))
			la = -s * 0.8; le = f * 1.2; ra = s * 0.8; re = f * 1.2
			if role == "batter": bat = 0.9 * f + s * 0.4
		"bowl":                   # gather, over the shoulder, follow through
			var jump := sin(clampf(k / 0.45, 0, 1) * PI)
			lift = jump * 0.12
			var arm := lerpf(0.4, TAU + 0.5, clampf((k - 0.1) / 0.75, 0, 1))
			ra = -arm; re = 0.05
			la = lerpf(PI * 0.95, 0.5, clampf((k - 0.15) / 0.5, 0, 1)); le = 0.2
			lean = lerpf(-0.12, 0.3, k)
			lt = lerpf(-0.7, 0.35, k); lk = 0.35 * (1 - k); rt = lerpf(0.5, -0.5, k); rk = -0.5 * k
		"stance":
			crouch = 0.07; lean = 0.16 * f
			lt = -0.22; lk = 0.28; rt = 0.22; rk = -0.12
			la = 0.35 * f; le = 0.5 * f; ra = 0.55 * f; re = 0.35 * f
			bat = 0.35 * f + sin(t * 5.0) * 0.06
		"swing":                  # backlift -> contact -> follow through
			var e := 1.0 - pow(1.0 - k, 2.2)
			var ang := lerpf(-2.1, 2.55, e) * f
			crouch = 0.05; lean = lerpf(-0.1, 0.28, e) * f
			lt = -0.35; lk = 0.25; rt = 0.4; rk = -0.1
			la = ang * 0.75; le = ang * 0.12; ra = ang * 0.8; re = ang * 0.08
			bat = ang
		"defend":
			crouch = 0.09; lean = 0.26 * f
			lt = 0.5 * f; lk = -0.45 * f; rt = -0.3 * f; rk = 0.1
			la = 0.5 * f; le = 0.4 * f; ra = 0.6 * f; re = 0.3 * f
			bat = 0.15 * f
		"throw":
			lean = 0.2 * f; ra = lerpf(-2.6, 1.0, k) * f; re = 0.3 * f; la = 1.0 * f; lt = -0.45; rt = 0.45
		"catch":
			lift = 0.05 * sin(k * PI); la = PI * 0.86; le = -0.35; ra = -PI * 0.86; re = 0.35; lt = -0.25; rt = 0.25
		"dive":
			prone = true
		"cheer":
			lift = absf(sin(t * 7.0)) * 0.13
			la = PI * 0.82 + sin(t * 9.0) * 0.12; ra = -PI * 0.82 - sin(t * 9.0) * 0.12
			lt = -0.25; lk = 0.3; rt = 0.25; rk = -0.3
			if role == "batter": bat = -2.7 * f
		"dejected":
			lean = 0.22 * f; la = 0.1; ra = 0.2; le = 0.1; re = 0.1
			if role == "batter": bat = 0.5 * f
		"six":
			la = PI * 0.93; ra = -PI * 0.93
		"four":
			la = -0.3; ra = -PI * 0.5 + sin(t * 9.0) * 0.45; re = 0.1
		"wide":
			la = -PI * 0.5; ra = PI * 0.5; le = 0; re = 0
		"noball":
			la = -0.3; ra = PI * 0.5; re = 0
		"out":
			ra = PI * 0.96; re = 0; la = -0.2
	var fade: float = opts.get("fade", 1.0)
	var lw := maxf(2.0, h * 0.105)
	# floodlit ground: several soft shadows
	for sh in [Vector2(-0.34, -0.03), Vector2(0.34, -0.03), Vector2(0.0, 0.02)]:
		_shadow(ci, foot + Vector2(sh.x * 0.5, sh.y) * h, Vector2(h * 0.3, h * 0.075), 0.2 * fade * (1.0 - lift * 3.0))
	if prone:
		_prone(ci, foot, h, kit, legs, skin, cap, f, fade, lw)
		return
	var base := foot - Vector2(0, lift * h)
	var hip := base - Vector2(-lean * 0.03 * h, (0.46 - crouch) * h)
	var neck := hip + Vector2(sin(lean) * 0.36, -cos(lean) * 0.34) * h
	var head := neck + Vector2(sin(lean) * 0.11 + f * 0.015, -0.105) * h
	var hipw := 0.05 * h
	var shw := 0.1 * h
	# far limbs, body, near limbs (a thin dark rim keeps them readable on grass)
	var far_leg := [hip + Vector2(-hipw * f, 0), (lt if f > 0 else rt), (lk if f > 0 else rk)]
	var near_leg := [hip + Vector2(hipw * f, 0), (rt if f > 0 else lt), (rk if f > 0 else lk)]
	var sl := neck + Vector2(-shw, 0.035 * h)
	var sr := neck + Vector2(shw, 0.035 * h)
	var hands := []
	_leg(ci, far_leg, h, lw, legs.darkened(0.18), pads, fade)
	if f > 0: hands.append(_arm(ci, sl, la, le, h, lw * 0.78, top.darkened(0.16), skin, role, fade))
	else: hands.append(_arm(ci, sr, ra, re, h, lw * 0.78, top.darkened(0.16), skin, role, fade))
	_leg(ci, near_leg, h, lw, legs, pads, fade)
	# trunk
	var body := PackedVector2Array([neck + Vector2(-shw, 0), neck + Vector2(shw, 0), hip + Vector2(hipw * 1.5, 0), hip + Vector2(-hipw * 1.5, 0)])
	var rim := PackedVector2Array()
	var mid := (neck + hip) / 2
	for q in body: rim.append(mid + (q - mid) * 1.16)
	ci.draw_colored_polygon(rim, Color(0, 0, 0, 0.45 * fade))
	ci.draw_circle(neck + Vector2(0, 0.03 * h), shw * 0.95, Color(top, fade))
	ci.draw_colored_polygon(body, Color(top, fade))
	ci.draw_line(neck + Vector2(shw * 0.55 * f, 0.02 * h), hip + Vector2(hipw * f, 0), Color(top.lightened(0.22), 0.7 * fade), lw * 0.35, true)
	if f > 0: hands.append(_arm(ci, sr, ra, re, h, lw * 0.82, top, skin, role, fade))
	else: hands.append(_arm(ci, sl, la, le, h, lw * 0.82, top, skin, role, fade))
	# head
	var hr := 0.082 * h
	ci.draw_circle(head, hr + 1.2, Color(0, 0, 0, 0.45 * fade))
	ci.draw_circle(head, hr, Color(skin, fade))
	if role == "umpire":
		ci.draw_line(head + Vector2(-hr * 1.5, -hr * 0.35), head + Vector2(hr * 1.5, -hr * 0.35), Color(cap, fade), hr * 0.45, true)
		ci.draw_circle(head + Vector2(0, -hr * 0.6), hr * 0.8, Color(cap, fade))
	elif pads:
		ci.draw_circle(head + Vector2(-f * hr * 0.1, -hr * 0.28), hr * 1.05, Color(cap, fade))
		ci.draw_circle(head + Vector2(f * hr * 0.42, hr * 0.28), hr * 0.5, Color(skin, fade))
		ci.draw_line(head + Vector2(f * hr * 0.1, hr * 0.1), head + Vector2(f * hr * 1.1, hr * 0.12), Color(0.75, 0.78, 0.82, fade), maxf(1.0, hr * 0.18), true)
	else:
		ci.draw_arc(head, hr * 0.8, PI, TAU, 12, Color(cap, fade), hr * 0.7, true)
		ci.draw_line(head + Vector2(0, -hr * 0.25), head + Vector2(f * hr * 1.5, -hr * 0.15), Color(cap, fade), maxf(1.5, hr * 0.3), true)
	# bat
	if bat < 100.0 and hands.size() == 2:
		var grip: Vector2 = (hands[0] + hands[1]) / 2 if pose in ["stance", "swing", "defend"] else hands[1]
		var d := _v(bat, 1.0)
		ci.draw_line(grip - d * 0.06 * h, grip + d * 0.1 * h, Color(0.12, 0.12, 0.14, fade), maxf(1.5, lw * 0.42), true)
		ci.draw_line(grip + d * 0.1 * h, grip + d * 0.4 * h, Color(0.3, 0.22, 0.12, fade), lw * 0.95, true)
		ci.draw_line(grip + d * 0.11 * h, grip + d * 0.39 * h, Color(0.9, 0.76, 0.5, fade), lw * 0.72, true)

static func _leg(ci: CanvasItem, leg: Array, h: float, lw: float, col: Color, pads: bool, fade: float) -> void:
	var a: Vector2 = leg[0]
	var kn: Vector2 = a + _v(leg[1], 0.235 * h)
	var an: Vector2 = kn + _v(leg[1] + leg[2], 0.235 * h)
	ci.draw_polyline(PackedVector2Array([a, kn, an]), Color(0, 0, 0, 0.4 * fade), lw + 2.0, true)
	ci.draw_polyline(PackedVector2Array([a, kn, an]), Color(col, fade), lw, true)
	if pads:
		ci.draw_line(kn - (an - kn) * 0.25, an, Color(0.95, 0.95, 0.93, fade), lw * 1.15, true)
	ci.draw_line(an - Vector2(lw * 0.3, 0), an + Vector2(lw * 0.5, 0), Color(0.96, 0.96, 0.98, fade), lw * 0.6, true)

static func _arm(ci: CanvasItem, s: Vector2, a: float, e: float, h: float, lw: float, sleeve: Color, skin: Color, role: String, fade: float) -> Vector2:
	var el := s + _v(a, 0.16 * h)
	var ha := el + _v(a + e, 0.16 * h)
	ci.draw_polyline(PackedVector2Array([s, el, ha]), Color(0, 0, 0, 0.4 * fade), lw + 2.0, true)
	ci.draw_line(el, ha, Color(skin, fade), lw * 0.85, true)
	ci.draw_line(s, el, Color(sleeve, fade), lw, true)
	var glove := role == "batter" or role == "keeper"
	ci.draw_circle(ha, lw * (0.95 if role == "keeper" else 0.65), Color(Color(0.95, 0.75, 0.2) if role == "keeper" else (Color(0.95, 0.95, 0.95) if glove else skin), fade))
	return ha

static func _prone(ci: CanvasItem, foot: Vector2, h: float, kit: Color, legs: Color, skin: Color, cap: Color, f: float, fade: float, lw: float) -> void:
	var y := foot.y - h * 0.1
	var hip := Vector2(foot.x, y)
	var neck := hip + Vector2(f * 0.32 * h, -0.06 * h)
	ci.draw_line(hip, hip + Vector2(-f * 0.44 * h, 0.04 * h), Color(legs, fade), lw, true)
	ci.draw_line(hip, hip + Vector2(-f * 0.4 * h, -0.08 * h), Color(legs.darkened(0.15), fade), lw, true)
	ci.draw_line(hip, neck, Color(0, 0, 0, 0.4 * fade), lw * 1.9 + 2, true)
	ci.draw_line(hip, neck, Color(kit, fade), lw * 1.9, true)
	ci.draw_line(neck, neck + Vector2(f * 0.3 * h, 0.02 * h), Color(skin, fade), lw * 0.7, true)
	ci.draw_circle(neck + Vector2(f * 0.1 * h, -0.05 * h), 0.08 * h, Color(skin, fade))
	ci.draw_arc(neck + Vector2(f * 0.1 * h, -0.05 * h), 0.06 * h, PI, TAU, 10, Color(cap, fade), 0.05 * h, true)

static func _shadow(ci: CanvasItem, c: Vector2, r: Vector2, a: float) -> void:
	var pts := PackedVector2Array()
	for i in 14: pts.append(c + Vector2(cos(TAU * i / 14.0) * r.x, sin(TAU * i / 14.0) * r.y))
	ci.draw_colored_polygon(pts, Color(0, 0.03, 0, maxf(0.0, a)))
