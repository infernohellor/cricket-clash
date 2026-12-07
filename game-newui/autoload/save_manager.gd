extends Node
## Local save slots (replaces the original server database).
## Files: user://saves/<slot>.json  — {version, savedAt, label, state}

signal saved(slot: String)
signal loaded(slot: String)

const VERSION := 1
## Folder of the save slots. The automated tests point this at their own
## folder so they can never touch the player's saves.
var dir := "user://saves":
	set(v):
		dir = v
		DirAccess.make_dir_recursive_absolute(dir)
const AUTOSAVE := "autosave"

func _ready() -> void:
	if Settings.profile() != "": dir = "user://profile_%s/saves" % Settings.profile()
	DirAccess.make_dir_recursive_absolute(dir)

func path(slot: String) -> String:
	return "%s/%s.json" % [dir, slot]

func save_state(slot: String, state: Dictionary, label := "") -> bool:
	var data := {version = VERSION, savedAt = Time.get_datetime_string_from_system(), label = label, state = state}
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(data))
	f.close()
	# Write to a temp file first, then swap, so a crash never leaves a half-written save.
	DirAccess.remove_absolute(path(slot))
	var ok := DirAccess.rename_absolute(tmp, path(slot)) == OK
	if ok: saved.emit(slot)
	return ok

func load_state(slot: String) -> Dictionary:
	if not FileAccess.file_exists(path(slot)): return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	if not parsed is Dictionary or not parsed.has("state"): return {}
	loaded.emit(slot)
	return normalize(parsed.state)

func has_slot(slot: String) -> bool:
	return FileAccess.file_exists(path(slot))

func delete_slot(slot: String) -> void:
	DirAccess.remove_absolute(path(slot))

func list_slots() -> Array:
	var out := []
	for file in DirAccess.get_files_at(dir):
		if not file.ends_with(".json"): continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + file))
		if parsed is Dictionary:
			out.append({slot = file.get_basename(), savedAt = parsed.get("savedAt", ""), label = parsed.get("label", "")})
	out.sort_custom(func(a, b): return a.savedAt > b.savedAt)
	return out

## JSON turns every number into a float; turn whole numbers back into ints so
## comparisons like `teamIndex == 2` and Array.has() keep working after a load.
static func normalize(v):
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floor(v) and absf(v) < 9.0e15 else v
		TYPE_ARRAY:
			return v.map(func(x): return normalize(x))
		TYPE_DICTIONARY:
			var d := {}
			for k in v: d[k] = normalize(v[k])
			return d
	return v
