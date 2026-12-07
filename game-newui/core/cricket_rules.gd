class_name CricketRules
extends RefCounted
## Port of original lib/cricket-game.ts. Every formula is kept 1:1.
## Players are Dictionaries (JSON-saveable). Money is in lakhs.

const ROLES := ["Batter", "Wicketkeeper", "All-rounder", "Bowler"]
const MINIMUM_RESERVE_PER_SLOT_LAKHS := 30
const DEFAULT_PURSE_LAKHS := 13000

## JavaScript Math.round (half rounds toward +infinity).
static func jround(x: float) -> int:
	return int(floor(x + 0.5))

static func clampf2(v: float, lo: float, hi: float) -> float:
	return maxf(lo, minf(hi, v))

static func is_spin_style(style: String) -> bool:
	var re := RegEx.create_from_string("(?i)spin|orthodox|legbreak|offbreak")
	return re.search(style) != null

# ---------------------------------------------------------------- smart spending
static func is_squad_complete(squad_count: int, squad_size: int) -> bool:
	return squad_size > 0 and squad_count >= squad_size

static func has_valid_auction_transactions(team_name: String, player_ids: Array, transactions: Array) -> bool:
	var unique := {}
	for id in player_ids: unique[id] = true
	if unique.size() != player_ids.size(): return false
	var team_sales := transactions.filter(func(t): return t.status == "SOLD" and t.winningTeam == team_name)
	if team_sales.size() != player_ids.size(): return false
	for pid in player_ids:
		var sales := team_sales.filter(func(t): return t.playerId == pid)
		if sales.size() != 1: return false
		var price = sales[0].finalPrice
		if price == null or float(price) <= 0: return false
	return true

static func calculate_smart_spending_reward(original_purse: float, remaining_purse: float, squad_complete: bool, valid_transactions: bool, auction_ended: bool) -> Dictionary:
	var valid_purse := original_purse > 0 and remaining_purse >= 0 and remaining_purse <= original_purse
	var pct = remaining_purse / original_purse * 100.0 if valid_purse else null
	var eligible := valid_purse and squad_complete and valid_transactions and auction_ended
	if not eligible or pct == null or pct < 5:
		return {remainingPursePercent = pct, eligible = eligible, chemistry = 0, tactical = 0}
	if pct < 10: return {remainingPursePercent = pct, eligible = eligible, chemistry = 1, tactical = 0}
	if pct <= 20: return {remainingPursePercent = pct, eligible = eligible, chemistry = 0, tactical = 1}
	return {remainingPursePercent = pct, eligible = eligible, chemistry = 1, tactical = 1}

# ---------------------------------------------------------------- prices
const STAR_BASE_PRICES := {
	"Virat Kohli": 200, "Rohit Sharma": 200, "Jasprit Bumrah": 200, "Hardik Pandya": 200,
	"Suryakumar Yadav": 200, "Shubman Gill": 200, "Rishabh Pant": 200, "Ravindra Jadeja": 200,
	"Sanju Samson": 150, "KL Rahul": 150, "Shreyas Iyer": 150, "Arshdeep Singh": 150,
}

static func player_base_price_lakhs(p: Dictionary) -> int:
	if STAR_BASE_PRICES.has(p.name): return STAR_BASE_PRICES[p.name]
	var ovr: float = p.overall
	var role: String = p.get("role", "")
	var bat: float = p.get("batting", ovr)
	var bowl: float = p.get("bowling", ovr)
	var field: float = p.get("fielding", ovr)
	var role_ability: float
	match role:
		"Bowler": role_ability = bowl
		"All-rounder": role_ability = (bat + bowl) / 2.0
		"Wicketkeeper": role_ability = (bat + field) / 2.0
		_: role_ability = bat
	var r := jround(ovr * 0.65 + role_ability * 0.35)
	if p.get("nationalityCategory", "") == "Overseas" and r >= 90: return 200
	if r >= 94: return 200
	if r >= 90: return 150
	if r >= 86: return 100
	if r >= 83: return 75
	if r >= 80: return 50
	if r >= 75: return 30
	return 20

## "₹1.5 crore" / "₹75 lakh" (Indian grouping, max 2 decimals).
static func format_currency(amount_lakhs: float) -> String:
	var amount := maxi(0, jround(amount_lakhs))
	if amount >= 100:
		var crores := amount / 100.0
		var s := "%.2f" % crores
		s = s.rstrip("0").rstrip(".")
		var parts := s.split(".")
		var whole := _indian_group(parts[0])
		return "₹%s%s crore" % [whole, ("." + parts[1]) if parts.size() > 1 else ""]
	return "₹%d lakh" % amount

