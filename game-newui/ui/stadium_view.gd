class_name StadiumView
extends Control
## Broadcast view of the live match: the rendered stadium (art/stadium.py)
## seen by a tilted TV camera behind the bowler, with animated cricketers on
## it. Everything is placed with the same camera the stadium was rendered
## with, so feet, ball and rope line up. Fielders stand where the field was
## set, and each delivery plays in phases (original LiveDeliveryEvent): run-up -> delivery -> shot -> fielding
## -> complete. The engine has already decided the ball; this only shows it.
## Replay mode re-plays the last event in slow motion with a following camera.

signal phase_changed(phase: String)
signal finished

const RUN := 0.52
const DEL := 0.42
const FIELD := 0.5

var bat_color := Color(0.9, 0.3, 0.3)
var bowl_color := Color(0.3, 0.5, 0.9)
var positions: Array = []          # [{player, x, y, role}]
var striker := ""
var non_striker := ""
var bowler := ""
var speed := 1.0
var replay := false                # slow motion + follow camera, no figures' names
var event: Dictionary = {}
var phase := "idle"
var callout := ""

var _t := 0.0
var _shot_len := 0.5
var _end := Vector2.ZERO           # where the ball finishes (field units)
var _air := 0.0                    # peak height of the shot (units)
var _trail: Array = []
var _ball := Vector2(50, 64)
var _ball_h := 0.0
var _stumps_down := 0.0
var _flash := 0.0
var _chaser := ""
var _chase_to := Vector2.ZERO
var _swap := 0
var _idle_t := 0.0
var _zoom := 1.0
var _cam := Vector2.ZERO
var _sfx_done := {}

# camera used by art/stadium.py
const CAM := Vector3(0, -150, 85)
const PITCH := 0.45378560551852565   # 26 degrees down
const TAN := 0.66188561              # tan(67 / 2 degrees)
const MX := 1.5                      # metres per field unit
const MY := 1.4
const MAN := 6.6                     # height of a figure (the pitch is drawn large too)

var insets := Vector4.ZERO           # left, top, right, bottom: covered by the interface
var screen_text := ["", ""]          # score on the stadium's big screen
var mood := 0.15                     # crowd: 0 quiet .. 1 wild
var _plate: TextureRect
var _field := Rect2()                # the ground on the plate (plate widths)
var _path: Array = []                # [ground, height] points of this shot (tracer)
var _umpire := "idle"
var _left := {}                      # striker name -> left-handed

const BATTER := Vector2(50, 38)
const NON_STRIKER := Vector2(55.5, 62.5)
const RELEASE := Vector2(50, 63)
const STUMPS := Vector2(50, 35.6)
const UMPIRE := Vector2(43.5, 67)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_plate = TextureRect.new()
	_plate.texture = load("res://assets/backgrounds/stadium-plate.webp")
	_plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_plate.stretch_mode = TextureRect.STRETCH_SCALE
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate.show_behind_parent = true
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/stadium_plate.gdshader")
	m.set_shader_parameter("mask", load("res://assets/backgrounds/stadium-mask.webp"))
	_plate.material = m
	add_child(_plate)
	var lo := Vector2(9, 9); var hi := Vector2(-9, -9)
	for i in 72:
		var q := _project(Vector2(50 + cos(TAU * i / 72.0) * 50.0, 50 + sin(TAU * i / 72.0) * 49.5))
		lo = lo.min(q); hi = hi.max(q)
	lo.y -= 0.012     # room for a figure standing on the far rope
	_field = Rect2(lo, hi - lo)
	_cam = _field.get_center()

## Start presenting one engine event.
func play(e: Dictionary) -> void:
	event = e
	_t = 0.0
	_trail.clear()
	_path.clear()
	_umpire = "idle"
	_stumps_down = 0.0
	_flash = 0.0
	_chaser = ""
	callout = ""
	_ball = RELEASE
	_ball_h = 0.0
	_sfx_done = {}
	_plan()
	_set_phase("runup")

func _set_phase(p: String) -> void:
	if phase == p: return
	phase = p
	phase_changed.emit(p)

func busy() -> bool: return phase in ["runup", "delivery", "shot", "fielding"]

func _dir() -> Vector2:
	var a := deg_to_rad(float(event.get("direction", 0)))
	return Vector2(cos(a), sin(a))

