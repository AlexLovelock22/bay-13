# Bay 13

Build a robot out of blocks, wheels, hoverblades and guns, then take it out and fight with it. Made with Godot 4.7.

## Play it

**[Download the launcher](https://github.com/AlexLovelock22/bay-13/releases/latest/download/Bay13-Launcher.exe)** (Windows)

1. Download `Bay13-Launcher.exe` from the link above, and run it. It's the only file you need.
2. Press **INSTALL**. It's about 3 GB the first time.
3. Press **PLAY**.

Keep the launcher, and start the game from it each time. When there's a new version it says so, and downloads only what's changed.

Windows may say it doesn't recognise the launcher, as it isn't signed. If you're happy to run it, choose **More info**, then **Run anyway**.

## Working on it

To open the project itself, rather than play the game:

1. Install [Git LFS](https://git-lfs.com) before cloning: the models, textures and baked lighting are stored with it.
2. Open the folder in Godot 4.7.2 or newer. The first time, it takes a few minutes to import everything.
3. Press F5.

## Controls

These are what they start as. Esc, then Controls, shows them on a picture of your keyboard, and lets you change them.
The first time the game opens, a short tutorial shows you round, then has you fight a few easy bots. Esc, then Tutorial, starts it again.
Volumes, mouse sensitivity and field of view are on Esc too.

| Building | |
|---|---|
| Mouse, WASD, Space / Shift | look, move, up / down |
| Left / right / middle click | place / remove / copy a part |
| Wheel or R | turn the part |
| X | swap between the left and right electroplate |
| Q | parts inventory |
| C | accent colour, here or in the garage: one for the robot's guns, seat, and wheels, legs, hoverblades or thrusters. Blocks are always their tier's colour |
| M | mirror on or off |
| . and , | raise or lower the robot. It goes up by itself when a part needs the room underneath |
| Arrow keys, Home | move the robot round the bay (Up is towards the window), and back to the middle |
| Ctrl+Z / Ctrl+Y | undo / redo |
| F2 | swap to the test robot and back |
| F4 | show hitboxes: the room each part really takes up. Parts can go anywhere these don't overlap, guns also need their yellow kept clear, and legs 4 blocks between them. With F1, they're all that's shown |
| F5 | show the centre of mass, with a line down to the pad under it. Everything joined to the robot counts towards it, by its weight |
| T | drive it in the test area, and back: the breaker's yard, with a wall, a big cube and a copy of your own robot to shoot at, and a block of each tier's cubes off to the left |
| E | in the test area, when the game's run from its project: move containers, scrap and rocks about the map, or get more from the prop case with Q, and change how the ground and plants look with L. Its keys are along the bottom of the screen |
| V | while driving on your own: look from the sky, fly round with WASD, Space and Shift, the wheel for how fast, V again to go back |
| G | the garage: up to 40 saved robots, and where the game starts |
| E | in the garage: build on the robot that's out |
| B | blueprints: unlock new parts with tech points |
| F | the Forge: print parts with cores, as many as you want to fit, or salvage spare ones for half back. |
| N | battle: pick a mode and play |

| Driving | |
|---|---|
| WASD | drive |
| Space / Shift | hover higher / lower |
| Left click | fire |
| Right click | zoom (rail guns) |
| R | reload (rail guns) |
| F | flip upright |
| Q | spot the enemy you're looking at: your team sees them through walls for 45 seconds |
| Tab (hold) | scores |
| M | in a match: the whole map, and M again to close it |
| F4 | show hitboxes: what shots and robots really hit. Robots' parts are blue, orange and green, towers' yellow and everything solid on the map white |

F1 hides the interface and F11 is fullscreen.

## Multiplayer

Press N while building, pick a mode and press PLAY. Team deathmatch is the only one you can play so far (`build/modes.gd`), in the breaker's yard: 6 against 6, first to 15 kills, or whoever's ahead after 15 minutes.
Your robot's tier decides which match you get. If there's one going with room you're straight in. If not you wait in that tier's queue, and the first
one there starts a 30 second countdown to a new match. A queue with fewer than 4 people when it's done goes in with the tier above or below, if there's
anyone there, but nobody ever meets a robot more than one tier from their own. The board on that screen shows how many are online, and in each tier's
queue and matches. Click a tier there for your robots of it.

People come and go as they like, and bots of the match's tier fill the gaps: fewer of them if the server has so many matches going that it couldn't
keep up. A robot is destroyed when its pilot seat
is, and comes back after a few seconds. Hold Tab for the scores.

To watch instead of play, type ↑ ↑ ↓ ↓ ← → ← → during a match (`net/spectator.gd`). A bot takes over your robot, and left and right click go from one
robot to the next. V flies free. Everyone's tag shows, on both sides. The same keys give you your robot back. You're not paid for the rest of that round.

Matches pay cores for each minute played, each kill, damage and healing, and winning. They pay tech points too, to those who see one through: 2 for
that, 2 more for winning, 1 for each kill and 1 for each whole robot's worth of damage or healing, with no limit (`net/pay.gd`
has the numbers). You have to hurt or heal somebody to be paid. If you leave early you keep what you've earned so far, but there's nothing
for winning and no tech points. Tech points come in tiers: you're paid the tier of the robot you played as (every part adds
to its robot's ranking, and `RANKS` and `MARKS` in `build/tiers.gd` say how much and what each tier takes), and a part is unlocked with points of its own tier or the one below. Each tier pays twice as many as the last. The server works it out, and it's kept on the player's own computer.

PLAY joins our usual server (`USUAL` in `net/link.gd`), unless a `server.cfg` next to the game gives another. Under Advanced you can join any other, or start one on your own computer, which closes by
itself once everyone has gone; others join with your address and `:8443` after it, if UDP port 8443 is let through to you. `server.bat` runs one on its own.
In the game people have, Advanced is hidden until you press ↑ ↑ ↓ ↓ ← → ← → on that screen.

`Host for a friend.bat` runs one that friends elsewhere can join: it asks the router to open the port while it runs, and says what they need to type.

The server decides what every shot does.

### The development server

There are two of everything, and they never touch: the live server, and one on your own computer for while the game's being made.
`Development server.bat` starts yours: a database, the accounts service and a match server, with none of the live one's players in it. Ctrl+C stops it.
Once that's been run on a computer, playing from Godot's editor starts it all as well, in a window down on the taskbar, and it stops when the game does.

- The first time, it fetches PostgreSQL (390 MB). It needs the .NET 10 SDK: `winget install --id Microsoft.DotNet.SDK.10 --exact`. It's all kept in `builds/dev`: delete `builds/dev/data` for an empty database.
- It makes `server.cfg`, so that PLAY joins your computer when the game's run from the project. Delete that to join the live server. It's never in Git, so
  the game people have always joins the live one.
- Signing in offers three test players as well as Steam. A live server can't: it won't start if it's asked to.

The live server only changes when a release is tagged, and gets the same code.

### Accounts

`accounts/` is the service that knows who players are and what they have, in C#, with a PostgreSQL database. The game keeps robots, points, cores and parts there. Players sign in
with Steam in their browser, and are called what they're called on Steam from then on. The game only asks for things, such as printing a part: the service decides, by the prices in `accounts/rules.json`.

- A match server that's been told where it is (`accounts` and `match_key` under `[server]` in its `server.cfg`, or `BAY13_ACCOUNTS` and `BAY13_MATCH_KEY`) only lets in people who are
  signed in, with parts they own, and has it pay them (`net/teller.gd`). The key is what shows it's our server. The game brings a pass, which works once. Without those, anyone can play.
- Where there's an accounts service, there's only a sign-in screen till you've signed in: no robots, parts or cores are loaded. Once you have, it works without the service too, from this computer's copy.
  New accounts start with nothing from before, and whatever's on the computer stays there unused. Servers started from Advanced don't have accounts, so they don't pay.
- After changing a price or a tier, run `tools/export_rules.gd`. A server release stops if it's been forgotten.
- To sign in, start your development server, run the game from the project, and go to Settings, Player. The page it opens has test players as well as Steam.
  A `server.cfg` made before there were accounts needs `accounts="http://localhost:8480"` adding under `[join]`.
- The live service's address is `ACCOUNTS` in `build/player.gd`, so everyone has to sign in to play the released game.
- **Every match is kept**: who was in it, how they did, and who left early. http://localhost:8480/battles shows them on the development server. On the live one it needs a password (`BAY13_PAGE_KEY`), and there's no page without.
- **Staff** see reports, kick and ban players, and warn everyone of a restart at `/staff`: http://localhost:8480/staff on the development server, where test player 1 is the owner. On the live one the owner is
  whoever's Steam ID is `OURS` in `accounts/Settings.cs`, or in `BAY13_OWNER` if that's set. They say who else is staff.
- To change the database, add a file to `accounts/sql`. Never change one that's been released.
- `powershell -ExecutionPolicy Bypass -File tools\dev.ps1 -Check` checks it all, in a database of its own.

### Packaging it

`python tools/package.py` makes the two downloads in `builds/`: the game for Windows, set up to join our server, and the server
for Linux. Both need sending out again whenever `VERSION` in `net/link.gd` goes up. It needs the standard (not .NET) Godot and its export templates:
see the top of the script.

Each has a `server.cfg` next to the program, with its address, port and so on.

### Releasing it

Commit and push, then push a tag: `v8.1`, then `v8.2` and so on. The first number is `VERSION` in `net/link.gd`, and the builds stop if
they differ. GitHub then makes both halves from the same code:

- **The game**, as a [release](https://github.com/AlexLovelock22/bay-13/releases) (`.github/workflows/game.yml`), split up so that
  people only download what's new. The code is one small file, replaced each time. The art is in others that are never changed: each
  release adds one with whatever art is new. `game.json` lists what a release needs, much of it kept in older ones, so
  **don't delete old releases**.
- **The server**, as `ghcr.io/alexlovelock22/bay13-server` (`.github/workflows/server.yml`). `docker/UNRAID.md` says how to run it.

- **The accounts service**, as `ghcr.io/alexlovelock22/bay13-accounts` (`.github/workflows/accounts.yml`).

`server-v8.2` releases only the server, for a fix that doesn't need a new game, and `accounts-v8.2` only the accounts service.

Old copies of changed art stay behind in the older files. When they add up, the build says so: a tag such as `v8.3-fresh` starts again
with all the art in new files, and everybody downloads the whole game once more. The older releases can go after that.

Importing the art takes 11 minutes, so when it changes on `main`, `.github/workflows/import.yml` does it ahead of time and keeps the result for
releases to start from. If there's been no release or new art for a week GitHub throws that away, and the next release takes the 11 minutes. To save
it that, run Import from the Actions page first.

### The launcher

Players only need `Bay13-Launcher.exe`, from the [newest release](https://github.com/AlexLovelock22/bay-13/releases/latest). It installs the game in
`%LOCALAPPDATA%\Bay13`, keeps it up to date and starts it. It's in `launcher/`, in C#, and every release has it. After changing
it, put `NUMBER` in `Updater.cs` up by one, and the ones people have replace themselves. `python launcher/build.py` makes one to try, in `builds/`:
`--to=folder` has it put the game somewhere else.

### Limits

GitHub allows 10 GB of Git LFS downloads a month. A release fetches about 0.3 GB and any new pictures, twice over: once for each
half. `tools/stand_ins.py` puts tiny pictures in place of the rest. The first release, and a fresh one, fetch all 2.5 GB.

`python tools/split.py` does the splitting: see the top of it.

### Reports

The game writes a report each time it's played: the computer, settings, frame rates, stutters and errors (`build/report.gd`).
Esc, then Reports, shows the file. Nothing is sent anywhere.

## Where things are

- `bay13.tscn`: the hangar, and everything in the game. Open this one in the editor.
- `build/`: the game's code: building, driving, weapons, effects.
- `net/`: multiplayer. `server.gd` is the server, `client.gd` the game's end of it.
- `parts/`, `hangar/`: models and textures. `art/`: their Blender files, and `STYLE_GUIDE.md`.
- `launcher/`: what players install and update the game with.
- `tools/`: the scripts that model, paint and export the art.
- `website/`: the website. `Website.bat` shows it on this computer, at http://localhost:8482.

& "C:\Users\kloak\RC26-Godot\Road map.bat"