static func _indian_group(digits: String) -> String:
	if digits.length() <= 3: return digits
	var last3 := digits.substr(digits.length() - 3)
	var rest := digits.substr(0, digits.length() - 3)
	var out := ""
	while rest.length() > 2:
		out = "," + rest.substr(rest.length() - 2) + out
		rest = rest.substr(0, rest.length() - 2)
	return rest + out + "," + last3

static func bid_increment_lakhs(current: float) -> int:
	if current < 50: return 5
	if current < 200: return 10
	if current < 500: return 20
	if current < 1000: return 25
	return 50

# ---------------------------------------------------------------- attributes
const NATIONALITIES := {
	"Tristan Stubbs": "South Africa", "Jake Fraser-McGurk": "Australia", "Phil Salt": "England", "Shimron Hetmyer": "West Indies", "Ben Duckett": "England", "Pathum Nissanka": "Sri Lanka", "Travis Head": "Australia",
	"Marco Jansen": "South Africa", "Will Jacks": "England", "Cameron Green": "Australia", "Rachin Ravindra": "New Zealand", "Wanindu Hasaranga": "Sri Lanka", "Kamindu Mendis": "Sri Lanka", "Jacob Bethell": "England",
	"Matheesha Pathirana": "Sri Lanka", "Trent Boult": "New Zealand", "Anrich Nortje": "South Africa", "Lockie Ferguson": "New Zealand", "Gerald Coetzee": "South Africa", "Matt Henry": "New Zealand", "Mitchell Starc": "Australia",
	"Noor Ahmad": "Afghanistan", "Keshav Maharaj": "South Africa",
}

const FEATURED := {
	"Virat Kohli": {battingSkill = 96, timing = 96, power = 88, technique = 97, shotSelection = 97, againstPace = 96, againstSpin = 94, pressureHandling = 97, bowlingSkill = 25, accuracy = 35, pace = 30, swing = 25, spin = 20},
	"Rohit Sharma": {battingSkill = 95, timing = 93, power = 99, technique = 91, shotSelection = 90, againstPace = 94, againstSpin = 92, pressureHandling = 92, bowlingSkill = 30, accuracy = 40, pace = 35, swing = 30, spin = 25},
	"Jasprit Bumrah": {battingSkill = 35, timing = 65, power = 45, technique = 65, shotSelection = 65, againstPace = 40, againstSpin = 40, pressureHandling = 95, bowlingSkill = 99, accuracy = 99, pace = 98, swing = 94, spin = 10, variation = 99, deathBowling = 99},
	"Hardik Pandya": {battingSkill = 91, timing = 89, power = 97, technique = 85, shotSelection = 86, againstPace = 90, againstSpin = 86, pressureHandling = 91, bowlingSkill = 87, accuracy = 86, pace = 91, swing = 76, spin = 15, variation = 88, deathBowling = 91},
	"Suryakumar Yadav": {battingSkill = 96, timing = 98, power = 94, technique = 92, shotSelection = 98, againstPace = 96, againstSpin = 95, pressureHandling = 94, bowlingSkill = 15, accuracy = 25, pace = 20, swing = 15, spin = 15},
	"Shubman Gill": {battingSkill = 95, timing = 96, power = 89, technique = 97, shotSelection = 96, againstPace = 94, againstSpin = 93, pressureHandling = 91, bowlingSkill = 20, accuracy = 30, pace = 25, swing = 20, spin = 15},
	"Rishabh Pant": {battingSkill = 92, timing = 90, power = 98, technique = 85, shotSelection = 84, againstPace = 90, againstSpin = 91, pressureHandling = 91, bowlingSkill = 10, accuracy = 20, pace = 15, swing = 10, spin = 10, wicketkeeping = 95},
	"Ravindra Jadeja": {battingSkill = 86, timing = 87, power = 85, technique = 89, shotSelection = 88, againstPace = 87, againstSpin = 91, pressureHandling = 93, bowlingSkill = 95, accuracy = 94, pace = 85, swing = 55, spin = 96, variation = 91, deathBowling = 88},
	"Sanju Samson": {battingSkill = 90, timing = 92, power = 94, technique = 87, shotSelection = 88, againstPace = 91, againstSpin = 89, pressureHandling = 87, bowlingSkill = 10, accuracy = 20, pace = 15, swing = 10, spin = 10, wicketkeeping = 91},
	"Ishan Kishan": {wicketkeeping = 89},
	"Dhruv Jurel": {wicketkeeping = 88},
	"KL Rahul": {battingSkill = 93, timing = 94, power = 86, technique = 96, shotSelection = 96, againstPace = 94, againstSpin = 93, pressureHandling = 90, bowlingSkill = 15, accuracy = 25, pace = 20, swing = 15, spin = 10, wicketkeeping = 92},
	"Shreyas Iyer": {battingSkill = 89, timing = 89, power = 87, technique = 92, shotSelection = 90, againstPace = 87, againstSpin = 95, pressureHandling = 88, bowlingSkill = 20, accuracy = 30, pace = 25, swing = 20, spin = 15},
	"Arshdeep Singh": {battingSkill = 38, timing = 65, power = 48, technique = 65, shotSelection = 65, againstPace = 45, againstSpin = 40, pressureHandling = 87, bowlingSkill = 94, accuracy = 93, pace = 91, swing = 97, spin = 10, variation = 92, deathBowling = 95},
	"Abhishek Sharma": {battingSkill = 94, timing = 92, power = 99, technique = 80, shotSelection = 88, againstPace = 90, againstSpin = 88, pressureHandling = 83, bowlingSkill = 65, accuracy = 62, pace = 35, swing = 30, spin = 70, variation = 58},
	"Phil Salt": {battingSkill = 94, timing = 93, power = 98, technique = 84, shotSelection = 91, againstPace = 93, againstSpin = 89, pressureHandling = 87, wicketkeeping = 90},
	"Trent Boult": {bowlingSkill = 94, accuracy = 91, pace = 88, swing = 99, seam = 93, variation = 86, deathBowling = 88, battingSkill = 38, power = 44},
	"Matheesha Pathirana": {bowlingSkill = 94, accuracy = 88, pace = 94, swing = 73, seam = 91, variation = 97, deathBowling = 99, battingSkill = 28, power = 38},
	"Mitchell Starc": {bowlingSkill = 96, accuracy = 91, pace = 97, swing = 98, seam = 95, variation = 90, deathBowling = 96, battingSkill = 45, power = 57},
	"Rashid Khan": {bowlingSkill = 99, accuracy = 97, spin = 99, variation = 99, deathBowling = 93, battingSkill = 62, power = 70},
	"Rinku Singh": {power = 93, timing = 92, pressureHandling = 94, technique = 83, shotSelection = 88},
}

