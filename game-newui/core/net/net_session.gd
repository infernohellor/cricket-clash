class_name NetSession
extends Node
## Online play over the relay. The host's game is the only one that decides
## anything: players send requests ("claim RCB", "ready"), the host checks
## them and sends everyone the lobby. Each player has a token (kept in their
## settings) so a dropped laptop gets its seat back when it rejoins.
##
## Lobby (sent by the host): {code, hostName, version, seats: [franchise ids],
##   settings: {...}, players: [{token, name, fid, ready, online, host}], started}
##
## Once started, the host's auction screen sends game events: {t:"ev", z} where
## z = base64(gzip(var_to_bytes({e, p, s}))) - the event name, its details and
## the host's whole game (with other teams' sealed bids hidden). Players apply
## the game and replay the event on their own screen, and send back what they
## pressed: {t:"act", kind: bid | pass | seal | react, amount?, ms?}.

signal lobby_changed
signal status_changed
signal started                      # host pressed START
signal ended(reason: String)        # session is over (refused, version, left...)
signal game_event(e: String, p: Dictionary)   # player: the host sent a game event (Game.state already updated)
signal action(team: int, d: Dictionary)       # host: a player pressed something for their team
signal player_dropped(p: Dictionary)          # someone in the running game lost their connection
signal player_back(p: Dictionary)             # ...and came back
signal scout_changed                          # host: a team has read its secret Scout card

const MAX_PLAYERS := 8              # host + 7 (relay limit)
const RETRY_SECONDS := 2.0
const RETRY_LIMIT := 30             # about a minute of trying

var role := ""                      # "", "host", "client"
var status := "idle"                # idle, connecting, lobby, reconnecting
var code := ""
var my_name := ""
var my_token := ""
var lobby: Dictionary = {}
var link := RelayLink.new()
var last_end_reason := ""           # why the last session ended (shown on Play Together)
var ended_in_game := false          # the last session ended after its game had started

var _base := ""
var _host_key := ""
var _peers := {}                    # host: relay peer id -> player token
var _retry_in := -1.0
var _retries := 0
var _push_queued := false
var _own_state = null               # player: their own game, put back when the session ends
## Player: put the host's game into Game.state (false = keep it in `game` only;
## the tests run extra sessions in the same program).
var adopt := true
var game: Dictionary = {}           # player: the host's game as last received
## Host: screen details a rejoining player needs (revealed envelopes, call stage...).
var sync_extra: Dictionary = {}
## Player: details that came with the last "sync".
var last_extra: Dictionary = {}
## Host: the saved online game being resumed (Game.state.online), until the
## room is open again.
var _resume: Dictionary = {}
var _was_online := {}               # token -> online, to notice drops and returns
## Scout Mode: the game everyone gets has every secret card sealed; each
## laptop gets its own card on its own ("card" events).
var _cards_sent := {}               # host: relay peer id -> the card it last got (JSON)
var my_card: Dictionary = {}        # player: this laptop's own card

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))

static func new_token() -> String:
	var c := Crypto.new()
	return c.generate_random_bytes(12).hex_encode()

static func reason_text(r: String) -> String:
	match r:
		"no_room": return "No game with that code. Check the code with the host."
		"full": return "That game is full."
		"bad_key": return "That room belongs to another host."
		"old_protocol": return "This copy of Cricket Clash is too old for online play. Get the latest version."
		"version": return "Your game version doesn't match the host's. Everyone needs the same version."
		"started": return "That game has already started. Only its players can rejoin."
		"unreachable": return "Couldn't reach the online service. Check the internet connection."
		"lost": return "Lost the connection to the game."
		"kicked": return "The host removed you from the game."
		"host_closed": return "The host closed the game. They can resume it later from their save: join again with the same room code."
		"busy": return "The online service is busy. Try again."
	return "Something went wrong (%s)." % r

