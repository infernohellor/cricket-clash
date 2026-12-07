class_name ScoutMode
extends RefCounted
## Port of original lib/scout-mode.ts. State is a plain Dictionary; every
## function returns a new/updated state, like the original.

const MAX_SPONSORED_BID_LAKHS := 2000   # ₹20 crore (original ₹100 crore; rebalanced v0.4.1)

const DECK := [
	{id = "breakout-star", title = "THE BREAKOUT STAR", category = "PLAYER INTELLIGENCE", rarity = "RARE",
		description = "A private scouting report flags one player already in the active Real Auction Pack as a better in-game prospect than the public rating suggests.",
		objective = "Win the auction for the exact player in your dossier.",
		effect = "The named player receives a hidden +2 to +5 boost on one relevant match skill. Their displayed auction ratings stay unchanged.",
		duration = "The purchased player keeps the hidden boost for this tournament.", maxCopies = 1},
	{id = "underdog-project", title = "THE UNDERDOG PROJECT", category = "SECRET MISSION", rarity = "UNCOMMON",
		description = "Build around overlooked signings from the existing Real Auction Pack and make the numbers matter on match day.",
		objective = "Keep at least two purchased players with original OVR 80 or below, then win a completed league match while both remain in your squad.",
		effect = "Permanently add +2 to the team's effective batting attributes in subsequent matches only.",
		duration = "Active for the rest of this tournament after the objective is completed.", maxCopies = 2},
	{id = "pookie-sabanth-deal", title = "THE POOKIE SABANTH DEAL", category = "FINANCIAL INTELLIGENCE", rarity = "RARE",
		description = "A mysterious sponsor covers the highest eligible regular-auction signing won by your team.",
		objective = "Win at least one regular Real Auction Pack player for ₹20 crore or less.",
		effect = "Pookie Sabanth covers your team's highest eligible winning bid; the rest of the purse is charged normally.",
		duration = "The highest eligible signing is selected throughout the auction; the final purse includes the sponsorship.", maxCopies = 2},
	{id = "comeback-clause", title = "THE COMEBACK CLAUSE", category = "SPECIAL OPERATION", rarity = "UNCOMMON",
		description = "A sealed emergency order is waiting for the first league defeat.",
		objective = "Lose a completed league match, then use the operation in your next completed match.",
		effect = "Temporarily add +1 to batting, bowling, and fielding attributes for the entire team.",
		duration = "The next completed match only. It cannot be retriggered or stacked.", maxCopies = 2},
]

static func card(card_id: String) -> Dictionary:
	for c in DECK:
		if c.id == card_id: return c
	return {}

static func _rindex(length: int, rand: Callable) -> int:
	return mini(length - 1, int(floor(clampf(rand.call(), 0, 0.999999) * length)))

static func create_state(enabled := false, tournament_id := "") -> Dictionary:
	return {enabled = enabled, tournamentId = tournament_id, assignments = [], distributionIndex = 0,
		cardVisible = false, distributionComplete = false, declassified = false, sponsoredSignings = []}

## teams: [{id, index, participantName}], pool: [{id,name,role,overall,price,f1}]
static func assign_cards(teams: Array, pool: Array, tournament_id: String, rand: Callable) -> Array:
	assert(teams.size() >= 2 and teams.size() <= 6, "Scout Mode supports two to six participants.")
	var unique := {}
	for p in pool:
		if p.get("id", "") != "" and p.get("name", "") != "" and not p.get("f1", false): unique[p.id] = p
	var players := unique.values()
	var defs := DECK.filter(func(c): return c.id != "breakout-star" or players.size() > 0)
	var copies := {}
	var out := []
	for team in teams:
		var unused := defs.filter(func(c): return not copies.has(c.id))
		var available := unused if unused.size() else defs.filter(func(c): return copies.get(c.id, 0) < c.maxCopies)
		assert(available.size() > 0, "The configured Scout deck does not have enough assignments for this tournament.")
		var c: Dictionary = available[_rindex(available.size(), rand)]
		copies[c.id] = copies.get(c.id, 0) + 1
		var a := {assignmentId = "%s:%s:%s" % [tournament_id, team.id, c.id], tournamentId = tournament_id, cardId = c.id,
			teamId = team.id, teamIndex = team.index, participantName = team.participantName, status = "ASSIGNED",
			qualifyingPlayerIds = [], qualifyingPlayerNames = [], qualifyingPlayerOveralls = {}}
		if c.id == "breakout-star":
			var target: Dictionary = players[_rindex(players.size(), rand)]
			var attrs := ["bowlingSkill"] if target.role == "Bowler" else (["battingSkill", "bowlingSkill"] if target.role == "All-rounder" else ["battingSkill"])
			a.targetPlayerId = target.id
			a.targetPlayerName = target.name
			a.targetOriginalOverall = target.overall
			a.hiddenAttribute = attrs[_rindex(attrs.size(), rand)]
			a.hiddenImprovement = [2, 3, 4, 5][_rindex(4, rand)]
		out.append(a)
	return out