static func create_player_attributes(player_id: String, name: String, role: String, batting_style: String, bowling_style: String, batting: float, bowling: float, fielding: float, overall: float, is_f1: bool) -> Dictionary:
	var spin := is_spin_style(bowling_style)
	var secondary = null
	if role == "Wicketkeeper": secondary = "Batter"
	elif role == "All-rounder": secondary = "Bowler" if batting >= bowling else "Batter"
	elif role == "Batter" and bowling >= 60: secondary = "Bowler"
	elif role == "Bowler" and batting >= 50: secondary = "Batter"
	var b := {
		playerId = player_id, playerName = name, primaryRole = role, secondaryRole = secondary,
		nationality = NATIONALITIES.get(name, "India"),
		nationalityCategory = "Overseas" if NATIONALITIES.has(name) else "Indian",
		catching = jround(fielding * 0.94), battingStyle = batting_style, bowlingStyle = bowling_style,
		isStarPlayer = FEATURED.has(name), isF1Auction = is_f1,
		battingSkill = int(batting), timing = jround(batting * 0.72 + overall * 0.28),
		power = jround(batting * 0.35 + overall * 0.65), technique = jround(batting * 0.95),
		shotSelection = jround(batting * 0.92), againstPace = jround(batting * 0.97),
		againstSpin = jround(batting * 0.9), runningBetweenWickets = jround(fielding * 0.8 + batting * 0.2),
		pressureHandling = jround((batting + overall) / 2.0), stamina = jround(fielding * 0.55 + overall * 0.45),
		bowlingSkill = int(bowling), accuracy = int(bowling), pace = 35 if spin else int(bowling),
		swing = 30 if spin else jround(bowling * 0.78), seam = 30 if spin else jround(bowling * 0.72),
		spin = int(bowling) if spin else 25, variation = jround(bowling * 0.9),
		deathBowling = jround(bowling * 0.85),
		wicketkeeping = jround(fielding * 0.7 + overall * 0.3) if role == "Wicketkeeper" else jround(fielding * 0.45),
	}
	if role == "Bowler":
		b.battingSkill = mini(b.battingSkill, 55); b.timing = mini(b.timing, 65); b.power = mini(b.power, 60)
		b.technique = mini(b.technique, 65); b.shotSelection = mini(b.shotSelection, 65)
	if role == "Batter" or role == "Wicketkeeper":
		b.bowlingSkill = mini(b.bowlingSkill, 55); b.accuracy = mini(b.accuracy, 55)
		b.variation = mini(b.variation, 55); b.deathBowling = mini(b.deathBowling, 55)
	if FEATURED.has(name):
		b.merge(FEATURED[name], true)
		b.isStarPlayer = true
	return b