func _init() -> void:
	link.welcomed.connect(_on_welcome)
	link.message.connect(_on_message)
	link.peer_joined.connect(_on_peer_join)
	link.peer_left.connect(_on_peer_left)
	link.host_gone.connect(_on_host_gone)
	link.host_back.connect(_on_host_back)
	link.refused.connect(_on_refused)
	link.dropped.connect(_on_dropped)
	link.unreachable.connect(_on_unreachable)

func _process(delta: float) -> void:
	link.poll(delta)
	if _retry_in >= 0.0:
		_retry_in -= delta
		if _retry_in < 0.0: _reconnect()

func is_host() -> bool: return role == "host"
func is_client() -> bool: return role == "client"
func online() -> bool: return role != ""

# ------------------------------------------------------------------ start / stop
func host(base: String, who: String, token: String) -> void:
	_reset()
	role = "host"
	_base = base
	my_name = who
	my_token = token
	_set_status("connecting")
	link.open(RelayLink.host_url(base))

## Host: open the saved online game again (Game.state.online). It goes back to
## its old room when the relay still has it (players still waiting there get
## the host back at once), otherwise to a new room. The players rejoin with
## their own laptops and get their teams back; the host continues from the
## lobby when everyone is in.
func resume(base: String, who: String, token: String) -> void:
	var saved = Game.state.get("online")
	if not (saved is Dictionary) or saved.is_empty(): return
	_reset()
	role = "host"
	_base = base
	my_name = who
	my_token = token
	_resume = saved.duplicate(true)
	code = String(saved.get("code", ""))
	_host_key = String(saved.get("key", ""))
	var players := []
	for sp in saved.get("players", []):
		var me_ := bool(sp.get("host", false))
		players.append({token = my_token if me_ else String(sp.token), name = my_name if me_ else String(sp.name),
			fid = String(sp.fid), ready = true, online = me_, host = me_})
	lobby = {code = code, hostName = my_name, version = version(), seats = Game.cfg().franchiseIds.duplicate(),
		settings = {}, started = true, resumed = true, players = players}
	_fill_settings()
	_note_online()
	_set_status("connecting")
	if code != "" and _host_key != "": link.open(RelayLink.host_url(base, code, _host_key))
	else: link.open(RelayLink.host_url(base))

func join(base: String, room: String, who: String, token: String) -> void:
	_reset()
	role = "client"
	_base = base
	code = room.strip_edges().to_upper()
	my_name = who
	my_token = token
	_set_status("connecting")
	link.open(RelayLink.join_url(base, code))

func leave() -> void:
	last_end_reason = ""
	if is_client(): link.send({t = "bye"})
	elif is_host(): link.send({t = "reject", reason = "host_closed"}, 0, true)
	link.close()
	_reset()
	_set_status("idle")
	lobby_changed.emit()

func _reset() -> void:
	link.close()
	if _own_state != null:
		Game.state = _own_state
		_own_state = null
		Career.guest_end()
	sync_extra = {}
	last_extra = {}
	_resume = {}
	_was_online = {}
	_cards_sent = {}
	my_card = {}
	game = {}
	role = ""
	code = ""
	lobby = {}
	_peers = {}
	_host_key = ""
	_retry_in = -1.0
	_retries = 0

func _on_refused(r: String) -> void:
	# the old room is gone (closed for 6 hours, or someone else has it now)
	if is_host() and not _resume.is_empty() and r in ["no_room", "bad_key"]:
		_resume = {}
		_host_key = ""
		code = ""
		link.open(RelayLink.host_url(_base))
		return
	_end(r)

func _end(reason: String) -> void:
	last_end_reason = reason
	ended_in_game = bool(lobby.get("started", false))
	link.close()
	_reset()
	_set_status("idle")
	lobby_changed.emit()
	ended.emit(reason)

func _set_status(s: String) -> void:
	status = s
	status_changed.emit()

