class_name FranchiseData
extends Resource

@export var id := ""
@export var name := ""
@export var abbreviation := ""
@export var color := Color.WHITE
@export var accent := Color.WHITE
@export var city := ""

func to_dict() -> Dictionary:
	return {id = id, name = name, abbreviation = abbreviation, color = "#" + color.to_html(false)}