## Distance from `from` along `d` to the boundary rope (ellipse 47.2 x 46.6).
static func _to_rope(from: Vector2, d: Vector2) -> float:
	var ox := (from.x - 50) / 47.2; var oy := (from.y - 50) / 46.6
	var dx := d.x / 47.2; var dy := d.y / 46.6
	var a := dx * dx + dy * dy
	var b := 2 * (ox * dx + oy * dy)
	var c := ox * ox + oy * oy - 1
	var disc := b * b - 4 * a * c
	if disc < 0: return 30.0
	return (-b + sqrt(disc)) / (2 * a)

## Where everyone stands this ball. Whoever is bowling leaves his fielding
## spot; the player holding the spare "bowler" marker covers it, so nobody
## appears twice.
func _spots() -> Array:
	var vacated = null
	for p in positions:
		if p.player == bowler and p.role != "bowler": vacated = p
	var out := []
	for p in positions:
		if p.player == bowler: continue
		if p.role == "bowler":
			if vacated == null: continue
			var q: Dictionary = p.duplicate()
			q.x = vacated.x; q.y = vacated.y; q.role = vacated.role
			out.append(q)
		else: out.append(p)
	return out

func _pos_of(name: String) -> Vector2:
	for p in _spots():
		if p.player == name: return Vector2(p.x, p.y)
	return Vector2(50, 50)

func _keeper() -> Vector2:
	for p in _spots():
		if p.role == "keeper": return Vector2(p.x, p.y)
	return Vector2(50, 22)

func _plan() -> void:
	var kind: String = event.get("kind", "runs")
	var runs: int = int(event.get("batterRuns", event.get("runs", 0)))
	var d := _dir()
	_air = 0.0
	_shot_len = 0.5
	_swap = 0
	var fielder: String = event.get("fielder") if event.get("fielder") != null else ""
	match kind:
		"wide":
			_end = _keeper() + Vector2(7, 0)
		"bye", "leg-bye":
			_end = _keeper() + Vector2(-9 if kind == "bye" else 9, 6)
			_swap = int(event.runs) % 2
		"wicket":
			var dis: String = event.get("dismissal", "bowled")
			match dis:
				"bowled", "hit wicket": _end = STUMPS
				"lbw": _end = BATTER + Vector2(0, 1.2)
				"stumped": _end = _keeper()
				"caught":
					var fp := _pos_of(fielder) if fielder != "" else BATTER + d * 22
					_end = fp + (BATTER - fp).normalized() * 2.0
					_air = 7.0
					_shot_len = 0.7
				"run out":
					var fp2 := _pos_of(fielder) if fielder != "" else BATTER + d * 18
					_end = fp2
					_shot_len = 0.55
		_:
			if runs == 6:
				_end = BATTER + d * (_to_rope(BATTER, d) + 9)
				_air = 16.0
				_shot_len = 0.95
			elif runs == 4:
				_end = BATTER + d * (_to_rope(BATTER, d) - 0.6)
				_shot_len = 0.75
			elif runs > 0:
				var dist := minf(12.0 + runs * 8.0, _to_rope(BATTER, d) * 0.82)
				_end = BATTER + d * dist
				_shot_len = 0.45 + runs * 0.05
				_swap = runs
			else:
				_end = BATTER + d * 4.5
				_shot_len = 0.35
	if fielder != "" and kind != "wicket":
		_chaser = fielder
	elif kind == "runs" and runs > 0 and runs < 4:
		# nearest fielder runs to the ball
		var best := 1e9
		for p in _spots():
			var dd := Vector2(p.x, p.y).distance_to(_end)
			if dd < best: best = dd; _chaser = p.player
	if _chaser != "": _chase_to = _end
	if kind == "wicket" and event.get("dismissal") == "caught" and fielder != "": _chaser = fielder; _chase_to = _end