# ------------------------------------------------------------------ connection events
func _on_welcome(info: Dictionary) -> void:
	_retries = 0
	_retry_in = -1.0
	code = String(info.code)
	if is_host():
		var first := lobby.is_empty()
		_host_key = String(info.get("key", ""))
		_resume = {}
		if not first:
			lobby.code = code
			if lobby.get("started", false): remember_game()
		if first:
			lobby = {code = code, hostName = my_name, version = version(), seats = [], settings = {}, started = false,
				players = [{token = my_token, name = my_name, fid = "", ready = true, online = true, host = true}]}
			sync_from_game()
		_set_status("lobby")
		push_lobby()
	else:
		_set_status("lobby" if not lobby.is_empty() else "connecting")
		if not lobby.is_empty(): lobby.hostOnline = bool(info.get("hostOnline", true))
		_hello()

func _on_dropped() -> void:
	if not online(): return
	_set_status("reconnecting")
	if not lobby.is_empty(): lobby.hostOnline = is_host()
	lobby_changed.emit()
	_retry_in = RETRY_SECONDS

func _on_unreachable() -> void:
	if not online(): return
	if status == "reconnecting":
		_retry_in = RETRY_SECONDS
		return
	_end("unreachable")

func _reconnect() -> void:
	_retries += 1
	if _retries > RETRY_LIMIT:
		_end("lost")
		return
	if is_host(): link.open(RelayLink.host_url(_base, code, _host_key))
	else: link.open(RelayLink.join_url(_base, code))

func _on_host_gone() -> void:
	if lobby.is_empty(): return
	lobby.hostOnline = false
	lobby_changed.emit()

func _on_host_back() -> void:
	if not lobby.is_empty(): lobby.hostOnline = true
	lobby_changed.emit()
	_hello()

func _hello() -> void:
	link.send({t = "hello", name = my_name, token = my_token, ver = version()})

func _on_peer_join(_peer: int) -> void:
	pass  # players introduce themselves with "hello"

func _on_peer_left(peer: int) -> void:
	if not is_host(): return
	var p = _player(_peers.get(peer, ""))
	_peers.erase(peer)
	if p == null: return
	if _peers.values().has(p.token): return  # an older connection of someone who already rejoined
	if lobby.started or p.fid != "": _set_offline(p)
	else: lobby.players.erase(p)
	push_lobby()

func _set_offline(p: Dictionary) -> void:
	p.online = false
	if not lobby.started: p.ready = false

## Compare who is online with last time and tell the game about drops and
## returns of the people in a running game (the lobby shows its own list).
func _note_online() -> void:
	var now := {}
	for p in lobby.get("players", []):
		now[p.token] = bool(p.online)
	var watch: bool = lobby.get("started", false) and not _was_online.is_empty()
	for p in lobby.get("players", []):
		if not watch or p.token == my_token or not _was_online.has(p.token): continue
		if _was_online[p.token] and not now[p.token]: player_dropped.emit(p)
		elif not _was_online[p.token] and now[p.token]: player_back.emit(p)
	_was_online = now

# ------------------------------------------------------------------ messages
func _on_message(from: int, d: Dictionary) -> void:
	if is_host(): _host_handle(from, d)
	else: _client_handle(d)

func _client_handle(d: Dictionary) -> void:
	match String(d.get("t", "")):
		"lobby":
			lobby = d.lobby
			lobby.hostOnline = true
			if status != "lobby": _set_status("lobby")
			_note_online()
			lobby_changed.emit()
		"reject": _end(String(d.get("reason", "")))
		"start": started.emit()
		"ev":
			var o := unpack(d)
			if o.is_empty() or not (o.get("s") is Dictionary): return
			var p: Dictionary = o.get("p", {}) if o.get("p") is Dictionary else {}
			# light events (one ball of a match) come without the game
			if String(o.get("e", "")) == "card":
				my_card = p.get("a", {}) if p.get("a") is Dictionary else {}
			if not o.s.is_empty():
				game = o.s
				if adopt:
					if _own_state == null:
						_own_state = Game.state
						Career.guest([])
					Game.state = o.s
			_put_card()
			if adopt and p.get("eds") is Array and Career.is_guest(): Career.guest(p.eds)
			if String(o.get("e", "")) == "sync": last_extra = p
			game_event.emit(String(o.get("e", "")), p)

