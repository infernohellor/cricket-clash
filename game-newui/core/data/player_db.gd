class_name PlayerDB
extends RefCounted
## Builds the 76-player database exactly like original app/page.tsx `players`.

static var _players: Array = []
static var _portraits := {}

static func all() -> Array:
	if _players.is_empty(): _build()
	return _players

static func by_id(id: String) -> Dictionary:
	for p in all():
		if p.id == id: return p
	return {}

static func by_name(n: String) -> Dictionary:
	for p in all():
		if p.name == n: return p
	return {}

static func resource(id: String) -> PlayerData:
	return PlayerData.from_dict(by_id(id))

static func _build() -> void:
	var re := RegEx.create_from_string("(?i)spin|orthodox|legbreak|offbreak")
	for i in PlayerTable.RAW.size():
		var row: Array = PlayerTable.RAW[i]
		var name: String = row[0]; var role: String = row[1]
		var bat: int = row[2]; var bowl: int = row[3]; var field: int = row[4]; var ovr: int = row[5]
		var style: String = row[7]; var bowl_style: String = row[8]
		var is_f1: bool = PlayerTable.F1_NAMES.has(name)
		var spin := re.search(bowl_style) != null
		var attrs := CricketRules.create_player_attributes("p%d" % i, name, role, style, bowl_style, bat, bowl, field, ovr, is_f1)
		var calc_src := attrs.duplicate()
		calc_src.merge({name = name, role = role, batting = bat, bowling = bowl, fielding = field, overall = ovr}, true)
		var final_ovr: int = PlayerTable.REQUESTED_OVERALL.get(name, CricketRules.calculate_player_overall(calc_src))
		var p := {
			id = "p%d" % i, name = name, role = role, batting = bat, bowling = bowl, fielding = field, overall = final_ovr,
			price = CricketRules.player_base_price_lakhs({name = name, overall = final_ovr, nationalityCategory = attrs.nationalityCategory, role = role, batting = bat, bowling = bowl, fielding = field}),
			left = style == "Left-hand", style = style, bowl = bowl_style, f1 = is_f1,
			timing = CricketRules.jround(bat * 0.72 + ovr * 0.28), power = CricketRules.jround(bat * 0.35 + ovr * 0.65),
			shotSelection = CricketRules.jround(bat * 0.92), technique = CricketRules.jround(bat * 0.95),
			againstPace = CricketRules.jround(bat * 0.97), againstSpin = CricketRules.jround(bat * 0.9),
			running = CricketRules.jround(field * 0.8 + bat * 0.2), pressureHandling = CricketRules.jround((bat + ovr) / 2.0),
			pace = 35 if spin else bowl, swing = 30 if spin else CricketRules.jround(bowl * 0.78),
			seam = 30 if spin else CricketRules.jround(bowl * 0.72), spin = bowl if spin else 25,
			accuracy = bowl, variation = CricketRules.jround(bowl * 0.9), control = CricketRules.jround(bowl * 0.92),
		}
		p.merge(attrs, true)  # Object.assign(base, attributes)
		_players.append(p)

## Original playerPortraitPath(): lowercase, non-alphanumerics -> "-".
static func portrait_slug(n: String) -> String:
	var re := RegEx.create_from_string("[^a-z0-9]+")
	return re.sub(n.to_lower(), "-", true).trim_prefix("-").trim_suffix("-")

static func portrait(n: String) -> Texture2D:
	if _portraits.has(n): return _portraits[n]
	var path := "res://assets/players/%s.webp" % portrait_slug(n)
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load_threaded_get(path) if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE else load(path)
	_portraits[n] = tex
	return tex

## Start loading a portrait on a background thread so the card that shows
## it later appears without a hitch.
static func prefetch(n: String) -> void:
	if _portraits.has(n): return
	var path := "res://assets/players/%s.webp" % portrait_slug(n)
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(path)

static func initials(n: String) -> String:
	var out := ""
	for part in n.split(" ", false):
		out += part[0]
		if out.length() == 2: break
	return out.to_upper()

## Original auction category labels.
static func category(p: Dictionary) -> String:
	if p.price >= 150: return "SUPERSTAR"
	if p.price >= 100: return "ELITE"
	if p.price >= 60: return "PROFESSIONAL"
	return "EMERGING"