func _process(d: float) -> void:
	_idle_t += d
	if busy():
		_t += d * speed * (0.42 if replay else 1.0)
		var t1 := RUN
		var t2 := t1 + DEL
		var t3 := t2 + _shot_len
		var t4 := t3 + FIELD
		if _t < t1: _set_phase("runup")
		elif _t < t2:
			_set_phase("delivery")
			var k := (_t - t1) / DEL
			_ball = RELEASE.lerp(BATTER if event.get("kind") != "wide" else BATTER + Vector2(5.5, 0), k)
			_ball_h = sin(k * PI) * 1.2
			if k > 0.92 and event.get("kind") in ["runs", "no-ball"]: _sfx("bat", "bat_big" if int(event.get("batterRuns", 0)) >= 4 else "bat_hit")
		elif _t < t3:
			_set_phase("shot")
			var k := clampf((_t - t2) / _shot_len, 0, 1)
			var ease := 1.0 - pow(1.0 - k, 2.2) if _air == 0 else k
			var from := BATTER if event.get("kind") != "wide" else BATTER + Vector2(5.5, 0)
			_ball = from.lerp(_end, ease)
			_ball_h = sin(k * PI) * _air
			if event.get("dismissal") in ["bowled", "hit wicket"] and k > 0.6:
				_stumps_down = minf(1, _stumps_down + d * 6)
				_sfx("stumps", "stumps")
			if event.get("dismissal") == "caught" and k > 0.95: _sfx("catch", "catch")
		elif _t < t4:
			_set_phase("fielding")
			_ball_h = 0
			if event.get("dismissal") == "run out":
				var k := (_t - t3) / FIELD
				_ball = _end.lerp(NON_STRIKER + Vector2(0, -1), k)
				if k > 0.85:
					_stumps_down = minf(1, _stumps_down + d * 6)
					_sfx("stumps", "stumps")
		else:
			_finish_event()
		_trail.append(_ball)
		if _trail.size() > (16 if replay else 9): _trail.pop_front()
		if phase in ["shot", "fielding"]: _path.append([_ball, _ball_h])
	_flash = maxf(0, _flash - d * 0.8)
	_camera(d)
	mood = lerpf(mood, 1.0 if _flash > 0.05 else (0.32 if phase == "runup" else 0.15), minf(1.0, d * 2.0))
	queue_redraw()

## TV camera: pushes in on the pitch for the delivery, pulls out with the shot.
func _camera(d: float) -> void:
	var want := 1.0
	var at := _field.get_center()
	var pitch := _project(Vector2(50, 50), 2.0)
	match phase:
		"runup": want = 1.28; at = pitch
		"delivery": want = 1.5 if not replay else 1.9; at = pitch
		"shot", "fielding", "complete":
			var far := _project(_ball, _ball_h * MX)
			want = 1.06 if not replay else 1.55
			if _end.distance_to(BATTER) < 14.0: want = 1.3 if not replay else 1.9
			at = _field.get_center().lerp(far, 0.3 if not replay else 0.75)
	var k := minf(1.0, d * (2.6 if phase in ["runup", "delivery"] else 3.4) * maxf(1.0, speed * 0.7))
	_zoom = lerpf(_zoom, want, k)
	_cam = _cam.lerp(at, k)
	_place_plate()

func _place_plate() -> void:
	var sc := _scale()
	_plate.size = Vector2(sc, sc * 0.75)
	_plate.position = _to_screen(Vector2(-0.5, -0.375))
	var m := _plate.material as ShaderMaterial
	m.set_shader_parameter("mood", mood if not Settings.low() else 0.0)
	m.set_shader_parameter("tint", Color(Color.WHITE.lerp(bat_color, 0.45), 0.35 + mood * 0.3))

## Play a sound once per event (quieter in replays).
func _sfx(key: String, name: String) -> void:
	if _sfx_done.has(key): return
	_sfx_done[key] = true
	AudioManager.play(name, 0.85 if replay else 1.0, -10.0 if replay else -3.0)

func _finish_event() -> void:
	var runs: int = int(event.get("batterRuns", event.get("runs", 0)))
	var kind: String = event.get("kind", "runs")
	if event.get("dismissal"): callout = ("CAUGHT · %s" % String(event.get("fielder", "FIELDER")).to_upper()) if event.dismissal == "caught" else "%s · %s" % [String(event.dismissal).to_upper(), String(event.batter).to_upper()]
	elif kind == "wide": callout = "WIDE"
	elif kind == "no-ball": callout = "NO BALL · FREE HIT NEXT"
	elif runs == 6: callout = "SIX · CLEARED THE ROPE"
	elif runs == 4: callout = "FOUR · TO THE BOUNDARY"
	elif int(event.get("runs", 0)) == 0: callout = "DOT BALL"
	else: callout = "%d RUN%s" % [int(event.runs), "" if int(event.runs) == 1 else "S"]
	if runs >= 4 and kind != "wicket": _flash = 1.0
	if kind == "wicket": _flash = 0.7
	if kind == "wide": _umpire = "wide"
	elif kind == "no-ball": _umpire = "noball"
	elif kind == "wicket" and event.get("dismissal") in ["lbw", "stumped", "run out", "caught"]: _umpire = "out"
	elif runs == 6: _umpire = "six"
	elif runs == 4: _umpire = "four"
	_set_phase("complete")
	finished.emit()

