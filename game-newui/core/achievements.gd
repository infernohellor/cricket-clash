class_name Achievements
extends RefCounted
## Unlockable achievements (new in the Godot version). Pure rules: each check
## takes plain game data and returns a detail text when earned, "" when not.
## They are awarded to the device, not to one player, and never change play.

const TIERS := {"bronze": Color("d9a27a"), "silver": Color("c9d3e3"), "gold": Color("f3b941")}

const LIST := [
	# auction
	{id = "hammer", group = "AUCTION", tier = "bronze", icon = "🔨", title = "Under the Hammer", desc = "Complete an auction."},
	{id = "full_house", group = "AUCTION", tier = "silver", icon = "🏟", title = "Full House", desc = "Finish an auction with every squad full."},
	{id = "blockbuster", group = "AUCTION", tier = "silver", icon = "💰", title = "Blockbuster", desc = "Buy a player for ₹15 crore or more."},
	{id = "bargain", group = "AUCTION", tier = "silver", icon = "🏷", title = "Daylight Robbery", desc = "Buy a player rated 88 or more at base price in a regular lot."},
	{id = "poker_face", group = "AUCTION", tier = "gold", icon = "🃏", title = "Poker Face", desc = "Win a sealed-bid star by a single bid step."},
	{id = "galactico", group = "AUCTION", tier = "gold", icon = "🌟", title = "Galácticos", desc = "Own three star players in one squad."},
	{id = "smart_money", group = "AUCTION", tier = "silver", icon = "💡", title = "Smart Money", desc = "Earn both Smart Spending bonuses with one team."},
	{id = "elite_xi", group = "AUCTION", tier = "gold", icon = "🛡", title = "Elite Squad", desc = "Build a full squad averaging 87 or more."},
	# match
	{id = "opening_day", group = "MATCH", tier = "bronze", icon = "🏏", title = "Opening Day", desc = "Finish a match."},
	{id = "fifty", group = "MATCH", tier = "bronze", icon = "🖐", title = "Raise the Bat", desc = "A batter scores 50 in an innings."},
	{id = "century", group = "MATCH", tier = "gold", icon = "💯", title = "Three Figures", desc = "A batter scores 100 in an innings."},
	{id = "four_for", group = "MATCH", tier = "bronze", icon = "🎯", title = "Four-for", desc = "A bowler takes 4 wickets in an innings."},
	{id = "five_for", group = "MATCH", tier = "gold", icon = "🖐", title = "Five-star Spell", desc = "A bowler takes 5 wickets in an innings."},
	{id = "hat_trick", group = "MATCH", tier = "gold", icon = "🎩", title = "Hat-trick", desc = "A bowler takes wickets with three balls in a row."},
	{id = "maiden", group = "MATCH", tier = "bronze", icon = "🧱", title = "Brick Wall", desc = "Bowl a maiden over."},
	{id = "big_over", group = "MATCH", tier = "silver", icon = "💥", title = "Mayhem", desc = "Score 24 or more in one over."},
	{id = "six_hitters", group = "MATCH", tier = "silver", icon = "🚀", title = "Over the Ropes", desc = "One team hits 10 sixes in an innings."},
	{id = "two_hundred", group = "MATCH", tier = "silver", icon = "📈", title = "Two Hundred Club", desc = "Reach 200 in an innings."},
	{id = "one_run", group = "MATCH", tier = "silver", icon = "😰", title = "Heart in Mouth", desc = "Win a match by 1 run or 1 wicket."},
	{id = "last_ball", group = "MATCH", tier = "gold", icon = "⏱", title = "Last-ball Thriller", desc = "Complete a chase with the last ball of the match."},
	{id = "ten_wickets", group = "MATCH", tier = "silver", icon = "🦁", title = "No Wicket Lost", desc = "Win a chase without losing a wicket."},
	{id = "giant_killer", group = "MATCH", tier = "silver", icon = "🗡", title = "Giant Killers", desc = "Beat a team whose average rating is at least 3 higher."},
	# tournament
	{id = "champions", group = "TOURNAMENT", tier = "silver", icon = "🏆", title = "Champions", desc = "Crown a tournament champion."},
	{id = "invincibles", group = "TOURNAMENT", tier = "gold", icon = "👑", title = "Invincibles", desc = "Win a tournament of three or more teams without losing a match."},
	{id = "from_fourth", group = "TOURNAMENT", tier = "gold", icon = "🧗", title = "From Fourth to First", desc = "Win the final after finishing fourth in the league."},
	{id = "double_cap", group = "TOURNAMENT", tier = "gold", icon = "🧢", title = "Both Caps", desc = "One team takes the Orange Cap and the Purple Cap."},
	{id = "dynasty", group = "TOURNAMENT", tier = "gold", icon = "🏛", title = "Dynasty", desc = "The same participant wins three tournaments."},
	{id = "scorebook", group = "TOURNAMENT", tier = "silver", icon = "📰", title = "Bound Volumes", desc = "Collect 25 Gazette editions."},
	{id = "thousand", group = "TOURNAMENT", tier = "gold", icon = "⭐", title = "Career Thousand", desc = "One player scores 1,000 career runs."},
	# scout
	{id = "mission", group = "SCOUT MODE", tier = "silver", icon = "🕵", title = "Mission Accomplished", desc = "Complete a secret Scout objective."},
	{id = "declassified", group = "SCOUT MODE", tier = "bronze", icon = "🗂", title = "Declassified", desc = "Open the intelligence files after a final."},
	{id = "double_agent", group = "SCOUT MODE", tier = "gold", icon = "🎭", title = "Double Agent", desc = "Win the title and complete your secret objective."},
]

