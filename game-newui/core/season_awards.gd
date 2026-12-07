class_name SeasonAwards
extends RefCounted
## Original TournamentAwards: season leaders from the accumulated stats.
## A leader needs at least one run / wicket / six (the original crowned a 0).

static func impact(p: Dictionary) -> int:
	return int(p.runs) + int(p.wickets) * 20 + int(p.catches) * 8

static func _best(stats: Array, score: Callable, ok: Callable = func(_p): return true):
	var best = null
	var bs := -INF
	for p in stats:
		if not ok.call(p): continue
		var v: float = score.call(p)
		if best == null or v > bs:
			best = p
			bs = v
	return best

## [{id, label, player (or null), value}]
static func list(stats: Array) -> Array:
	var mvp = _best(stats, func(p): return impact(p) + int(p.awards) * 30)
	var orange = _best(stats, func(p): return p.runs, func(p): return p.runs > 0)
	var purple = _best(stats, func(p): return p.wickets, func(p): return p.wickets > 0)
	var sixes = _best(stats, func(p): return p.sixes, func(p): return p.sixes > 0)
	var sr = _best(stats, func(p): return p.runs * 100.0 / p.balls, func(p): return p.balls >= 5)
	var eco = _best(stats, func(p): return -(p.conceded / float(p.overs)), func(p): return p.overs >= 1)
	var best = _best(stats, func(p): return impact(p))
	return [
		{id = "mvp", label = "MVP", player = mvp, value = "%d POTM · %d IMPACT" % [mvp.awards, impact(mvp)] if mvp else "—"},
		{id = "orange", label = "ORANGE CAP", player = orange, value = "%d RUN%s" % [orange.runs, "" if orange.runs == 1 else "S"] if orange else "NO RUNS YET"},
		{id = "purple", label = "PURPLE CAP", player = purple, value = "%d WICKET%s" % [purple.wickets, "" if purple.wickets == 1 else "S"] if purple else "NO WICKETS YET"},
		{id = "sixes", label = "MOST SIXES", player = sixes, value = "%d SIX%s" % [sixes.sixes, "" if sixes.sixes == 1 else "ES"] if sixes else "NO SIXES YET"},
		{id = "sr", label = "BEST STRIKE RATE", player = sr, value = "%.1f SR" % (sr.runs * 100.0 / sr.balls) if sr else "5+ BALLS REQUIRED"},
		{id = "eco", label = "BEST ECONOMY", player = eco, value = "%.2f ECON" % (eco.conceded / float(eco.overs)) if eco else "1+ OVER REQUIRED"},
		{id = "best", label = "BEST PERFORMANCE", player = best, value = "%d RUNS · %d W" % [best.runs, best.wickets] if best else "—"},
	]

## The team a player belongs to this season ({} when not found).
static func team_of(s: Dictionary, player: String) -> Dictionary:
	for t in s.teams:
		for p in t.squad:
			if p.name == player: return t
	return {}