func _host_handle(from: int, d: Dictionary) -> void:
	var kind := String(d.get("t", ""))
	if kind == "hello":
		_host_hello(from, d)
		return
	var p = _player(_peers.get(from, ""))
	if p == null: return
	match kind:
		"claim": _claim(p, String(d.get("fid", "")))
		"unclaim": _claim(p, "")
		"ready": _set_ready(p, bool(d.get("on", false)))
		"name": _rename(p, String(d.get("name", "")))
		"scout_read": scout_read(p.fid)
		"act":
			if lobby.started:
				var ti := team_index(p.fid)
				if ti >= 0: action.emit(ti, d)
		"bye":
			_peers.erase(from)
			if not lobby.started: lobby.players.erase(p)
			else: p.online = false
			push_lobby()

func _host_hello(from: int, d: Dictionary) -> void:
	var token := String(d.get("token", "")).left(64)
	if token == "" or token == my_token:
		link.send({t = "reject", reason = "bad_token"}, from, true)
		return
	if String(d.get("ver", "")) != version():
		link.send({t = "reject", reason = "version"}, from, true)
		return
	var p = _player(token)
	if p == null:
		if lobby.started and not lobby.get("resumed", false):
			link.send({t = "reject", reason = "started"}, from, true)
			return
		if lobby.players.size() >= MAX_PLAYERS:
			link.send({t = "reject", reason = "full"}, from, true)
			return
		p = {token = token, name = "", fid = "", ready = false, online = true, host = false}
		lobby.players.append(p)
	for old in _peers.keys():
		if _peers[old] == token: _peers.erase(old)
	_peers[from] = token
	p.online = true
	p.name = _clean_name(String(d.get("name", "")), lobby.players.find(p))
	push_lobby()
	if lobby.started and (p.fid != "" or not lobby.get("resumed", false)):
		link.send(pack("sync", sync_payload(), public_state(Game.state)), from, true)
		_send_cards(from)

static func _clean_name(n: String, i: int) -> String:
	var s := n.strip_edges().left(18)
	return s if s != "" else "Player %d" % (i + 1)

func _player(token: String):
	for p in lobby.get("players", []):
		if p.token == token: return p
	return null

# ------------------------------------------------------------------ lobby rules (host)
func _claim(p: Dictionary, fid: String) -> bool:
	if lobby.started: return _take_over(p, fid)
	if fid != "":
		if not lobby.seats.has(fid): return false
		var holder = seat_owner(fid)
		if holder != null and holder != p: return false
	if p.fid != fid and not p.host: p.ready = false
	p.fid = fid
	push_lobby()
	return true

## Resumed game, before the host continues: a laptop without a team (someone
## on a different laptop than last time) may take a team whose player is not
## back. The old seat is given up.
func _take_over(p: Dictionary, fid: String) -> bool:
	if not lobby.get("resumed", false) or p.fid != "" or p.host or not lobby.seats.has(fid): return false
	var holder = seat_owner(fid)
	if holder != null and holder.online: return false
	if holder != null: lobby.players.erase(holder)
	p.fid = fid
	p.ready = true
	push_lobby()
	for peer in _peers.keys():
		if _peers[peer] == p.token:
			link.send(pack("sync", sync_payload(), public_state(Game.state)), peer, true)
			_send_cards(peer)
	remember_game()
	return true

## Host, resumed game: everyone who is in carries on (the lobby stops taking
## new laptops; ones without a team are let go).
func continue_resumed() -> void:
	if not is_host() or not lobby.get("resumed", false): return
	lobby.erase("resumed")
	var keep := []
	for p in lobby.players:
		if p.fid != "" or p.host: keep.append(p)
	for p in lobby.players:
		if keep.has(p): continue
		for peer in _peers.keys():
			if _peers[peer] == p.token:
				link.send({t = "reject", reason = "started"}, peer, true)
				_peers.erase(peer)
	lobby.players = keep
	push_lobby()
	remember_game()

