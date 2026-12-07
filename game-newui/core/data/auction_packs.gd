class_name AuctionPacks
extends RefCounted
## Port of original lib/auction-packs.ts.

const PACKS := [
	{id = "f1", name = "STAR AUCTION", description = "The game's marquee stars, sold by sealed bid."},
	{id = "top", name = "TOP PLAYERS", description = "Elite stars and proven match-winners."},
	{id = "value", name = "SILVER / VALUE", description = "Affordable picks with room to build a squad."},
	{id = "indian", name = "INDIAN PLAYERS", description = "A full range of India-qualified talent."},
	{id = "overseas", name = "OVERSEAS PLAYERS", description = "International stars and specialists."},
	{id = "batters", name = "BATTERS", description = "Top-order, middle-order and finishers."},
	{id = "allrounders", name = "ALL-ROUNDERS", description = "Flexible players who contribute in both disciplines."},
	{id = "pace", name = "FAST BOWLERS", description = "Powerplay swing, pace and death specialists."},
	{id = "spin", name = "SPIN BOWLERS", description = "Wrist spin, finger spin and mystery options."},
	{id = "keepers", name = "WICKETKEEPERS", description = "Glovework plus batting depth."},
	{id = "emerging", name = "EMERGING TALENTS", description = "Young prospects ready to break through."},
	{id = "real", name = "REAL AUCTION PACK", description = "A rerollable, balanced mix across roles, tiers and nationalities."},
]

static func role_of(p: Dictionary) -> String:
	return "Wicketkeeper" if p.role.to_lower().contains("keeper") else p.role

static func is_spin(p: Dictionary) -> bool:
	return RegEx.create_from_string("(?i)spin|orthodox|leg.?spin|off.?spin|wrist spin|mystery").search(p.bowl) != null

static func is_pace(p: Dictionary) -> bool:
	return RegEx.create_from_string("(?i)fast|pace|medium|swing|seam").search(p.bowl) != null

static func is_overseas(p: Dictionary) -> bool:
	return p.get("nationalityCategory", "Indian") == "Overseas"

static func selects(pack_id: String, p: Dictionary) -> bool:
	match pack_id:
		"f1": return p.f1
		"top": return p.overall >= 90
		"value": return p.overall < 86 or p.price <= 75
		"indian": return not is_overseas(p)
		"overseas": return is_overseas(p)
		"batters": return role_of(p) == "Batter"
		"allrounders": return role_of(p) == "All-rounder"
		"pace": return role_of(p) == "Bowler" and is_pace(p)
		"spin": return role_of(p) == "Bowler" and is_spin(p)
		"keepers": return role_of(p) == "Wicketkeeper"
		"emerging": return p.overall < 86
	return false

static func pack_players(pack_id: String, players: Array) -> Array:
	return players.filter(func(p): return selects(pack_id, p))

## Original LCG (Math.imul(v,1664525)+1013904223 >>> 0) so a seed gives a repeatable pack.
static func make_balanced_pack(players: Array, size := 60, seed := -1) -> Array:
	var state := [seed if seed >= 0 else int(Time.get_unix_time_from_system() * 1000) & 0xFFFFFFFF]
	var rnd := func() -> float:
		state[0] = (state[0] * 1664525 + 1013904223) & 0xFFFFFFFF
		return state[0] / 4294967296.0
	var shuffled := players.duplicate()
	for i in range(shuffled.size() - 1, 0, -1):
		var j := int(rnd.call() * (i + 1))
		var t = shuffled[i]; shuffled[i] = shuffled[j]; shuffled[j] = t
	var roles := ["Batter", "Wicketkeeper", "All-rounder", "Bowler"]
	var target := mini(size, players.size())
	var role_targets := [0.27, 0.14, 0.25, 0.34].map(func(v): return int(floor(target * v)))
	var selected := []
	for ri in roles.size():
		var bucket := shuffled.filter(func(p): return role_of(p) == roles[ri])
		selected.append_array(bucket.slice(0, role_targets[ri]))
	var ids := {}
	for p in selected: ids[p.id] = true
	var tier := func(p): return 0 if p.overall >= 90 else (1 if p.overall >= 85 else 2)
	var remaining := shuffled.filter(func(p): return not ids.has(p.id))
	var keyed := remaining.map(func(p): return [tier.call(p), rnd.call(), p])
	keyed.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	remaining = keyed.map(func(k): return k[2])
	while selected.size() < target and not remaining.is_empty():
		var idx := -1
		for k in remaining.size():
			var p: Dictionary = remaining[k]
			var same := selected.filter(func(x): return is_overseas(x) == is_overseas(p)).size()
			if same < ceili(target * (0.55 if is_overseas(p) else 0.48)):
				idx = k
				break
		selected.append(remaining.pop_at(maxi(idx, 0)))
	return selected.slice(0, target)

static func summarize(players: Array) -> Dictionary:
	var total := 0
	var highest = null
	var roles := {}
	var overseas := 0
	for p in players:
		total += p.overall
		if highest == null or p.overall > highest.overall: highest = p
		var r := role_of(p)
		roles[r] = roles.get(r, 0) + 1
		if is_overseas(p): overseas += 1
	return {average = CricketRules.jround(float(total) / players.size()) if players.size() else 0, highest = highest, roles = roles, indian = players.size() - overseas, overseas = overseas}