## Original components/player-radar-chart.tsx
static func radar_values(p: Dictionary) -> Array:
	var m: Array
	match p.role:
		"Bowler": m = [["BOWLING", p.bowling], ["ACCURACY", p.get("accuracy", p.bowling)], ["PACE", p.get("pace", p.bowling)], ["SWING / SEAM", p.get("swing", p.bowling * 0.8)], ["VARIATION", p.get("variation", p.bowling * 0.9)], ["DEATH", p.get("deathBowling", p.bowling * 0.85)]]
		"All-rounder": m = [["BATTING", p.batting], ["POWER", p.power], ["TECHNIQUE", p.technique], ["BOWLING", p.bowling], ["ACCURACY", p.get("accuracy", p.bowling)], ["FIELDING", p.fielding]]
		"Wicketkeeper": m = [["BATTING", p.batting], ["KEEPING", p.get("wicketkeeping", p.fielding)], ["CATCHING", p.fielding], ["REFLEXES", p.fielding], ["STUMPING", p.get("wicketkeeping", p.fielding)], ["FIELDING", p.fielding]]
		_: m = [["BATTING", p.batting], ["TIMING", p.timing], ["POWER", p.power], ["TECHNIQUE", p.technique], ["SHOT SELECT", p.shotSelection], ["PRESSURE", p.pressureHandling]]
	return m.map(func(x): return {label = x[0], value = clampi(jround(float(x[1])), 0, 100)})

static func calculate_player_overall(p: Dictionary) -> int:
	var values := radar_values(p)
	if p.role == "Bowler" or p.role == "All-rounder":
		var t := 0.0
		for v in values: t += v.value
		return jround(t / values.size())
	if p.role == "Wicketkeeper":
		return jround(p.batting * 0.4 + p.get("wicketkeeping", p.fielding) * 0.35 + p.fielding * 0.25)
	return jround(p.batting * 0.3 + p.timing * 0.18 + p.power * 0.12 + p.technique * 0.16 + p.shotSelection * 0.12 + p.pressureHandling * 0.12)

# ---------------------------------------------------------------- team comparison
static func _avg(values: Array) -> float:
	if values.is_empty(): return 0.0
	var t := 0.0
	for v in values: t += v
	return t / values.size()

static func _player_avg(p: Dictionary, attrs: Array) -> float:
	var vals := []
	for a in attrs:
		if p.has(a) and (typeof(p[a]) == TYPE_INT or typeof(p[a]) == TYPE_FLOAT): vals.append(float(p[a]))
	return _avg(vals)

const BAT_ATTRS := ["battingSkill", "batting", "timing", "power", "technique", "shotSelection", "againstPace", "againstSpin", "runningBetweenWickets", "pressureHandling"]
const BOWL_ATTRS := ["bowlingSkill", "bowling", "accuracy", "pace", "spin", "swing", "seam", "variation", "control", "deathBowling"]

static func calculate_team_comparison(squad: Array) -> Dictionary:
	var batters := squad.filter(func(p): return p.role != "Bowler")
	var bowlers := squad.filter(func(p): return p.role == "Bowler" or p.role == "All-rounder")
	var ars := squad.filter(func(p): return p.role == "All-rounder")
	var batting := jround(_avg(batters.map(func(p): return _player_avg(p, BAT_ATTRS))))
	var bowling := jround(_avg(bowlers.map(func(p): return _player_avg(p, BOWL_ATTRS))))
	var all_rounder := jround(_avg(ars.map(func(p): return (_player_avg(p, BAT_ATTRS) + _player_avg(p, BOWL_ATTRS)) / 2.0)))
	var fielding := jround(_avg(squad.map(func(p): return float(p.fielding))))
	var keeping := 0
	for p in squad:
		if p.role == "Wicketkeeper":
			keeping = jround(p.get("wicketkeeping", p.fielding * 0.7 + p.overall * 0.3))
			break
	var overall := jround(batting * 0.3 + bowling * 0.3 + all_rounder * 0.15 + fielding * 0.15 + keeping * 0.1)
	return {batting = batting, bowling = bowling, allRounder = all_rounder, fielding = fielding, wicketkeeping = keeping, overall = overall}