## Host: keep the room and who plays which team in the game itself, so the
## game can be opened online again from its save (see resume()).
func remember_game() -> void:
	if not is_host() or not lobby.get("started", false): return
	var players := []
	for p in lobby.players:
		if p.fid != "" or p.host: players.append({token = p.token, name = p.name, fid = p.fid, host = p.host})
	Game.state.online = {code = code, key = _host_key, players = players, hostName = my_name}
	Game.autosave()

func _set_ready(p: Dictionary, on: bool) -> void:
	if lobby.started: return
	p.ready = on and p.fid != ""
	push_lobby()

func _rename(p: Dictionary, n: String) -> void:
	p.name = _clean_name(n, lobby.players.find(p))
	push_lobby()

func seat_owner(fid: String):
	for p in lobby.get("players", []):
		if p.fid == fid: return p
	return null

func me():
	return _player(my_token)

## Host: read seats and headline settings from the game setup.
func sync_from_game() -> void:
	if not is_host() or lobby.is_empty(): return
	var c := Game.cfg()
	var seats := []
	for i in clampi(int(c.teamCount), 2, 6): seats.append(Game.seat_franchise(i).id)
	lobby.seats = seats
	_fill_settings()
	for p in lobby.players:
		if p.fid != "" and not lobby.seats.has(p.fid):
			p.fid = ""
			if not p.host: p.ready = false
	push_lobby()

func _fill_settings() -> void:
	var c := Game.cfg()
	lobby.settings = {teams = lobby.seats.size(), squadSize = c.squadSize, purse = c.purse, overs = c.overs,
		scoutMode = c.scoutMode, pool = Game.state.selectedPool.size()}

## Coalesces many changes in one frame into one message.
func push_lobby() -> void:
	_note_online()
	lobby_changed.emit()
	if not is_host() or _push_queued: return
	_push_queued = true
	_send_lobby.call_deferred()

func _send_lobby() -> void:
	_push_queued = false
	if is_host() and not lobby.is_empty():
		link.send({t = "lobby", lobby = lobby}, 0, true)

## Host or player: ask for a seat ("" to stand up).
func ask_claim(fid: String) -> void:
	if is_host():
		var p = me()
		if p != null: _claim(p, fid)
	else: link.send({t = "claim", fid = fid} if fid != "" else {t = "unclaim"})

func ask_ready(on: bool) -> void:
	if is_client(): link.send({t = "ready", on = on})

func ask_name(n: String) -> void:
	my_name = n
	if is_host():
		var p = me()
		if p != null:
			_rename(p, n)
			lobby.hostName = p.name
	else: link.send({t = "name", name = n})

## Host: remove a player who has not started with us.
func kick(token: String) -> void:
	var p = _player(token)
	if p == null or p.host or lobby.started: return
	for peer in _peers.keys():
		if _peers[peer] == token:
			link.send({t = "reject", reason = "kicked"}, peer, true)
			_peers.erase(peer)
	lobby.players.erase(p)
	push_lobby()

## "" when the host may start, otherwise what is missing.
func start_problem() -> String:
	if not is_host() or lobby.is_empty(): return "Not hosting."
	if lobby.seats.size() < 2: return "Pick at least two franchises in GAME SETTINGS."
	if Game.state.selectedPool.is_empty(): return "Build the auction pool in GAME SETTINGS."
	var open_seats := 0
	for fid in lobby.seats:
		var o = seat_owner(fid)
		if o == null or not o.online: open_seats += 1
	if open_seats > 0:
		return "%d team%s still need%s a player. Wait for friends to join, or change the number of teams in GAME SETTINGS." % [open_seats, "" if open_seats == 1 else "s", "s" if open_seats == 1 else ""]
	for p in lobby.players:
		if p.online and p.fid == "": return "%s hasn't picked a team." % p.name
	for p in lobby.players:
		if p.online and not p.ready and not p.host: return "Waiting for %s to be ready." % p.name
	return ""

