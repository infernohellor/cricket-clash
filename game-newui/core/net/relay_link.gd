class_name RelayLink
extends RefCounted
## One WebSocket to the Cricket Clash relay (relay/src/index.js). Polled by
## its owner every frame. The relay only forwards messages; game rules live in
## NetSession on the host.

signal welcomed(info: Dictionary)          # {code, peer, key?, hostOnline?}
signal message(from: int, d: Dictionary)
signal peer_joined(peer: int)
signal peer_left(peer: int)
signal host_gone
signal host_back
signal refused(reason: String)             # relay said no (no_room, full, ...)
signal dropped                             # connection lost after it was working
signal unreachable                         # never got through to the relay

const PROTOCOL := "1"
const PING_SECONDS := 20.0
const CONNECT_TIMEOUT := 10.0

var ws := WebSocketPeer.new()
var welcomed_once := false
var active := false
var _refused := false
var _since_ping := 0.0
var _connect_time := 0.0

static func host_url(base: String, code := "", key := "") -> String:
	var u := "%s/host?v=%s" % [base.trim_suffix("/"), PROTOCOL]
	if code != "": u += "&code=%s&key=%s" % [code.uri_encode(), key.uri_encode()]
	return u

static func join_url(base: String, code: String) -> String:
	return "%s/join?v=%s&code=%s" % [base.trim_suffix("/"), PROTOCOL, code.uri_encode()]

func open(url: String) -> bool:
	close()
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 22
	ws.outbound_buffer_size = 1 << 22
	ws.max_queued_packets = 4096
	welcomed_once = false
	_refused = false
	_since_ping = 0.0
	_connect_time = 0.0
	active = ws.connect_to_url(url) == OK
	if not active: unreachable.emit.call_deferred()
	return active

func close() -> void:
	if active and ws.get_ready_state() in [WebSocketPeer.STATE_OPEN, WebSocketPeer.STATE_CONNECTING]:
		ws.close(1000, "bye")
	active = false

func is_open() -> bool:
	return active and welcomed_once and ws.get_ready_state() == WebSocketPeer.STATE_OPEN

## Host: to = peer id, or 0 for every player. Player: always goes to the host.
func send(d: Dictionary, to := 0, as_host := false) -> bool:
	if not is_open(): return false
	var o := {d = d}
	if as_host: o.to = to
	return ws.send_text(JSON.stringify(o)) == OK

func poll(delta: float) -> void:
	if not active: return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_CONNECTING:
		_connect_time += delta
		if _connect_time > CONNECT_TIMEOUT:
			active = false
			ws.close()
			unreachable.emit()
		return
	while ws.get_available_packet_count() > 0:
		var raw := ws.get_packet().get_string_from_utf8()
		if raw == "pong": continue
		var o = JSON.parse_string(raw)
		if typeof(o) != TYPE_DICTIONARY: continue
		_handle(o)
		if not active: return
	if st == WebSocketPeer.STATE_OPEN:
		_since_ping += delta
		if _since_ping >= PING_SECONDS:
			_since_ping = 0.0
			ws.send_text("ping")
	elif st == WebSocketPeer.STATE_CLOSED:
		active = false
		if _refused: return
		# The relay refuses with close code 4001 and the reason as close text.
		if ws.get_close_code() == 4001 and ws.get_close_reason() != "":
			_refused = true
			refused.emit(ws.get_close_reason())
			return
		if welcomed_once: dropped.emit()
		else: unreachable.emit()

func _handle(o: Dictionary) -> void:
	match String(o.get("t", "")):
		"welcome":
			welcomed_once = true
			welcomed.emit(o)
		"msg":
			if typeof(o.get("d")) == TYPE_DICTIONARY: message.emit(int(o.get("from", 0)), o.d)
		"peer_join": peer_joined.emit(int(o.peer))
		"peer_leave": peer_left.emit(int(o.peer))
		"host_gone": host_gone.emit()
		"host_back": host_back.emit()
		"error":
			_refused = true
			active = false
			ws.close()
			refused.emit(String(o.get("reason", "error")))