# ---------------------------------------------------------------- squad requirements
const REQUIREMENT_PRESETS := {
	6: {"Batter": 2, "Wicketkeeper": 1, "All-rounder": 1, "Bowler": 2},
	7: {"Batter": 2, "Wicketkeeper": 1, "All-rounder": 2, "Bowler": 2},
	8: {"Batter": 3, "Wicketkeeper": 1, "All-rounder": 2, "Bowler": 2},
	9: {"Batter": 3, "Wicketkeeper": 1, "All-rounder": 2, "Bowler": 3},
	10: {"Batter": 3, "Wicketkeeper": 1, "All-rounder": 2, "Bowler": 4},
	11: {"Batter": 4, "Wicketkeeper": 1, "All-rounder": 2, "Bowler": 4},
	15: {"Batter": 5, "Wicketkeeper": 1, "All-rounder": 4, "Bowler": 5},
	20: {"Batter": 7, "Wicketkeeper": 2, "All-rounder": 5, "Bowler": 6},
	25: {"Batter": 9, "Wicketkeeper": 2, "All-rounder": 6, "Bowler": 8},
}

static func recommended_requirements(size: int) -> Dictionary:
	return REQUIREMENT_PRESETS.get(size, REQUIREMENT_PRESETS[6]).duplicate()

static func requirements_are_valid(size: int, req: Dictionary) -> bool:
	var total := 0
	for r in ROLES:
		if int(req.get(r, -1)) < 0: return false
		total += int(req[r])
	return total == size

# ---------------------------------------------------------------- purse / bidding
static func average_expected_player_price(records: Array, remaining_pool: Array) -> float:
	var sold := {}
	for r in records:
		if r.status == "SOLD" and r.finalPrice != null and float(r.finalPrice) > 0: sold[r.playerId] = float(r.finalPrice)
	var base := {}
	for p in remaining_pool:
		if float(p.price) > 0 and not base.has(p.id): base[p.id] = float(p.price)
	var sold_avg := _avg(sold.values())
	var base_avg := _avg(base.values())
	if sold_avg == 0: return base_avg
	if base_avg == 0: return sold_avg
	return (sold_avg + base_avg) / 2.0

static func affordability_adjusted_expected_price(budget: float, remaining_slots: int, pool_expected: float) -> float:
	var slots := maxi(0, remaining_slots)
	if slots == 0: return 0.0
	return minf(maxf(0, pool_expected), maxf(0, budget) / slots)

static func required_purse_reserve(remaining_slots: int) -> int:
	return maxi(0, remaining_slots) * MINIMUM_RESERVE_PER_SLOT_LAKHS

static func maximum_allowed_bid(team: Dictionary, squad_size: int, _pool_expected: float) -> int:
	var slots := maxi(0, squad_size - team.squad.size())
	if slots == 0: return 0
	return maxi(0, int(floor(team.budget - required_purse_reserve(slots - 1))))

static func _owns(team: Dictionary, player_id: String) -> bool:
	for m in team.squad:
		if m.id == player_id: return true
	return false

static func can_team_buy(team: Dictionary, player: Dictionary, price: float, squad_size: int, pool_expected: float) -> bool:
	if price < player.price or team.squad.size() >= squad_size or _owns(team, player.id): return false
	return price <= maximum_allowed_bid(team, squad_size, pool_expected)

static func available_team_indices(teams: Array, player: Dictionary, squad_size: int, pool: Array, bid_price = null, records: Array = [], enforce_reserve := true) -> Array:
	var price: float = player.price if bid_price == null else float(bid_price)
	var expected := average_expected_player_price(records, pool.filter(func(c): return c.id != player.id))
	var out := []
	for i in teams.size():
		var t: Dictionary = teams[i]
		var ok: bool
		if price < player.price: ok = false
		elif enforce_reserve: ok = can_team_buy(t, player, price, squad_size, expected)
		else: ok = t.budget >= price and t.squad.size() < squad_size and not _owns(t, player.id)
		if ok: out.append(i)
	return out

