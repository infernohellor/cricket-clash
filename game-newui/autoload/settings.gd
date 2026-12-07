extends Node
## Player preferences, stored in user://settings.cfg.

signal changed

var path := "user://settings.cfg"   # the tests use their own file

var music_volume := 0.7
var sfx_volume := 0.8
var muted := false
var animation_speed := 1.0     # 1 = normal, 2 = fast
var commentary := true
var visual_effects := true     # particles, shakes, glows
var fullscreen := false
## Graphics preset: "high" (every effect incl. bloom, display refresh rate),
## "balanced" (no bloom, lighter background, steady 60 fps cap) or "low"
## (30 fps cap, still background, no HDR/bloom, fewer particles).
## Empty = choose on first run from the GPU.
var graphics := ""
## Online play: the name shown to other players, and the private token that
## gives this laptop its seat back after a disconnect.
var player_name := ""
var net_token := ""
var last_room := ""            # the last room this laptop played in (filled in on JOIN)
const GRAPHICS := ["high", "balanced", "low"]
const FPS_CAP := {high = 0, balanced = 60, low = 30}

## Several copies of the game on one PC (testing online play): start each with
## `-- --profile=NAME` and it keeps its own settings, saves and player token.
static func profile() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profile="):
			var n := ""
			for ch in a.substr(10).to_lower():
				if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): n += ch
			return n.left(16)
	return ""

func _ready() -> void:
	if profile() != "" and path == "user://settings.cfg":
		DirAccess.make_dir_recursive_absolute("user://profile_%s" % profile())
		path = "user://profile_%s/settings.cfg" % profile()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		for key in ["music_volume", "sfx_volume", "muted", "animation_speed", "commentary", "visual_effects", "fullscreen", "graphics", "player_name", "net_token", "last_room"]:
			set(key, cfg.get_value("prefs", key, get(key)))
	if not graphics in GRAPHICS: graphics = detect_graphics()
	apply()

## First-run pick: integrated / software GPUs and the browser start on
## "balanced"; dedicated GPUs on "high".
static func detect_graphics() -> String:
	if OS.has_feature("web") or OS.has_feature("mobile"): return "balanced"
	var gpu := RenderingServer.get_video_adapter_name().to_lower()
	for k in ["intel", "uhd", "iris", "llvmpipe", "swiftshader", "microsoft basic", "mali", "adreno", "powervr"]:
		if gpu.contains(k): return "balanced"
	return "high"

func low() -> bool: return graphics == "low"

func apply() -> void:
	Engine.max_fps = FPS_CAP.get(graphics, 0)
	var root := (Engine.get_main_loop() as SceneTree).root if Engine.get_main_loop() is SceneTree else null
	if root: root.use_hdr_2d = graphics != "low"
	if not DisplayServer.get_name() == "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	changed.emit()

func save() -> void:
	var cfg := ConfigFile.new()
	for key in ["music_volume", "sfx_volume", "muted", "animation_speed", "commentary", "visual_effects", "fullscreen", "graphics", "player_name", "net_token", "last_room"]:
		cfg.set_value("prefs", key, get(key))
	cfg.save(path)
	apply()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F11 and not OS.has_feature("web"):
		fullscreen = not fullscreen
		save()