# ------------------------------------------------------------------ camera
## Field point (0..100) at a height in metres -> plate units (plate width = 1,
## origin in the middle of the plate).
static func _project(p: Vector2, height := 0.0) -> Vector2:
	var w := Vector3((p.x - 50.0) * MX, -(p.y - 50.0) * MY, height) - CAM
	var depth := w.y * cos(PITCH) - w.z * sin(PITCH)
	var up := w.y * sin(PITCH) + w.z * cos(PITCH)
	return Vector2(w.x, -up) / (depth * TAN * 2.0)

## Plate widths covered by one metre at this point.
static func _metre(p: Vector2) -> float:
	var w := Vector3((p.x - 50.0) * MX, -(p.y - 50.0) * MY, 0) - CAM
	return 1.0 / ((w.y * cos(PITCH) - w.z * sin(PITCH)) * TAN * 2.0)

func _safe() -> Rect2:
	return Rect2(insets.x, insets.y, maxf(50, size.x - insets.x - insets.z), maxf(50, size.y - insets.y - insets.w))

func _scale() -> float:
	var r := _safe()
	return minf(r.size.x / _field.size.x, r.size.y / _field.size.y) * _zoom

func _to_screen(q: Vector2) -> Vector2:
	return _safe().get_center() + (q - _cam) * _scale()

## Field coordinates -> pixels.
func px(p: Vector2, height := 0.0) -> Vector2:
	return _to_screen(_project(p, height))

func _man(p: Vector2) -> float: return _metre(p) * _scale() * MAN

# ------------------------------------------------------------------ drawing
func _draw() -> void:
	_big_screen()
	if _flash > 0.02:
		var rope := PackedVector2Array()
		for i in 73: rope.append(px(Vector2(50 + cos(TAU * i / 72.0) * 47.2, 50 + sin(TAU * i / 72.0) * 46.6), 0.6))
		draw_polyline(rope, Color(UITheme.GOLD * 1.2, _flash), 3.0 + 4.0 * _flash, true)
	_ground_marks()
	# everyone on the ground, far to near
	var cast := _cast()
	cast.sort_custom(func(a, b): return a.p.y < b.p.y)
	var ball_drawn := not (busy() or phase == "complete")
	for c in cast:
		if not ball_drawn and _ball.y < c.p.y and _ball_h < 4.0:
			_draw_ball()
			ball_drawn = true
		if c.has("stumps"):
			_stumps(c.p, c.stumps)
			continue
		c.o.t = _idle_t
		Cricketer.draw(self, px(c.p), _man(c.p) * c.get("size", 1.0), c.kit, c.pose, c.o)
	if not ball_drawn: _draw_ball()
	for c in cast:
		if c.get("tag", "") != "": _name_tag(c)

## Shadowed tracer of the shot on the grass and in the air.
func _ground_marks() -> void:
	if _path.size() < 2: return
	var runs := int(event.get("batterRuns", 0))
	var col := UITheme.GOLD_LIGHT if runs == 6 else (UITheme.CYAN if runs == 4 else Color.WHITE)
	if event.get("kind") == "wicket": col = UITheme.RED
	var a := 0.85 if runs >= 4 else 0.35
	if phase == "complete": a *= clampf(_flash + 0.25, 0, 1)
	var air := PackedVector2Array(); var floor_ := PackedVector2Array()
	for q in _path:
		air.append(px(q[0], q[1] * MX))
		floor_.append(px(q[0], 0.1))
	if _air > 0: draw_polyline(floor_, Color(0, 0, 0, 0.28 * a), 5.0, true)
	draw_polyline(air, Color(col, a * 0.3), 9.0, true)
	draw_polyline(air, Color(col, a), 3.0, true)

func _draw_ball() -> void:
	var u := _metre(_ball) * _scale()
	for i in _trail.size():
		draw_circle(px(_trail[i], _ball_h * MX), maxf(1.5, u * 0.35 * (0.3 + 0.7 * i / maxf(1, _trail.size()))), Color(1, 0.97, 0.9, 0.03 + 0.02 * i))
	var g := px(_ball, 0.05)
	Cricketer._shadow(self, g, Vector2(u * 0.75, u * 0.3), 0.4)
	var b := px(_ball, _ball_h * MX + 0.6)
	var r := maxf(3.5, u * 0.62)
	draw_circle(b, r + 1.5, Color(1, 1, 1, 0.35))
	draw_circle(b, r, Color(0.96, 0.95, 0.92))
	draw_arc(b, r * 0.62, 0.6, 2.4, 8, Color(0.75, 0.1, 0.1), maxf(1.0, r * 0.25), true)