static func by_id(id: String) -> Dictionary:
	for a in LIST:
		if a.id == id: return a
	return {}

static func _avg(squad: Array) -> float:
	if squad.is_empty(): return 0.0
	var t := 0.0
	for p in squad: t += float(p.overall)
	return t / squad.size()

## After an auction: {id: detail}
static func auction(s: Dictionary) -> Dictionary:
	var out := {}
	var size := int(s.config.squadSize)
	out["hammer"] = s.tournamentName
	if s.teams.size() and s.teams.all(func(t): return t.squad.size() >= size): out["full_house"] = "%d full squads" % s.teams.size()
	for r in s.auctionRecords:
		if r.status != "SOLD": continue
		var p := PlayerDB.by_id(r.playerId)
		var price := int(r.finalPrice)
		var who := "%s to %s" % [r.playerName, r.winningTeam]
		if price >= 1500 and not out.has("blockbuster"): out["blockbuster"] = "%s for %s" % [who, CricketRules.format_currency(price)]
		if not p.is_empty() and not p.f1 and int(p.overall) >= 88 and price <= int(p.price): out["bargain"] = "%s for %s" % [who, CricketRules.format_currency(price)]
		var m = r.get("sealedMargin")
		if m != null and int(m) > 0 and int(m) <= CricketRules.bid_increment_lakhs(price - int(m)): out["poker_face"] = "%s, %s clear" % [who, CricketRules.format_currency(int(m))]
	for t in s.teams:
		var stars: int = t.squad.filter(func(p): return p.f1).size()
		if stars >= 3: out["galactico"] = "%s: %d stars" % [t.name, stars]
		var b = t.get("smartSpending")
		if b is Dictionary and int(b.get("chemistry", 0)) > 0 and int(b.get("tactical", 0)) > 0: out["smart_money"] = t.name
		if t.squad.size() >= size and _avg(t.squad) >= 87.0: out["elite_xi"] = "%s: %.1f average" % [t.name, _avg(t.squad)]
	return out

