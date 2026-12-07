class_name PlayerData
extends Resource
## Typed view of one player. The game logic works on the matching Dictionary
## (see `to_dict`) so squads and auctions can be saved straight to JSON.

@export var id := ""
@export var name := ""
@export_enum("Batter", "Wicketkeeper", "All-rounder", "Bowler") var role := "Batter"
@export var batting := 0
@export var bowling := 0
@export var fielding := 0
@export var overall := 0
@export var price := 0
@export var batting_style := ""
@export var bowling_style := ""
@export var nationality := "India"
@export var overseas := false
@export var f1_star := false
@export var featured := false
@export var portrait: Texture2D
@export var attributes := {}

func to_dict() -> Dictionary:
	return attributes.duplicate(true)

static func from_dict(d: Dictionary) -> PlayerData:
	var p := PlayerData.new()
	p.id = d.id; p.name = d.name; p.role = d.role
	p.batting = d.batting; p.bowling = d.bowling; p.fielding = d.fielding
	p.overall = d.overall; p.price = d.price
	p.batting_style = d.style; p.bowling_style = d.bowl
	p.nationality = d.nationality; p.overseas = d.nationalityCategory == "Overseas"
	p.f1_star = d.f1; p.featured = d.isStarPlayer
	p.portrait = PlayerDB.portrait(d.name)
	p.attributes = d.duplicate(true)
	return p