## [{p, kit, pose, o, tag}] for this frame.
func _cast() -> Array:
	var out := []
	var acting := phase in ["shot", "fielding", "complete"]
	var dis = event.get("dismissal") if acting else null
	var wicket_done: bool = phase == "complete" and event.get("dismissal") != null
	var runs: int = int(event.get("batterRuns", 0))
	var k := (_t - RUN - DEL) / (_shot_len + FIELD) if busy() else (1.0 if phase == "complete" else 0.0)
	for p in _spots():
		var pos := Vector2(p.x, p.y)
		var chasing: bool = p.player == _chaser and acting
		var keeper: bool = p.role == "keeper"
		var face := 1.0 if pos.x < 50 else -1.0
		var pose := "keep" if keeper else "ready"
		var kk := 0.0
		if chasing:
			var to := pos.lerp(_chase_to, 0.9 if dis != "caught" else 1.0)
			var gone := clampf(k * 1.25, 0, 1)
			face = 1.0 if to.x >= pos.x else -1.0
			var travel := pos.distance_to(to)
			pos = pos.lerp(to, gone)
			pose = "run" if busy() and gone < 1.0 and travel > 2.0 else "idle"
			if dis == "caught" and k > 0.5: pose = "catch"; kk = (k - 0.5) * 2.0
			elif runs == 4 and gone > 0.8 and busy(): pose = "dive"
			elif phase == "fielding" and gone >= 1.0: pose = "throw"; kk = clampf((_t - RUN - DEL - _shot_len) / FIELD, 0, 1)
		elif phase == "shot" and not keeper:
			face = 1.0 if _ball.x >= pos.x else -1.0
		if wicket_done: pose = "cheer"
		elif phase == "complete" and runs >= 4: pose = "idle"
		var tag := ""
		if chasing and not replay: tag = p.player
		out.append({p = pos, kit = bowl_color, pose = pose, o = {name = p.player, role = "keeper" if keeper else "fielder", face = face, k = kk}, tag = tag, hot = true})
	# bowler
	var bpos := Vector2(50, 84)
	var bpose := "idle"
	var bk := 0.0
	match phase:
		"runup":
			bpos = Vector2(49.2, 86).lerp(Vector2(48.6, 66.5), _t / RUN)
			bpose = "run"
		"delivery":
			bk = (_t - RUN) / DEL
			bpos = Vector2(48.6, 66.5).lerp(Vector2(47.6, 60.5), bk)
			bpose = "bowl"
			bk = clampf(bk * 1.6 + 0.35, 0, 1)
		"shot", "fielding", "complete":
			bpos = Vector2(47.6, 60.5)
			bpose = "cheer" if wicket_done else ("dejected" if phase == "complete" and runs >= 4 else "idle")
	out.append({p = bpos, kit = bowl_color, pose = bpose, o = {name = bowler, role = "bowler", face = 1.0, k = bk}, tag = bowler if phase in ["idle", "runup"] and not replay else ""})
	out.append({p = UMPIRE, kit = Color.WHITE, pose = _umpire, o = {name = "umpire", role = "umpire", face = 1.0}, size = 0.96})
	# batters
	var sp := BATTER + Vector2(0, 1.0)
	var np := NON_STRIKER
	var running := false
	if _swap > 0 and acting:
		var kr := clampf((_t - RUN - DEL) / (_shot_len + FIELD), 0, 1) * _swap
		var leg := fmod(kr, 1.0)
		var flip := int(kr) % 2 == 1
		var a1 := BATTER + Vector2(0, 1.0); var a2 := NON_STRIKER
		if phase == "complete": leg = 1.0; flip = (_swap - 1) % 2 == 1
		sp = a2.lerp(a1, leg) if flip else a1.lerp(a2, leg)
		np = a1.lerp(a2, leg) if flip else a2.lerp(a1, leg)
		running = busy() and _t > RUN + DEL + 0.12
	# a right-hander's off side is on the left of this camera
	var hand := 1.0 if _left.get(striker, false) else -1.0
	var pose := "stance"
	var sk := 0.0
	if phase == "delivery":
		var dk := (_t - RUN) / DEL
		if dk > 0.55 and event.get("kind") != "wide":
			pose = "swing" if _shot_worthy() else "defend"
			sk = (dk - 0.55) / 0.45 * 0.5
	elif acting:
		pose = "swing" if _shot_worthy() else "defend"
		sk = 0.5 + clampf((_t - RUN - DEL) / 0.25, 0, 1) * 0.5
		if running: pose = "run"
		elif event.get("kind") == "wide": pose = "stance"
		if phase == "complete": pose = "dejected" if wicket_done else ("cheer" if runs == 6 else ("idle" if _swap > 0 else pose))
	out.append({p = sp, kit = bat_color, pose = pose, o = {name = striker, role = "batter", face = hand if pose in ["stance", "swing", "defend"] else 1.0, k = sk}, tag = striker if not replay and not busy() or (not replay and phase == "runup") else ""})
	out.append({p = np, kit = bat_color, pose = "run" if running else "idle", o = {name = non_striker, role = "batter", face = -1.0}, tag = non_striker if phase == "idle" and not replay else ""})
	out.append({p = STUMPS + Vector2(0, 0.1), stumps = _stumps_down})
	out.append({p = Vector2(50, 64.4), stumps = _stumps_down if event.get("dismissal") == "run out" else 0.0})
	return out

