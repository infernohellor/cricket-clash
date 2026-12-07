# Cricket Clash relay

Passes messages between the host's game and the players' games, by room code.
It knows nothing about cricket, so game updates never need it changed.

- `src/index.js` - the Worker plus one Durable Object (`Room`) per room code.
- `test.mjs` - protocol test: `npm run dev` in one terminal, `node test.mjs` in another.

Deploy (needs a free Cloudflare account): `npx wrangler login`, then `npx wrangler deploy`.
Put the printed `https://....workers.dev` address into `game-newui/autoload/net.gd`
(`DEFAULT_RELAY`, as `wss://...`) and rebuild the game.

Local testing: `npm run dev`, then start the game with `-- --relay=ws://127.0.0.1:8787`.