# ---------------------------------------------------------------- fixtures
static func round_robin_fixtures(team_count: int) -> Array:
	if team_count < 2: return []
	var e := range(team_count)
	if e.size() % 2 == 1: e.append(-1)
	var fixtures := []
	for rnd in e.size() - 1:
		for m in e.size() / 2:
			var first: int = e[m]
			var second: int = e[e.size() - 1 - m]
			if first >= 0 and second >= 0:
				fixtures.append({round = "ROUND %d" % (rnd + 1), home = first if rnd % 2 == 0 else second, away = second if rnd % 2 == 0 else first})
		var fixed = e[0]
		var rot := e.slice(1)
		rot.push_front(rot.pop_back())
		e = [fixed] + rot
	return fixtures

# ---------------------------------------------------------------- delivery engine
static func calculate_match_pressure(i: Dictionary) -> int:
	var rrr = i.requiredRunRate
	var chase_rate := 0.0 if rrr == null else clampf2((rrr - i.currentRunRate) * 3.1, -8, 30)
	var last_over := clampf2((i.runsRequired - i.ballsRemaining * 1.35) * 1.4, 0, 24) if i.runsRequired != null and i.ballsRemaining <= 6 else 0.0
	var wicket_threat := clampf2((4 - i.wicketsRemaining) * 5, 0, 22)
	var collapse := clampf2(i.recentWickets * 7, 0, 21)
	var dots := clampf2(i.consecutiveDots * 3.2, 0, 16)
	var stage := 12.0 if i.matchStage == "final" else (7.0 if i.matchStage == "semifinal" else 0.0)
	var critical := 8.0 if i.get("criticalDelivery", false) else 0.0
	var bowler_threat := clampf2((i.bowlerQuality - 65) * 0.16, 0, 6)
	return jround(clampf2(12 + chase_rate + last_over + wicket_threat + collapse + dots + stage + critical + bowler_threat, 0, 100))

static func _g(c: Dictionary, key: String, fallback):
	var v = c.get(key)
	return fallback if v == null else v

## House rule (user request, v0.6.1): a side with fewer players on the ground
## than its opponent fields far worse and leaks boundaries, more so for every
## missing player. `gap` is how many players short the fielding side is.
##   field: share of its fielding strength that is left
##   four / six: how much likelier each boundary becomes
static func short_handed(gap: int) -> Dictionary:
	var g := maxi(0, gap)
	return {gap = g, field = pow(0.75, g), four = 1.0 + 0.25 * g, six = 1.0 + 0.12 * g}

## Shares of dismissals that need a fielder, before any short-handed penalty.
static func _caught_share(c: Dictionary) -> float:
	return clampf2(0.42 + (_g(c, "fieldingSkill", 50) - 50) / 500.0, 0.3, 0.54)
static func _run_out_share(c: Dictionary) -> float:
	return clampf2(0.06 + (_g(c, "fieldingSkill", 50) - 50) / 1800.0, 0.035, 0.085)
## Chance that a wicket still falls with a short-handed field (catches and run
## outs are missed; bowled, lbw and stumpings are not).
static func _wickets_kept(c: Dictionary, field: float) -> float:
	if c.get("freeHit", false) == true: return field      # only a run out is possible
	return 1.0 - (_caught_share(c) + _run_out_share(c)) * (1.0 - field)