func _shot_worthy() -> bool:
	if event.get("kind") in ["runs", "no-ball"]: return int(event.get("batterRuns", event.get("runs", 0))) > 0
	return event.get("dismissal") in ["caught", "run out"]

func _name_tag(c: Dictionary) -> void:
	var f := UITheme.display
	var txt := String(c.tag).split(" ")[-1].to_upper()
	var fs := 17
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 18
	var at := px(c.p) - Vector2(w / 2, _man(c.p) * 1.12 + 26)
	draw_style_box(UITheme.box(Color(0.033, 0.039, 0.054, 0.86), 6, Color(c.kit.lightened(0.25), 0.9), 1), Rect2(at, Vector2(w, 26)))
	draw_string(f, at + Vector2(9, 20), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)

func _stumps(p: Vector2, down: float) -> void:
	var u := _metre(p) * _scale()
	var glow := down > 0.05
	for i in 3:
		var foot := px(p) + Vector2((i - 1) * 0.75 * u, 0)
		var fall := Vector2((i - 1) * 2.4, 1.2) * u * down * (1.0 if i != 1 else 0.6)
		var head := foot + Vector2(0, -3.1 * u) + fall
		draw_line(foot, head, Color(0, 0, 0, 0.4), maxf(3.0, 0.62 * u), true)
		draw_line(foot, head, Color(1.0, 0.35, 0.3) if glow else Color(0.98, 0.86, 0.5), maxf(2.0, 0.42 * u), true)
	for i in 2:
		var mid := px(p) + Vector2((i - 0.5) * 0.75 * u, -3.2 * u)
		var fly := Vector2((i - 0.5) * 7.0, -5.0 * down + 7.0 * down * down) * u * down
		draw_line(mid + fly - Vector2(0.36 * u, 0).rotated(down * 4.0), mid + fly + Vector2(0.36 * u, 0).rotated(down * 4.0), Color(1.5, 0.48, 0.57) if glow else Color(1, 0.9, 0.6), maxf(2.0, 0.34 * u), true)

## The score on the stadium's own big screen.
func _big_screen() -> void:
	if screen_text[0] == "": return
	var q := PackedVector2Array()
	for c in [Vector3(-22, 98, 33.4), Vector3(22, 98, 33.4), Vector3(22, 98, 20.6), Vector3(-22, 98, 20.6)]:
		var w: Vector3 = c - CAM
		var depth := w.y * cos(PITCH) - w.z * sin(PITCH)
		q.append(_to_screen(Vector2(w.x, -(w.y * sin(PITCH) + w.z * cos(PITCH))) / (depth * TAN * 2.0)))
	var wpx := q[1].x - q[0].x
	var hpx := q[3].y - q[0].y
	if wpx < 60: return
	var f := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
	var s1 := int(hpx * 0.46)
	draw_string(f, q[0] + Vector2(0, hpx * 0.56), screen_text[0], HORIZONTAL_ALIGNMENT_CENTER, wpx, s1, UITheme.GOLD_LIGHT)
	draw_string(UITheme.display, q[0] + Vector2(0, hpx * 0.86), screen_text[1], HORIZONTAL_ALIGNMENT_CENTER, wpx, int(hpx * 0.2), Color(0.8, 0.9, 1))
