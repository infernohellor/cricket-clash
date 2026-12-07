extends Node
## All game audio. There were no sound files in the original project, so every
## sound is synthesised here into AudioStreamWAV buffers: the short effects at
## start-up, the longer music loops on a background thread.
## Buses: Music, SFX, Ambience (created in code). Works fine with audio muted.
## Music and crowd ambience crossfade between screens, and the music dips
## under big moments (SOLD, SIX, trophy) so they cut through.

const RATE := 22050
## Big moments that pull the music down for a moment.
const DUCK := {roar = 1.8, cheer = 1.2, fanfare = 1.6, hammer = 1.0, star_reveal = 1.2, impact = 1.4, qualified = 1.2}
## Small sounds that repeat a lot: a little random pitch so they never sound robotic.
const JITTER := ["ui_hover", "ui_click", "ui_back", "tick", "bat_hit", "bid", "catch", "card_reveal"]
const SILENT := -40.0

var _sfx := {}
var _players: Array[AudioStreamPlayer] = []
var _music: Array[AudioStreamPlayer] = []     # two players, crossfaded
var _music_i := 0
var _music_name := ""
var _music_tw: Tween
var _ambience: AudioStreamPlayer
var _amb_tw: Tween
var _amb_level := 0.0
var _rng := RandomNumberGenerator.new()
var _thread: Thread
var _duck_db := 0.0
var _duck_tw: Tween

func _ready() -> void:
	_rng.seed = 7
	for bus in ["Music", "SFX", "Ambience"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	_effects()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	for i in 2:
		var mp := AudioStreamPlayer.new(); mp.bus = "Music"; mp.volume_db = SILENT
		add_child(mp)
		_music.append(mp)
	_ambience = AudioStreamPlayer.new(); _ambience.bus = "Ambience"; add_child(_ambience)
	_build_library()
	Settings.changed.connect(_apply_volumes)
	_apply_volumes()
	_thread = Thread.new()
	_thread.start(_build_tracks)

func _exit_tree() -> void:
	if _thread and _thread.is_started(): _thread.wait_to_finish()

## A soft limiter on the master (many sounds at once never crackle) and a
## touch of stadium reverb on the effects.
func _effects() -> void:
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, lim)
	var sfx := AudioServer.get_bus_index("SFX")
	if AudioServer.get_bus_effect_count(sfx) == 0:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.45
		rv.damping = 0.6
		rv.spread = 0.8
		rv.dry = 1.0
		rv.wet = 0.09
		AudioServer.add_bus_effect(sfx, rv)

## Silences everything regardless of Settings (automated tests); not saved.
var force_mute := false:
	set(v):
		force_mute = v
		_apply_volumes()

func _apply_volumes() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), Settings.muted or force_mute)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, Settings.music_volume)) + _duck_db)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), linear_to_db(maxf(0.0001, Settings.music_volume * 0.8)) + _duck_db * 0.5)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(maxf(0.0001, Settings.sfx_volume)))

func _set_duck(v: float) -> void:
	_duck_db = v
	_apply_volumes()

## Pull the music (and a little of the crowd) down, hold, then bring it back.
func duck(db := -9.0, hold := 1.2) -> void:
	if _duck_tw: _duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.tween_method(_set_duck, _duck_db, minf(_duck_db, db), 0.08)
	_duck_tw.tween_interval(hold)
	_duck_tw.tween_method(_set_duck, db, 0.0, 0.9)