static func calculate_delivery_probabilities(c: Dictionary) -> Array:
	var short := short_handed(int(_g(c, "fieldGap", 0)))
	var loose: float = 1.0 - short.field
	var batting_skill: float = _g(c, "battingSkill", c.batterSkill)
	var bowling_skill: float = _g(c, "bowlingSkill", c.bowlerSkill)
	var running: float = _g(c, "runningBetweenWickets", c.running)
	var spin_ball: bool = c.bowlingStyle == "spin"
	var matchup_skill: float = _g(c, "againstSpin", batting_skill) if spin_ball else _g(c, "againstPace", batting_skill)
	var pitch: String = c.pitch
	var pitch_movement: float
	if pitch == "overcast" and not spin_ball: pitch_movement = _g(c, "swing", 50) * 0.55 + _g(c, "seam", 50) * 0.45
	elif pitch == "green" and not spin_ball: pitch_movement = _g(c, "seam", 50)
	elif pitch == "dry" and spin_ball: pitch_movement = _g(c, "spin", 50)
	else: pitch_movement = 50
	var pitch_boost := 6.0 if pitch == "flat" else (8.0 if (pitch == "green" and not spin_ball) or (pitch == "dry" and spin_ball) else (6.0 if pitch == "overcast" and not spin_ball else 0.0))
	var matchup_rating := clampf2(matchup_skill * 0.7 + c.technique * 0.3 + (4 if pitch == "flat" else 0) - (pitch_movement - 50) * 0.12, 0, 100)
	var pace_spin_matchup := clampf2((_g(c, "spin", bowling_skill) if spin_ball else _g(c, "pace", bowling_skill)) + pitch_boost, 0, 100)
	var movement_skill: float = _g(c, "spin", pitch_movement) if spin_ball else (_g(c, "swing", 50) + _g(c, "seam", 50)) / 2.0
	var pressure: float = _g(c, "bowlerPressureHandling", c.pressureHandling)
	var death_skill: float = _g(c, "deathBowling", bowling_skill) if c.ballsRemaining <= 12 else bowling_skill
	var match_pressure := clampf2(_g(c, "matchPressure", 0), 0, 100)
	var composure_adj: float = (c.pressureHandling - 50) * match_pressure / 100.0 * 0.08
	var fatigue_adj := clampf2(_g(c, "batterFatigue", 0), 0, 100) * 0.12
	var form_adj := clampf2(_g(c, "form", 0), -10, 10) * 0.2
	var bowl_fatigue_adj := clampf2(_g(c, "bowlerFatigue", 0), 0, 100) * 0.16
	var bowler_form_adj := clampf2(_g(c, "bowlerForm", 0), -10, 10) * 0.14
	var eff_bat: float = batting_skill * 0.25 + c.timing * 0.2 + c.power * 0.15 + c.technique * 0.15 + c.shotSelection * 0.1 + matchup_rating * 0.1 + c.pressureHandling * 0.05 + composure_adj - fatigue_adj + form_adj
	var eff_bowl: float = bowling_skill * 0.25 + c.accuracy * 0.2 + pace_spin_matchup * 0.15 + c.variation * 0.1 + movement_skill * 0.1 + death_skill * 0.1 + pressure * 0.1 - bowl_fatigue_adj + bowler_form_adj + clampf2(_g(c, "teamTacticalRatingBonus", 0), 0, 1) * 0.35
	var qa := clampf2((eff_bat - eff_bowl) / 55.0, -0.8, 0.8)
	var late: bool = c.ballsRemaining <= 12
	var chase_pressure := 0.0 if c.requiredRunRate == null else clampf2((c.requiredRunRate - c.currentRunRate) / 20.0, -0.04, 0.09)
	var attack := clampf2(chase_pressure + (0.035 if late and c.wicketsRemaining > 2 else 0.0) - (0.035 if c.wicketsRemaining <= 2 else 0.0), -0.05, 0.1)
	var pace_difficulty: float = (_g(c, "pace", bowling_skill) + _g(c, "swing", 50) * 0.35 + _g(c, "seam", 50) * 0.25) / 1.6 if not spin_ball else _g(c, "spin", bowling_skill)
	var coverage: float = _g(c, "fieldCoverage", 50) * short.field
	var suppression := clampf2((c.accuracy - 50) / 180.0 + (pace_difficulty - 50) / 250.0 + (c.variation - 50) / 350.0 + (coverage - 50) / 520.0, -0.35, 0.45)
	var pressure_error := clampf2(match_pressure / 100.0 * (50 - c.pressureHandling) / 900.0, -0.025, 0.025)
	var risk := clampf2(attack * 1.8 + (50 - c.shotSelection) / 500.0 - composure_adj / 100.0 + pressure_error + fatigue_adj / 1000.0 + (-0.008 if c.batterEstablished else 0.008), -0.08, 0.12)
	var wide_w := clampf2(0.018 - (c.accuracy - 50) / 5000.0, 0.007, 0.03)
	var nb_w := clampf2(0.008 - (c.accuracy - 50) / 6500.0 + (c.variation - 70) / 12000.0, 0.003, 0.02)
	var movement_pressure := clampf2((pitch_movement - 50) / 1000.0 + pitch_boost / 1000.0, -0.03, 0.05)
	var boundary_form := clampf2((c.timing + c.shotSelection - 100) / 240.0, -0.35, 0.4)
	var power_form := clampf2((c.power - 50) / 150.0, -0.33, 0.33)
	var free_hit: bool = c.get("freeHit", false) == true
	var fh4 := 1.9 + clampf2((c.technique - 50) / 100.0, -0.2, 0.35) if free_hit else 1.0
	var fh6 := 2.45 + clampf2((c.power - 50) / 80.0, -0.3, 0.6) if free_hit else 1.0
	var fh_dot := 0.58 if free_hit else 1.0
	var w := [
		{kind = "runs", runs = 0, batterRuns = 0, legal = true, probability = 0.342 * fh_dot * (1 - 0.3 * loose) * (1 - qa * 0.52 + movement_pressure - attack * 0.45)},
		{kind = "runs", runs = 1, batterRuns = 1, legal = true, probability = 0.37 * (1 + qa * 0.2 + (running - 50) / 300.0 - movement_pressure * 0.35)},
		{kind = "runs", runs = 2, batterRuns = 2, legal = true, probability = 0.082 * (1 + 0.5 * loose) * (1 + qa * 0.3 + (running - 50) / 250.0)},
		{kind = "runs", runs = 3, batterRuns = 3, legal = true, probability = 0.014 * (1 + 0.5 * loose) * (1 + qa * 0.25 + (running - 50) / 400.0)},
		{kind = "runs", runs = 4, batterRuns = 4, legal = true, probability = 0.121 * fh4 * short.four * (1 + qa * 0.72 + boundary_form * 0.35 - suppression + attack * 1.8 - movement_pressure)},
		{kind = "runs", runs = 6, batterRuns = 6, legal = true, probability = 0.034 * fh6 * short.six * (1 + qa * 0.7 + power_form - suppression * 1.2 + attack * 2.5 - movement_pressure)},
		{kind = "wicket", runs = 0, batterRuns = 0, legal = true, probability = 0.037 * (0.14 if free_hit else 1.0) * _wickets_kept(c, short.field) * (1 - qa * 0.9 + risk * 2 + movement_pressure)},
		{kind = "wide", runs = 1, batterRuns = 0, legal = false, probability = wide_w},
		{kind = "no-ball", runs = 1, batterRuns = 0, legal = false, probability = nb_w},
		{kind = "bye", runs = 1, batterRuns = 0, legal = true, probability = 0.018},
		{kind = "leg-bye", runs = 1, batterRuns = 0, legal = true, probability = 0.025},
	]
	var total := 0.0
	for o in w:
		o.probability = maxf(0.0001, o.probability)
		total += o.probability
	for o in w: o.probability /= total
	return w