## Host: the players' names become the franchise owners' names.
func apply_names_to_game() -> void:
	var c := Game.cfg()
	c.franchiseIds = lobby.seats.duplicate()
	c.teamCount = c.franchiseIds.size()
	while c.participants.size() < c.franchiseIds.size(): c.participants.append("Player %d" % (c.participants.size() + 1))
	c.participants.resize(c.franchiseIds.size())
	for i in c.franchiseIds.size():
		var o = seat_owner(c.franchiseIds[i])
		if o != null and i < c.participants.size(): c.participants[i] = o.name

func announce_start() -> void:
	if not is_host(): return
	lobby.started = true
	push_lobby()
	remember_game()
	link.send({t = "start"}, 0, true)
	started.emit()

# ------------------------------------------------------------------ game events
static func pack(e: String, p: Dictionary, state: Dictionary) -> Dictionary:
	var raw := var_to_bytes({e = e, p = p, s = state})
	return {t = "ev", z = Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_GZIP))}

static func unpack(d: Dictionary) -> Dictionary:
	var z := Marshalls.base64_to_raw(String(d.get("z", "")))
	if z.is_empty(): return {}
	var raw := z.decompress_dynamic(64 << 20, FileAccess.COMPRESSION_GZIP)
	if raw.is_empty(): return {}
	var o = bytes_to_var(raw)   # plain data only: never objects
	return o if o is Dictionary else {}

## The game as players may see it: other teams' sealed bids stay secret
## until the envelopes are opened (only "sealed", -1, is shown), and so do
## the Scout Mode cards until the champion is decided (each laptop gets only
## its own, see _send_cards).
static func public_state(s: Dictionary) -> Dictionary:
	var out := s.duplicate(true)
	var sc = out.get("scout")
	if sc is Dictionary and sc.get("enabled", false) and not sc.get("finalResult"):
		sc.assignments = (sc.get("assignments", []) as Array).map(func(a): return sealed_card(a))
		sc.sponsoredSignings = []
		_drop_boosts(out)
		if out.get("activeMatch") is Dictionary: out.activeMatch.scoutBoostTeamIndices = []
	# match preparations stay secret until both sides have saved theirs
	if out.get("activeMatch") is Dictionary: out.activeMatch.erase("netPrep")
	# the room key would let a player take over as host
	out.erase("online")
	var a = out.get("auction")
	if a is Dictionary and a.get("phase", "") == "sealed" and a.get("sealed") is Dictionary:
		var bids: Dictionary = a.sealed.get("bids", {})
		for k in bids.keys(): bids[k] = -1
	return out

## A secret card as the other laptops see it: whose it is, nothing more.
static func sealed_card(a: Dictionary) -> Dictionary:
	return {assignmentId = "", tournamentId = a.get("tournamentId", ""), cardId = "", teamId = a.get("teamId", ""),
		teamIndex = a.get("teamIndex", -1), participantName = a.get("participantName", ""), status = "SEALED",
		qualifyingPlayerIds = [], qualifyingPlayerNames = [], qualifyingPlayerOveralls = {}}

## The Breakout Star's hidden boost rides on the bought player: take it off
## everywhere (squads, final teams).
static func _drop_boosts(v) -> void:
	if v is Dictionary:
		v.erase("scoutBoost")
		for k in v: if v[k] is Dictionary or v[k] is Array: _drop_boosts(v[k])
	elif v is Array:
		for x in v: if x is Dictionary or x is Array: _drop_boosts(x)

## The secret card of a franchise in this game ({} = none).
static func card_of(s: Dictionary, fid: String) -> Dictionary:
	var sc = s.get("scout")
	if fid == "" or not (sc is Dictionary) or not sc.get("enabled", false): return {}
	for a in sc.get("assignments", []):
		if String(a.get("teamId", "")) == fid: return a
	return {}