static func reconcile_targets(state: Dictionary, pool: Array) -> Dictionary:
	if not state.enabled: return state
	var active := {}
	for p in pool:
		if p.get("id", "") != "" and not p.get("f1", false): active[p.id] = true
	var s := state.duplicate(true)
	for a in s.assignments:
		if a.cardId != "breakout-star" or a.status != "ASSIGNED" or not a.has("targetPlayerId") or active.has(a.targetPlayerId): continue
		a.status = "FAILED"
		for k in ["targetPlayerId", "targetPlayerName", "targetOriginalOverall", "hiddenAttribute", "hiddenImprovement"]: a.erase(k)
		a.resultDetails = "The target left the active Real Auction Pack before bidding; no player boost was applied."
	return s

static func note_pursuit(state: Dictionary, team_index: int, player_id: String, is_f1: bool, is_real: bool, base_price: float) -> Dictionary:
	if not state.enabled or is_f1 or not is_real or base_price > MAX_SPONSORED_BID_LAKHS: return state
	var s := state.duplicate(true)
	for a in s.assignments:
		if a.teamIndex != team_index or a.cardId != "pookie-sabanth-deal" or a.status == "SUCCESS" or a.get("pookieTargetPlayerId"): continue
		a.status = "IN PROGRESS"
		a.pookieTargetPlayerId = player_id
	return s

## input: playerId, playerName, originalOverall, isF1, isRealAuctionPlayer, winnerTeamIndex (or null),
## winningBidLakhs, transactionId, teamByIndex {idx: {id, participantName}}
static func resolve_auction_player(state: Dictionary, i: Dictionary) -> Dictionary:
	if not state.enabled:
		return {state = state, purseCovered = false, purseChargeLakhs = i.winningBidLakhs, breakoutBoost = null}
	var covered := false
	var charge: float = i.winningBidLakhs
	var boost = null
	var s := state.duplicate(true)
	var signings: Array = s.sponsoredSignings
	var winner = i.winnerTeamIndex
	for a in s.assignments:
		if a.cardId == "breakout-star" and a.get("targetPlayerId") == i.playerId and a.status != "SUCCESS":
			if winner != null and winner == a.teamIndex and i.isRealAuctionPlayer and not i.isF1 and a.get("hiddenAttribute") and a.get("hiddenImprovement"):
				boost = {teamIndex = a.teamIndex, playerId = i.playerId, attribute = a.hiddenAttribute, amount = a.hiddenImprovement}
				a.status = "SUCCESS"; a.breakoutPurchased = true
				a.resultDetails = "%s was purchased by the card recipient." % i.playerName
			else:
				a.status = "FAILED"; a.breakoutPurchased = false
				a.resultDetails = ("%s remained unsold." if winner == null else "%s was purchased by another participant.") % i.playerName
			continue
		if a.cardId == "underdog-project" and winner != null and winner == a.teamIndex and i.isRealAuctionPlayer and not i.isF1 and i.originalOverall <= 80 and not a.qualifyingPlayerIds.has(i.playerId):
			a.status = "IN PROGRESS"
			a.qualifyingPlayerIds.append(i.playerId)
			a.qualifyingPlayerNames.append(i.playerName)
			a.qualifyingPlayerOveralls[i.playerId] = i.originalOverall
			continue
		if a.cardId == "pookie-sabanth-deal" and winner != null and winner == a.teamIndex and not i.isF1 and i.isRealAuctionPlayer and i.winningBidLakhs <= MAX_SPONSORED_BID_LAKHS:
			var prev = a.get("sponsoredSigning")
			if prev != null and prev.winningBidLakhs >= i.winningBidLakhs: continue
			var team = i.teamByIndex.get(a.teamIndex)
			var signing := {id = "sponsor:" + i.transactionId, playerId = i.playerId, playerName = i.playerName,
				winningBidLakhs = i.winningBidLakhs, sponsoringSource = "Pookie Sabanth",
				teamId = team.id if team else a.teamId, teamIndex = a.teamIndex,
				participantName = team.participantName if team else a.participantName, auctionTransactionId = i.transactionId}
			covered = true
			# The sponsor covers this bid; the previously sponsored signing is now charged instead.
			charge = prev.winningBidLakhs if prev != null else 0.0
			signings = signings.filter(func(x): return x.teamIndex != a.teamIndex)
			signings.append(signing)
			a.status = "SUCCESS"; a.erase("pookieTargetPlayerId"); a.sponsoredSigning = signing
			a.resultDetails = "Pookie Sabanth covered the team's highest eligible winning bid: %s for ₹%s crore." % [i.playerName, str(i.winningBidLakhs / 100.0).trim_suffix(".0")]
	s.sponsoredSignings = signings
	return {state = s, purseCovered = covered, purseChargeLakhs = charge, breakoutBoost = boost}

static func finalize_auction(state: Dictionary) -> Dictionary:
	if not state.enabled: return state
	var s := state.duplicate(true)
	for a in s.assignments:
		if a.cardId == "breakout-star" and a.status != "SUCCESS" and a.status != "FAILED":
			a.status = "FAILED"
			a.resultDetails = "The targeted player was not purchased by the card recipient." if a.get("targetPlayerId") else "No eligible player remained in the active auction pool when cards were dealt."
		if a.cardId == "pookie-sabanth-deal" and a.status != "SUCCESS" and a.status != "FAILED":
			a.status = "FAILED"
			a.resultDetails = "No eligible sponsored signing was completed before the auction ended."
	return s