## `rand` is a Callable returning a float in [0,1).
static func simulate_delivery(c: Dictionary, rand: Callable) -> Dictionary:
	var probs := calculate_delivery_probabilities(c)
	var roll := clampf2(rand.call(), 0, 0.999999999)
	var outcome: Dictionary = probs[-1]
	for cand in probs:
		roll -= cand.probability
		if roll < 0:
			outcome = cand
			break
	if outcome.kind == "wicket":
		if c.get("freeHit", false) == true: return {kind = "wicket", runs = 0, batterRuns = 0, legal = true, dismissal = "run out"}
		var danger: float = rand.call()
		var field: float = short_handed(int(_g(c, "fieldGap", 0))).field
		var kept := _wickets_kept(c, field)
		var caught := _caught_share(c) * field / kept
		var run_out := _run_out_share(c) * field / kept
		var rem := 1 - caught - run_out
		var stump := clampf2(0.08 + (_g(c, "wicketkeeping", 50) - 50) / 1000.0, 0.03, 0.13)
		var d := "hit wicket"
		if danger < caught: d = "caught"
		elif danger < caught + rem * 0.5: d = "bowled"
		elif danger < caught + rem * 0.88: d = "lbw"
		elif danger < caught + rem * (0.88 + stump): d = "stumped"
		elif danger < caught + rem * (0.88 + stump) + run_out: d = "run out"
		return {kind = "wicket", runs = 0, batterRuns = 0, legal = true, dismissal = d}
	if outcome.kind == "wide":
		return {kind = "wide", runs = 2 if rand.call() < 0.08 else 1, batterRuns = 0, legal = false}
	if outcome.kind == "no-ball":
		var ex := clampf2(0.24 + (c.power - 50) * 0.0025 + (c.timing - 50) * 0.002 - (c.accuracy - 50) * 0.0015, 0.04, 0.52)
		var r: float = rand.call()
		var br := 4 if r < ex * 0.42 else (6 if r < ex * 0.68 else (2 if r < ex * 0.84 else (1 if r < ex else 0)))
		return {kind = "no-ball", runs = 1 + br, batterRuns = br, legal = false}
	return {kind = outcome.kind, runs = outcome.runs, batterRuns = outcome.batterRuns, legal = outcome.legal}
