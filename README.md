# Cricket Clash

A cricket franchise game: build a squad in a live auction, then play a
season of T20 matches, alone on one laptop or online with friends.

- `game-newui/` – the game (Godot 4.7.2, GDScript). Open `project.godot` in Godot.
- `relay/` – the small online relay server (Cloudflare Worker) that passes
  messages between the host's game and the players' games by room code.

## Play

Download `CricketClash-NewUI.exe` from the latest release and run it
(Windows). For online play every laptop needs the same version.

## Build

```
Godot_v4.7.2-stable_win64_console.exe --headless --path game-newui --export-release "Windows Desktop" ../build/newui/CricketClash-NewUI.exe
```

## Tests

```
Godot_v4.7.2-stable_win64_console.exe --path game-newui -- --autotest --only=parse --out=../test_out/parse
```

Online tests need the relay running locally (`npm run dev` in `relay/`) and
`--relay=ws://127.0.0.1:8787`.
