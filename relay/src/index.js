// Cricket Clash relay: passes messages between one host game and its players.
// It knows nothing about cricket. One Durable Object per room code.
//
// Connect (WebSocket):
//   /host                      create a room   -> {t:"welcome", code, peer:1, key}
//   /host?code=ABCD&key=K      host reconnects -> {t:"welcome", code, peer:1, key}, then peer_join for each player
//   /join?code=ABCD            player joins    -> {t:"welcome", code, peer:N, hostOnline}
// Errors arrive as {t:"error", reason} and the socket closes.
// Host sends {to: peerId | 0 (everyone), d}. Players send {d}.
// Host receives {t:"msg", from, d}, {t:"peer_join", peer}, {t:"peer_leave", peer}.
// Players receive {t:"msg", from:1, d}, {t:"host_gone"}, {t:"host_back"}.
// The text "ping" is answered with "pong" without waking the room.

const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ"; // no I or O
const MAX_PLAYERS = 7;
const PROTOCOL = "1";

function newCode() {
  let s = "";
  const r = crypto.getRandomValues(new Uint8Array(4));
  for (const b of r) s += LETTERS[b % LETTERS.length];
  return s;
}

function roomRequest(req, code, path) {
  const u = new URL(req.url);
  u.pathname = path;
  u.searchParams.set("room", code);
  return new Request(u.toString(), req);
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.headers.get("Upgrade") !== "websocket") {
      return new Response("Cricket Clash relay is running.", { status: 200 });
    }
    if ((url.searchParams.get("v") || PROTOCOL) !== PROTOCOL) {
      return closeWith("old_protocol");
    }
    const code = (url.searchParams.get("code") || "").toUpperCase().replace(/[^A-Z]/g, "");
    const room = (c) => env.ROOMS.get(env.ROOMS.idFromName(c));
    if (url.pathname === "/host") {
      if (code) return room(code).fetch(roomRequest(req, code, "/host"));
      for (let i = 0; i < 10; i++) {
        const c = newCode();
        const res = await room(c).fetch(roomRequest(req, c, "/host"));
        if (res.status !== 409) return res;
      }
      return closeWith("busy");
    }
    if (url.pathname === "/join") {
      if (code.length !== 4) return closeWith("no_room");
      return room(code).fetch(roomRequest(req, code, "/join"));
    }
    return new Response("Not found", { status: 404 });
  },
};

// Accept the socket only to explain why it is being closed.
function closeWith(reason) {
  const [client, server] = Object.values(new WebSocketPair());
  server.accept();
  server.send(JSON.stringify({ t: "error", reason }));
  server.close(4001, reason);
  return new Response(null, { status: 101, webSocket: client });
}

export class Room {
  constructor(ctx, env) {
    this.ctx = ctx;
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair("ping", "pong"));
  }

  sockets(except) {
    return this.ctx.getWebSockets().filter((s) => s !== except && !(s.deserializeAttachment() || {}).gone);
  }
  hostSocket(except) {
    return this.sockets(except).find((s) => (s.deserializeAttachment() || {}).host);
  }
  players(except) {
    return this.sockets(except).filter((s) => !(s.deserializeAttachment() || {}).host);
  }
  send(ws, obj) {
    try { ws.send(JSON.stringify(obj)); } catch (e) {}
  }

  async fetch(req) {
    const url = new URL(req.url);
    const code = url.searchParams.get("room");
    const hostKey = await this.ctx.storage.get("hostKey");
    const [client, server] = Object.values(new WebSocketPair());
    const refuse = (reason) => {
      server.accept();
      this.send(server, { t: "error", reason });
      server.close(4001, reason);
      return new Response(null, { status: 101, webSocket: client });
    };

    if (url.pathname === "/host") {
      const key = url.searchParams.get("key");
      if (!key) {
        if (hostKey) return new Response("taken", { status: 409 });
        const fresh = crypto.randomUUID();
        await this.ctx.storage.put({ hostKey: fresh, nextPeer: 2 });
        await this.ctx.storage.deleteAlarm();
        this.ctx.acceptWebSocket(server);
        server.serializeAttachment({ peer: 1, host: true });
        this.send(server, { t: "welcome", code, peer: 1, key: fresh });
        return new Response(null, { status: 101, webSocket: client });
      }
      if (!hostKey) return refuse("no_room");
      if (key !== hostKey) return refuse("bad_key");
      const old = this.hostSocket();
      if (old) {
        old.serializeAttachment({ peer: 1, host: true, gone: true });
        try { old.close(4000, "replaced"); } catch (e) {}
      }
      await this.ctx.storage.deleteAlarm();
      this.ctx.acceptWebSocket(server);
      server.serializeAttachment({ peer: 1, host: true });
      this.send(server, { t: "welcome", code, peer: 1, key: hostKey });
      for (const p of this.players()) {
        this.send(server, { t: "peer_join", peer: p.deserializeAttachment().peer });
        this.send(p, { t: "host_back" });
      }
      return new Response(null, { status: 101, webSocket: client });
    }

    if (url.pathname === "/join") {
      if (!hostKey) return refuse("no_room");
      if (this.players().length >= MAX_PLAYERS) return refuse("full");
      const peer = (await this.ctx.storage.get("nextPeer")) || 2;
      await this.ctx.storage.put("nextPeer", peer + 1);
      await this.ctx.storage.deleteAlarm();
      this.ctx.acceptWebSocket(server);
      server.serializeAttachment({ peer, host: false });
      const host = this.hostSocket();
      this.send(server, { t: "welcome", code, peer, hostOnline: !!host });
      if (host) this.send(host, { t: "peer_join", peer });
      return new Response(null, { status: 101, webSocket: client });
    }
    return new Response("Not found", { status: 404 });
  }

  async webSocketMessage(ws, message) {
    if (typeof message !== "string") return;
    let o;
    try { o = JSON.parse(message); } catch (e) { return; }
    const me = ws.deserializeAttachment() || {};
    if (me.gone) return;
    if (me.host) {
      const to = Number(o.to) || 0;
      const out = JSON.stringify({ t: "msg", from: 1, d: o.d });
      for (const p of this.players()) {
        if (to === 0 || p.deserializeAttachment().peer === to) {
          try { p.send(out); } catch (e) {}
        }
      }
    } else {
      const host = this.hostSocket();
      if (host) this.send(host, { t: "msg", from: me.peer, d: o.d });
    }
  }

  async webSocketClose(ws, code, reason) {
    await this.left(ws);
    try { ws.close(code, reason); } catch (e) {}
  }

  async webSocketError(ws) {
    await this.left(ws);
  }

  async left(ws) {
    const me = ws.deserializeAttachment() || {};
    if (me.gone) return;
    ws.serializeAttachment({ ...me, gone: true });
    if (me.host) {
      for (const p of this.players(ws)) this.send(p, { t: "host_gone" });
    } else {
      const host = this.hostSocket(ws);
      if (host) this.send(host, { t: "peer_leave", peer: me.peer });
    }
    if (this.sockets(ws).length === 0) {
      // Keep an empty room for 6 hours so the host can come back to it.
      await this.ctx.storage.setAlarm(Date.now() + 6 * 3600 * 1000);
    }
  }

  async alarm() {
    if (this.sockets().length === 0) await this.ctx.storage.deleteAll();
  }
}
