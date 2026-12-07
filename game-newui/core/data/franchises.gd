class_name Franchises
extends RefCounted
## The ten IPL-inspired franchises from the original game (ids, names, colours unchanged).

const LIST := [
	{id = "csk", name = "Chennai Super Kings", abbreviation = "CSK", color = "#f4c21b", city = "Chennai"},
	{id = "dc", name = "Delhi Capitals", abbreviation = "DC", color = "#1976d2", city = "Delhi"},
	{id = "gt", name = "Gujarat Titans", abbreviation = "GT", color = "#263b61", city = "Ahmedabad"},
	{id = "kkr", name = "Kolkata Knight Riders", abbreviation = "KKR", color = "#6f3c91", city = "Kolkata"},
	{id = "lsg", name = "Lucknow Super Giants", abbreviation = "LSG", color = "#11a7bf", city = "Lucknow"},
	{id = "mi", name = "Mumbai Indians", abbreviation = "MI", color = "#005ca8", city = "Mumbai"},
	{id = "pbks", name = "Punjab Kings", abbreviation = "PBKS", color = "#d7193f", city = "Mohali"},
	{id = "rr", name = "Rajasthan Royals", abbreviation = "RR", color = "#ed4b9b", city = "Jaipur"},
	{id = "rcb", name = "Royal Challengers Bengaluru", abbreviation = "RCB", color = "#c62828", city = "Bengaluru"},
	{id = "srh", name = "Sunrisers Hyderabad", abbreviation = "SRH", color = "#f36b21", city = "Hyderabad"},
]

## Original default per-team key pairs [bid, pass].
const DEFAULT_KEYS := [["q", "a"], ["w", "s"], ["e", "d"], ["r", "f"], ["u", "j"], ["i", "k"]]
## Original default squad size per number of teams.
const SQUAD_DEFAULT := {2: 11, 3: 9, 4: 8, 5: 7, 6: 6}

static func get_by_id(id: String) -> Dictionary:
	for f in LIST:
		if f.id == id: return f
	return {}

static func resource(id: String) -> FranchiseData:
	var f := get_by_id(id)
	var r := FranchiseData.new()
	r.id = f.id; r.name = f.name; r.abbreviation = f.abbreviation; r.city = f.city
	r.color = Color(f.color); r.accent = Color(f.color).lightened(0.35)
	return r