## Host: give each laptop its own secret card when it changed (or always to
## `only`, a laptop that just (re)joined).
func _send_cards(only := -1) -> void:
	if not is_host() or not lobby.get("started", false): return
	var sc = Game.state.get("scout")
	if not (sc is Dictionary) or not sc.get("enabled", false) or (sc.get("assignments", []) as Array).is_empty(): return
	for peer in _peers.keys():
		if only >= 0 and peer != only: continue
		var p = _player(_peers[peer])
		if p == null or p.fid == "": continue
		var a := card_of(Game.state, p.fid)
		var j := JSON.stringify(a)
		if only < 0 and _cards_sent.get(peer, "") == j: continue
		_cards_sent[peer] = j
		link.send(pack("card", {a = a}, {}), peer, true)

## Player: put this laptop's own card back into the game it got (the host
## sends every card sealed).
func _put_card() -> void:
	var sc = game.get("scout")
	if my_card.is_empty() or not (sc is Dictionary) or not sc.get("enabled", false): return
	if String(sc.get("tournamentId", "")) != String(my_card.get("tournamentId", "")): return
	var list: Array = sc.get("assignments", [])
	for i in list.size():
		if String(list[i].get("teamId", "")) == String(my_card.get("teamId", "")) and String(list[i].get("cardId", "")) == "":
			list[i] = my_card.duplicate(true)

## Scout Mode online: every laptop opens its own card at the same time. The
## game keeps who has read theirs (scout.readIds, franchise ids); the host
## begins the auction when everyone has.
func scout_read(fid: String) -> void:
	if not is_host() or not lobby.get("started", false) or fid == "": return
	var sc = Game.state.get("scout")
	if not (sc is Dictionary) or not sc.get("enabled", false) or sc.get("distributionComplete", false): return
	var read: Array = sc.get("readIds", [])
	if read.has(fid): return
	read.append(fid)
	sc.readIds = read
	Game.autosave()
	send_event("scout")
	scout_changed.emit()

## Player: tell the host this laptop has read its card.
func send_scout_read() -> void:
	if is_host():
		var p = me()
		if p != null: scout_read(p.fid)
	elif is_client(): link.send({t = "scout_read"})

## Host: send every player an auction event with the current game.
func send_event(e: String, p := {}) -> void:
	if not is_host() or not lobby.get("started", false): return
	link.send(pack(e, p, public_state(Game.state)), 0, true)
	_send_cards()

## Host: a small event without the game (one ball of a match).
func send_light(e: String, p := {}) -> void:
	if not is_host() or not lobby.get("started", false): return
	link.send(pack(e, p, {}), 0, true)

## Host: what a (re)joining player needs to land on the right screen.
func sync_payload() -> Dictionary:
	var x := sync_extra.duplicate()
	# a resumed game waits in the lobby until the host continues
	x.path = "res://scenes/lobby.tscn" if lobby.get("resumed", false) else Router.current_path
	x.eds = Career.editions(String(Game.state.get("tournamentId", ""))) if String(Game.state.get("tournamentId", "")) != "" else []
	return x

## Player: tell the host what was pressed for our team.
func send_act(d: Dictionary) -> void:
	if not is_client(): return
	var m := d.duplicate()
	m.t = "act"
	link.send(m)

## Index of a franchise in the running game's teams (-1 = none).
func team_index(fid: String) -> int:
	var teams: Array = Game.state.get("teams", [])
	for i in teams.size():
		if String(teams[i].get("id", "")) == fid and fid != "": return i
	return -1

## This laptop's team in the running game (-1 = none / not online).
func my_team() -> int:
	var p = me()
	return team_index(p.fid) if p != null else -1

## Host: is the player who owns team i connected right now?
func team_online(i: int) -> bool:
	var teams: Array = Game.state.get("teams", [])
	if i < 0 or i >= teams.size(): return false
	var o = seat_owner(String(teams[i].get("id", "")))
	return o != null and o.online