## i: matchId, fixtureType (league|playoff|friendly), winnerTeamIndex, qualifyingPlayerIdsByTeam,
## qualifyingPlayerNamesByTeam?, qualifyingPlayerOverallsByTeam?, comebackBoostTeamIndices
static func update_after_match(state: Dictionary, i: Dictionary) -> Dictionary:
	if not state.enabled: return state
	var s := state.duplicate(true)
	for a in s.assignments:
		if a.cardId == "underdog-project":
			var ids: Array = i.qualifyingPlayerIdsByTeam.get(a.teamIndex, [])
			var names = i.get("qualifyingPlayerNamesByTeam", {}).get(a.teamIndex, a.qualifyingPlayerNames)
			var ovrs = i.get("qualifyingPlayerOverallsByTeam", {}).get(a.teamIndex, a.qualifyingPlayerOveralls)
			if a.status != "SUCCESS" and i.fixtureType == "league" and i.winnerTeamIndex == a.teamIndex and ids.size() >= 2:
				a.merge({status = "SUCCESS", qualifyingPlayerIds = ids, qualifyingPlayerNames = names, qualifyingPlayerOveralls = ovrs,
					underdogCompletedMatchId = i.matchId, underdogRewardActive = true,
					resultDetails = "The mission was completed in league match %s with %d qualifying players still in the squad." % [i.matchId, ids.size()]}, true)
			elif a.status != "SUCCESS":
				a.merge({status = "IN PROGRESS" if ids.size() else "ASSIGNED", qualifyingPlayerIds = ids, qualifyingPlayerNames = names, qualifyingPlayerOveralls = ovrs}, true)
		elif a.cardId == "comeback-clause":
			if i.comebackBoostTeamIndices.has(a.teamIndex) and a.get("comebackTriggerMatchId") and not a.get("comebackAppliedMatchId"):
				a.status = "ACTIVATED"; a.comebackAppliedMatchId = i.matchId
				a.resultDetails = "Triggered by league defeat %s; used for completed match %s." % [a.comebackTriggerMatchId, i.matchId]
			elif i.fixtureType == "league" and i.winnerTeamIndex != a.teamIndex and not a.get("comebackTriggerMatchId") and not a.get("comebackAppliedMatchId"):
				a.status = "ACTIVATED"; a.comebackTriggerMatchId = i.matchId
				a.resultDetails = "Activated after the completed league defeat %s." % i.matchId
	return s

static func finalize_tournament(state: Dictionary) -> Dictionary:
	if not state.enabled: return state
	var s := state.duplicate(true)
	for a in s.assignments:
		if a.cardId == "underdog-project" and a.status != "SUCCESS":
			var n: int = a.qualifyingPlayerIds.size()
			a.status = "FAILED"; a.underdogRewardActive = false
			a.resultDetails = "%d qualifying Real Auction Pack player%s remained; a league win with two in the squad was not recorded." % [n, "" if n == 1 else "s"]
		if a.cardId == "comeback-clause" and not a.get("comebackTriggerMatchId"):
			a.status = "NOT ACTIVATED"
			a.resultDetails = "No completed league defeat triggered the operation before the tournament ended."
	return s

static func team_effects(state: Dictionary, team_index: int) -> Dictionary:
	var e := {batting = 0, bowling = 0, fielding = 0}
	if not state.enabled: return e
	for a in state.assignments:
		if a.teamIndex != team_index: continue
		if a.cardId == "underdog-project" and a.status == "SUCCESS" and a.get("underdogRewardActive", false): e.batting += 2
		if a.cardId == "comeback-clause" and a.get("comebackTriggerMatchId") and not a.get("comebackAppliedMatchId"):
			e.batting += 1; e.bowling += 1; e.fielding += 1
	return e

const _BAT := ["batting", "battingSkill", "timing", "power", "shotSelection", "technique", "againstPace", "againstSpin", "running", "runningBetweenWickets"]
const _BOWL := ["bowling", "bowlingSkill", "accuracy", "variation", "pace", "swing", "seam", "spin", "control", "deathBowling"]
const _FIELD := ["fielding", "catching", "groundFielding", "throwing", "reflexes", "wicketkeeping"]

static func apply_player_effects(player: Dictionary, e: Dictionary) -> Dictionary:
	var n := player.duplicate(true)
	var inc := func(attr: String, amount: int):
		var v = n.get(attr)
		if (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and amount != 0: n[attr] = minf(100, v + amount)
	var boost = n.get("scoutBoost")
	if boost is Dictionary and boost.get("attribute") and boost.has("amount"): inc.call(boost.attribute, boost.amount)
	for a in _BAT: inc.call(a, e.batting)
	for a in _BOWL: inc.call(a, e.bowling)
	for a in _FIELD: inc.call(a, e.fielding)
	inc.call("pressureHandling", maxi(e.batting, e.bowling))
	return n