## After a match. `r` is the full MatchSim result (with deliveries).
static func match_done(s: Dictionary, r: Dictionary, editions: Array, totals: Dictionary) -> Dictionary:
	var out := {}
	out["opening_day"] = r.comment
	var total := int(s.config.overs) * 6
	for inn in r.innings:
		var bt: Dictionary = s.teams[int(inn.battingTeamIndex)]
		var sixes := 0
		for c in inn.battingStats:
			sixes += int(c.sixes)
			if int(c.runs) >= 50: out["fifty"] = "%s, %d" % [c.name, int(c.runs)]
			if int(c.runs) >= 100: out["century"] = "%s, %d" % [c.name, int(c.runs)]
		if sixes >= 10: out["six_hitters"] = "%s hit %d sixes" % [bt.name, sixes]
		if int(inn.score) >= 200: out["two_hundred"] = "%s, %d/%d" % [bt.name, int(inn.score), int(inn.wickets)]
		for n in inn.bowlingStats:
			var f: Dictionary = inn.bowlingStats[n]
			if int(f.wickets) >= 4: out["four_for"] = "%s, %d/%d" % [n, int(f.wickets), int(f.runs)]
			if int(f.wickets) >= 5: out["five_for"] = "%s, %d/%d" % [n, int(f.wickets), int(f.runs)]
		_overs(inn, out)
	var w := int(r.winner)
	var second: Dictionary = r.innings[1]
	var chased: bool = int(second.battingTeamIndex) == w
	if RegEx.create_from_string("win by 1 (run|wicket)\\b").search(r.comment): out["one_run"] = r.comment
	if chased and int(second.legalBalls) == total and second.deliveries.size() and second.deliveries[-1].legal: out["last_ball"] = r.comment
	if chased and int(second.wickets) == 0: out["ten_wickets"] = r.comment
	var l := int(r.away) if w == int(r.home) else int(r.home)
	var gap := _avg(s.teams[l].squad) - _avg(s.teams[w].squad)
	if gap >= 3.0: out["giant_killer"] = "%s beat a team rated %.1f higher" % [s.teams[w].name, gap]
	if editions.size() >= 25: out["scorebook"] = "%d editions" % editions.size()
	for p in totals.values():
		if p.runs >= 1000: out["thousand"] = "%s, %d runs" % [p.name, p.runs]
	return out

## Hat-tricks, maidens and big overs from the ball-by-ball log.
static func _overs(inn: Dictionary, out: Dictionary) -> void:
	var streak := {}        # bowler -> wickets with consecutive balls
	var over_runs := 0
	var conceded := 0
	var balls := 0
	for d in inn.deliveries:
		var wicket: bool = d.get("dismissal") != null and d.dismissal != "run out"
		# a ball that takes no wicket ends the run; wides and no-balls count as balls in between
		streak[d.bowler] = int(streak.get(d.bowler, 0)) + 1 if wicket else 0
		if streak[d.bowler] >= 3: out["hat_trick"] = d.bowler
		over_runs += int(d.runs)
		var txt := String(d.outcome)
		if not (txt.begins_with("BYE") or txt.begins_with("LEG BYE")): conceded += int(d.runs)
		if d.legal: balls += 1
		if d.legal and balls == 6:
			if conceded == 0: out["maiden"] = d.bowler
			if over_runs >= 24: out["big_over"] = "%d runs off %s" % [over_runs, d.bowler]
			over_runs = 0; conceded = 0; balls = 0

## After the tournament's last match. `season` is Career's season record.
static func season_done(s: Dictionary, season: Dictionary, seasons: Array) -> Dictionary:
	var out := {}
	out["champions"] = season.champion.name
	if s.teams.size() >= 3:
		if int(season.champion.get("losses", 1)) == 0: out["invincibles"] = season.champion.name
		if int(season.champion.get("seed", 0)) == 4: out["from_fourth"] = season.champion.name
	var ot: Array = season.leaders.orangeCap.map(func(x): return x.teamName)
	for x in season.leaders.purpleCap:
		if ot.has(x.teamName): out["double_cap"] = x.teamName
	var n := {}
	for x in seasons:
		var k := String(x.champion.participant).strip_edges().to_lower()
		n[k] = int(n.get(k, 0)) + 1
		# "Player 1" is a seat, not a person
		if n[k] >= 3 and not RegEx.create_from_string("^player \\d$").search(k): out["dynasty"] = "%s: %d titles" % [x.champion.participant, n[k]]
	return out

## Scout achievements wait until the files are opened, so a pop-up can never
## give a secret away.
static func scout_files_opened(assignments: Array, champion_index: int) -> Dictionary:
	var out := {"declassified": "Intelligence report opened"}
	for a in assignments:
		if not a.status in ["SUCCESS", "ACTIVATED"]: continue
		var d := "%s: %s" % [a.participantName, ScoutMode.card(a.cardId).title]
		out["mission"] = d
		if int(a.teamIndex) == champion_index: out["double_agent"] = d
	return out
