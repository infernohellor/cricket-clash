// Protocol test for the relay. Run: node test.mjs [ws://127.0.0.1:8787]
const BASE = process.argv[2] || "ws://127.0.0.1:8787";
let passed = 0, failed = 0;
const check = (c, name, detail = "") => { if (c) passed++; else { failed++; console.log("FAIL", name, detail); } };

function open(path) {
  const ws = new WebSocket(BASE + path);
  const inbox = [];
  const waiters = [];
  ws.onmessage = (e) => {
    if (process.env.DEBUG) console.log(path, "<-", e.data);
    if (e.data === "pong") { inbox.push({ t: "pong" }); }
    else inbox.push(JSON.parse(e.data));
    while (waiters.length && inbox.length) waiters.shift()(inbox.shift());
  };
  ws.closed = new Promise((r) => (ws.onclose = (e) => r(e.code)));
  ws.next = (ms = 4000) => new Promise((res, rej) => {
    if (inbox.length) return res(inbox.shift());
    const w = (m) => { clearTimeout(t); res(m); };
    const t = setTimeout(() => { waiters.splice(waiters.indexOf(w), 1); rej(new Error("timeout " + path)); }, ms);
    waiters.push(w);
  });
  ws.ready = new Promise((r, j) => { ws.onopen = r; ws.onerror = j; });
  ws.json = (o) => ws.send(JSON.stringify(o));
  return ws;
}

const host = open("/host?v=1");
await host.ready;
const w = await host.next();
check(w.t === "welcome" && /^[A-HJ-NP-Z]{4}$/.test(w.code) && w.peer === 1 && w.key, "host welcome", JSON.stringify(w));
const code = w.code, key = w.key;

const a = open("/join?v=1&code=" + code.toLowerCase());
const wa = await a.next();
check(wa.t === "welcome" && wa.peer >= 2 && wa.hostOnline === true, "player A welcome", JSON.stringify(wa));
const pj = await host.next();
check(pj.t === "peer_join" && pj.peer === wa.peer, "host sees A join");

const b = open("/join?v=1&code=" + code);
const wb = await b.next();
await host.next();
check(wb.peer !== wa.peer, "unique peer ids");

a.json({ d: { t: "hello", name: "A" } });
const m1 = await host.next();
check(m1.t === "msg" && m1.from === wa.peer && m1.d.name === "A", "player -> host", JSON.stringify(m1));

host.json({ to: 0, d: { t: "lobby", n: 1 } });
const ra = await a.next(), rb = await b.next();
check(ra.d.n === 1 && rb.d.n === 1 && ra.from === 1, "host -> everyone");

host.json({ to: wb.peer, d: { t: "secret" } });
const rb2 = await b.next();
check(rb2.d.t === "secret", "host -> one player");
let leaked = false;
try { await a.next(300); leaked = true; } catch (e) {}
check(!leaked, "private message not seen by others");

a.send("ping");
check((await a.next()).t === "pong", "ping/pong");

const bad = open("/join?v=1&code=ZZZZ");
const e1 = await bad.next();
check(e1.t === "error" && e1.reason === "no_room", "unknown room refused", JSON.stringify(e1));

const thief = open(`/host?v=1&code=${code}&key=wrong`);
check((await thief.next()).reason === "bad_key", "host key required to reclaim");

const old = open("/join?v=9&code=" + code);
check((await old.next()).reason === "old_protocol", "protocol version checked");

// Host drops and comes back.
host.close();
check((await a.next()).t === "host_gone", "players told host left");
await b.next();
const host2 = open(`/host?v=1&code=${code}&key=${key}`);
const w2 = await host2.next();
check(w2.t === "welcome" && w2.code === code, "host reclaims room");
const joins = [await host2.next(), await host2.next()].map((m) => m.peer).sort();
check(JSON.stringify(joins) === JSON.stringify([wa.peer, wb.peer].sort()), "reclaimed host learns who is still here", JSON.stringify(joins));
check((await a.next()).t === "host_back", "players told host is back");
await b.next();

b.close();
const pl = await host2.next();
check(pl.t === "peer_leave" && pl.peer === wb.peer, "host sees player leave");

// A second room gets a different code.
const h3 = open("/host?v=1");
const w3 = await h3.next();
check(w3.code !== code, "new rooms get new codes");

for (const s of [a, host2, h3]) s.close();
console.log(`RESULT passed=${passed} failed=${failed}`);
process.exit(failed ? 1 : 0);