func play(name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not _sfx.has(name): return
	if pitch == 1.0 and name in JITTER: pitch = randf_range(0.96, 1.04)
	if DUCK.has(name) and volume_db > -9.0: duck(-9.0, DUCK[name])
	for p in _players:
		if not p.playing:
			p.stream = _sfx[name]; p.pitch_scale = pitch; p.volume_db = volume_db; p.play()
			return
	_players[0].stream = _sfx[name]; _players[0].pitch_scale = pitch; _players[0].volume_db = volume_db; _players[0].play()

## Crossfade to a music loop ("" fades the music out). A loop still being
## synthesised starts as soon as it is ready.
func play_music(name: String, fade := 0.9) -> void:
	if name == _music_name and (name == "" or _music[_music_i].playing): return
	_music_name = name
	if _music_tw: _music_tw.kill()
	_music_tw = create_tween().set_parallel()
	var nu: AudioStreamPlayer = null
	if name != "" and _sfx.has(name):
		_music_i = 1 - _music_i
		nu = _music[_music_i]
		nu.stream = _sfx[name]
		nu.volume_db = SILENT
		nu.play()
		_music_tw.tween_property(nu, "volume_db", 0.0, fade * 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	for p in _music:
		if p != nu and p.playing: _music_tw.tween_property(p, "volume_db", SILENT, fade)
	_music_tw.chain().tween_callback(func():
		for p in _music:
			if p != nu: p.stop())

func stop_music() -> void:
	play_music("", 0.4)

func current_music() -> String: return _music_name

func play_ambience(name: String) -> void:
	if _ambience.stream == _sfx.get(name) and _ambience.playing: return
	_ambience.stream = _sfx.get(name)
	if _ambience.stream:
		_ambience.volume_db = SILENT
		_ambience.play()
		ambience_level(_amb_level, 1.2)

## Crowd loudness for this screen in dB (0 = menus, ~+7 = live match).
func ambience_level(db: float, fade := 1.0) -> void:
	_amb_level = db
	if _amb_tw: _amb_tw.kill()
	_amb_tw = create_tween()
	_amb_tw.tween_property(_ambience, "volume_db", db, fade)

func stop_ambience() -> void: _ambience.stop()

func names() -> Array: return _sfx.keys()

func _track_ready(name: String, w: AudioStreamWAV) -> void:
	_sfx[name] = w
	if _music_name == name:
		_music_name = ""
		play_music(name)

# ------------------------------------------------------------------ synthesis
func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = samples.size()
	return w

func _tone(dur: float, f0: float, f1: float, decay: float, shape := "sine", vol := 0.6) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / dur)
		phase += TAU * f / RATE
		var s := sin(phase)
		if shape == "tri": s = asin(sin(phase)) * 2.0 / PI
		elif shape == "square": s = signf(sin(phase)) * 0.6
		var env := exp(-t * decay) * minf(1.0, t * 400.0)
		out[i] = s * env * vol
	return out

func _noise(dur: float, decay: float, vol := 0.5, smooth := 0.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	var last := 0.0
	for i in n:
		var t := float(i) / RATE
		last = lerpf(_rng.randf_range(-1, 1), last, smooth)
		out[i] = last * exp(-t * decay) * minf(1.0, t * 300.0) * vol
	return out

func _mix(a: PackedFloat32Array, b: PackedFloat32Array, offset := 0) -> PackedFloat32Array:
	var out := a.duplicate()
	if out.size() < b.size() + offset: out.resize(b.size() + offset)
	for i in b.size(): out[i + offset] += b[i]
	return out

func _crowd(dur: float, swell: float, vol: float, loop := false) -> PackedFloat32Array:
	# Layered filtered noise with slow amplitude waves = a stadium crowd.
	var n := int(dur * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	var l1 := 0.0; var l2 := 0.0
	for i in n:
		var t := float(i) / RATE
		l1 = lerpf(_rng.randf_range(-1, 1), l1, 0.92)
		l2 = lerpf(_rng.randf_range(-1, 1), l2, 0.6)
		var wave := 0.75 + 0.25 * sin(t * 1.7) * sin(t * 0.63 + 1.0)
		var env := 1.0
		if swell > 0: env = minf(1.0, t / 0.25) * exp(-maxf(0, t - swell) * 1.6)
		if loop: env = 1.0
		out[i] = (l1 * 2.2 + l2 * 0.35) * wave * env * vol
	if loop:  # crossfade the ends so the loop is seamless
		var fade := int(0.5 * RATE)
		for i in fade:
			var k := float(i) / fade
			out[i] = out[i] * k + out[n - fade + i] * (1.0 - k)
	return out

func _build_library() -> void:
	_sfx.ui_hover = _wav(_tone(0.06, 1800, 2200, 60, "sine", 0.12))
	_sfx.ui_click = _wav(_mix(_tone(0.09, 900, 600, 45, "tri", 0.35), _noise(0.03, 120, 0.15)))
	_sfx.ui_back = _wav(_tone(0.12, 600, 380, 30, "tri", 0.3))
	_sfx.ui_confirm = _wav(_mix(_tone(0.18, 660, 660, 18, "tri", 0.3), _tone(0.22, 990, 990, 14, "sine", 0.22), int(0.06 * RATE)))
	_sfx.whoosh = _wav(_noise(0.35, 7, 0.35, 0.85))
	_sfx.card_reveal = _wav(_mix(_noise(0.4, 6, 0.25, 0.9), _tone(0.5, 440, 1320, 5, "sine", 0.25)))
	_sfx.star_reveal = _wav(_mix(_mix(_tone(1.2, 220, 220, 2.5, "tri", 0.35), _tone(1.2, 330, 330, 2.5, "tri", 0.3)), _tone(1.0, 880, 1760, 3, "sine", 0.2), int(0.2 * RATE)))
	_sfx.bid = _wav(_mix(_tone(0.12, 1250, 1250, 25, "square", 0.22), _tone(0.1, 1870, 1870, 30, "sine", 0.18), int(0.05 * RATE)))
	_sfx.bid_blocked = _wav(_tone(0.25, 180, 140, 10, "square", 0.3))
	_sfx.tick = _wav(_tone(0.05, 2400, 2400, 80, "sine", 0.25))
	_sfx["call"] = _wav(_mix(_tone(0.22, 520, 520, 12, "sine", 0.4), _tone(0.18, 1040, 1040, 16, "sine", 0.12)))
	_sfx.light = _wav(_tone(0.18, 520, 520, 12, "sine", 0.4))
	_sfx.green_light = _wav(_tone(0.35, 740, 740, 6, "square", 0.3))
	_sfx.hammer = _wav(_mix(_mix(_noise(0.08, 70, 0.9), _tone(0.3, 160, 70, 14, "sine", 0.9)), _tone(0.25, 900, 500, 30, "tri", 0.2)))
	_sfx.unsold = _wav(_mix(_tone(0.3, 330, 300, 6, "tri", 0.3), _tone(0.4, 247, 220, 5, "tri", 0.3), int(0.18 * RATE)))
	_sfx.bat_hit = _wav(_mix(_noise(0.05, 120, 0.8), _tone(0.12, 1400, 900, 40, "tri", 0.5)))
	_sfx.bat_big = _wav(_mix(_noise(0.07, 90, 1.0), _tone(0.2, 1100, 600, 25, "tri", 0.6)))
	_sfx.stumps = _wav(_mix(_noise(0.15, 40, 0.7), _tone(0.3, 520, 470, 12, "tri", 0.4)))
	_sfx.catch = _wav(_noise(0.06, 90, 0.5, 0.5))
	_sfx.coin = _wav(_mix(_tone(0.5, 2600, 2600, 8, "sine", 0.25), _tone(0.5, 3900, 3900, 10, "sine", 0.12)))
	_sfx.cheer = _wav(_crowd(3.2, 1.4, 0.5))
	_sfx.roar = _wav(_crowd(4.5, 2.2, 0.75))
	_sfx.groan = _wav(_mix(_crowd(1.8, 0.6, 0.35), _tone(1.0, 220, 150, 2, "tri", 0.12)))
	_sfx.stadium_loop = _wav(_crowd(8.0, 0, 0.12, true), true)
	_sfx.fanfare = _wav(_fanfare())
	_sfx.heartbeat = _wav(_mix(_tone(0.16, 75, 45, 16, "sine", 0.9), _tone(0.16, 70, 42, 18, "sine", 0.6), int(0.2 * RATE)))
	var q := PackedFloat32Array()
	for k in 4:
		var f: float = [659.25, 830.61, 987.77, 1318.5][k]
		q = _mix(q, _tone(0.9 - k * 0.07, f, f, 5.0, "tri", 0.2), int(k * 0.07 * RATE))
		q = _mix(q, _tone(0.6, f * 2.0, f * 2.0, 7.0, "sine", 0.05), int(k * 0.07 * RATE))
	_sfx.qualified = _wav(_mix(q, _noise(0.5, 6, 0.08, 0.85)))
	var sw := _noise(0.7, 0, 0.4, 0.75)
	for i in sw.size(): sw[i] *= pow(float(i) / sw.size(), 2.0)
	_sfx.impact = _wav(_mix(sw, _mix(_mix(_tone(1.4, 90, 36, 3.2, "sine", 0.95), _noise(0.25, 22, 0.55, 0.3)), _tone(0.8, 180, 90, 6, "tri", 0.25)), sw.size()))

## The music loops take a second or two to synthesise, so they are built off
## the main thread (menu theme first) and handed over when ready.
func _build_tracks() -> void:
	call_deferred("_track_ready", "menu_theme", _wav(_theme_loop(), true))
	call_deferred("_track_ready", "auction_theme", _wav(_auction_loop(), true))
	call_deferred("_track_ready", "anthem", _wav(_anthem_loop(), true))

## One period of a band-limited saw (harm = brightness), for fast oscillators.
func _table(harm: int) -> PackedFloat32Array:
	var t := PackedFloat32Array(); t.resize(2048)
	for i in 2048:
		var x := TAU * i / 2048.0
		var v := 0.0
		for k in range(1, harm + 1): v += sin(x * k) / k
		t[i] = v * 0.55
	return t

## Auction floor: tense D-minor pulse at 120 bpm (Dm - Bb - Gm - A), kick on
## 1 and 3, off-beat hats, eighth-note bass; an arpeggio joins on the second
## pass. 16 s loop.
func _auction_loop() -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new(); rng.seed = 11
	var saw := _table(6)
	var soft := _table(2)
	var chords := [[146.83, 174.61, 220.0], [116.54, 146.83, 174.61], [98.0, 116.54, 146.83], [110.0, 138.59, 164.81]]
	var beat := 0.5
	var bar := beat * 4.0
	var n := int(bar * 8 * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	var ph_b := 0.0; var ph_a := 0.0
	var ph_p := [0.0, 0.0, 0.0]
	var last_n := 0.0
	for i in n:
		var t := float(i) / RATE
		var bi := int(t / bar)
		var ch: Array = chords[bi % 4]
		var lt := t - bi * bar
		var bidx := int(lt / beat)
		var bt := lt - bidx * beat
		var ei := int(lt / (beat * 0.5))
		var et := lt - ei * beat * 0.5
		var bf: float = ch[0] * (1.0 if ei % 4 == 3 else 0.5)
		ph_b = fmod(ph_b + bf / RATE, 1.0)
		var v := soft[int(ph_b * 2048) & 2047] * exp(-et * 8.0) * minf(1.0, et * 300.0) * 0.5
		var pad := 0.0
		for k in 3:
			ph_p[k] = fmod(ph_p[k] + ch[k] / RATE, 1.0)
			pad += saw[int(ph_p[k] * 2048) & 2047]
		v += pad * 0.05 * minf(1.0, lt / 0.5) * minf(1.0, (bar - lt) / 0.12)
		if bidx % 2 == 0 and bt < 0.3:
			v += sin(TAU * (48.0 * bt + 3.0 * (1.0 - exp(-bt * 30.0)))) * exp(-bt * 11.0) * 0.6
		var nz := rng.randf_range(-1, 1)
		if ei % 2 == 1: v += (nz - last_n) * exp(-et * 55.0) * 0.07
		last_n = nz
		if bi >= 4:
			var si := int(lt / (beat * 0.25))
			var st := lt - si * beat * 0.25
			ph_a = fmod(ph_a + ch[si % 3] * 4.0 / RATE, 1.0)
			v += soft[int(ph_a * 2048) & 2047] * exp(-st * 16.0) * minf(1.0, st * 400.0) * 0.08
		out[i] = v * 0.42
	return out

## Champion anthem: bright C-major brass (C - G - Am - F) with timpani, a
## held melody and a bell arpeggio on the second pass. 20 s loop.
func _anthem_loop() -> PackedFloat32Array:
	var saw := _table(7)
	var chords := [[261.63, 329.63, 392.0], [246.94, 293.66, 392.0], [220.0, 261.63, 329.63], [174.61, 220.0, 261.63]]
	var melody := [[659.25, 783.99], [587.33, 493.88], [523.25, 659.25], [440.0, 523.25],
		[783.99, 659.25], [587.33, 783.99], [659.25, 523.25], [523.25, 698.46]]
	var beat := 0.625
	var bar := beat * 4.0
	var n := int(bar * 8 * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	var ph_p := [0.0, 0.0, 0.0, 0.0]
	var ph_m := 0.0; var ph_bell := 0.0
	for i in n:
		var t := float(i) / RATE
		var bi := int(t / bar)
		var ch: Array = chords[bi % 4]
		var lt := t - bi * bar
		var bidx := int(lt / beat)
		var bt := lt - bidx * beat
		var vib := 1.0 + 0.003 * sin(TAU * 5.0 * t)
		var pad := 0.0
		for k in 4:
			var f: float = (ch[0] * 0.5 if k == 3 else ch[k]) * vib
			ph_p[k] = fmod(ph_p[k] + f / RATE, 1.0)
			pad += saw[int(ph_p[k] * 2048) & 2047]
		var v := pad * 0.05 * minf(1.0, lt / 0.18) * minf(1.0, (bar - lt) / 0.1)
		var half := int(lt / (bar * 0.5))
		var ht := lt - half * bar * 0.5
		var mf: float = melody[bi][half] * vib
		ph_m = fmod(ph_m + mf / RATE, 1.0)
		v += saw[int(ph_m * 2048) & 2047] * minf(1.0, ht / 0.05) * (0.7 + 0.3 * exp(-ht * 3.0)) * minf(1.0, (bar * 0.5 - ht) / 0.06) * 0.09
		if bidx == 0 or bidx == 2:
			var amp := 0.7 if bidx == 0 else 0.4
			v += sin(TAU * (62.0 * bt + 1.2 * (1.0 - exp(-bt * 20.0)))) * exp(-bt * 4.5) * amp
		if bi >= 4:
			var ei := int(lt / (beat * 0.5))
			var et := lt - ei * beat * 0.5
			var bf: float = ch[ei % 3] * 4.0
			ph_bell = fmod(ph_bell + bf / RATE, 1.0)
			v += (sin(TAU * ph_bell) + 0.35 * sin(TAU * ph_bell * 2.76)) * exp(-et * 7.0) * minf(1.0, et * 500.0) * 0.06
		out[i] = v * 0.4
	return out

func _fanfare() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var notes := [[523.25, 0.0], [659.25, 0.18], [783.99, 0.36], [1046.5, 0.54]]
	for n in notes:
		out = _mix(out, _tone(1.4 - n[1], n[0], n[0], 1.8, "tri", 0.22), int(n[1] * RATE))
		out = _mix(out, _tone(1.4 - n[1], n[0] * 1.5, n[0] * 1.5, 2.2, "sine", 0.08), int(n[1] * RATE))
	return out

## A slow cinematic pad progression (Am - F - C - G), 16 s loop, with a soft pulse.
func _theme_loop() -> PackedFloat32Array:
	var chords := [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 196.0, 261.63], [196.0, 246.94, 293.66]]
	var bar := 4.0
	var n := int(bar * chords.size() * RATE)
	var out := PackedFloat32Array(); out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ci := int(t / bar) % chords.size()
		var local := fmod(t, bar)
		var env := minf(1.0, local / 0.8) * minf(1.0, (bar - local) / 0.8)
		var s := 0.0
		for f in chords[ci]:
			s += sin(TAU * f * t) * 0.5 + sin(TAU * f * 2.003 * t) * 0.12
		var pulse := 0.5 + 0.5 * sin(TAU * 2.0 * t)
		var bass := sin(TAU * chords[ci][0] * 0.5 * t) * 0.35 * pulse
		out[i] = (s * 0.09 * env + bass * 0.18 * env)
	return out
