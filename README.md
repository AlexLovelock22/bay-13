# Bay 13

Build a robot out of blocks, wheels, hoverblades and guns, then take it out and fight with it. Made with Godot 4.7.

## Running it

1. Install [Git LFS](https://git-lfs.com) before cloning: the models, textures and baked lighting are stored with it.
2. Open the folder in Godot 4.7.2 or newer. The first time, it takes a few minutes to import everything.
3. Press F5.

## Controls

These are what they start as. Esc, then Controls, shows them on a picture of your keyboard, and lets you change them.
The first time the game opens, a short tutorial shows you round. Esc, then Tutorial, starts it again.
Volumes, mouse sensitivity and field of view are on Esc too.

| Building | |
|---|---|
| Mouse, WASD, Space / Shift | look, move, up / down |
| Left / right / middle click | place / remove / copy a part |
| Wheel or R | turn the part |
| Q | parts inventory |
| M | mirror on or off |
| . and , | raise or lower the robot |
| Arrow keys, Home | move the robot round the bay (Up is towards the window), and back to the middle |
| Ctrl+Z / Ctrl+Y | undo / redo |
| F2 | swap to the test robot and back |
| T | drive it in the test area, and back |
| Shift+Y | drive round the breaker's yard (the match map, still partly a block-out) on your own |
| V | while driving on your own: look from the sky, fly round with WASD, Space and Shift, the wheel for how fast, V again to go back |
| G | the garage: up to 40 saved robots, and where the game starts |
| E | in the garage: build on the robot that's out |
| B | blueprints: unlock new parts with tech points |
| F | the Forge: print parts with bolts, as many as you want to fit, or salvage spare ones for half back. Plain blocks are free |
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

F1 hides the interface and F11 is fullscreen.

## Multiplayer

Press N while building, pick a mode and press PLAY. Team deathmatch is the only one you can play so far (`build/modes.gd`), in the breaker's yard: 6 against 6, first to 50 kills, or whoever's ahead after 15 minutes.
People come and go as they like, bots fill the gaps, and if it's full there's a queue. A robot is destroyed when its pilot seat
is, and comes back after a few seconds. Hold Tab for the scores.

PLAY uses the server in `server.cfg`. Under Advanced, which isn't in the packaged game, you can join any other, or start one on your own computer, which closes by
itself once everyone has gone; others join with your address, if UDP port 8442 is let through to you. `server.bat` runs one on its own.

`Host for a friend.bat` runs one that friends elsewhere can join: it asks the router to open the port while it runs, and writes the `server.cfg` they need in `builds/Host`.

The server decides what every shot does.

### Packaging it

`python tools/package.py` makes the two downloads in `builds/`: the game for Windows, set up to join our server, and the server
for Linux. Both need sending out again whenever `VERSION` in `net/link.gd` goes up. They share the password in
`builds/password.txt`, which is made up the first time. It needs the standard (not .NET) Godot and its export templates:
see the top of the script.

Each has a `server.cfg` next to the program, with its address, port, password and so on.

### The server in Docker

Pushing a tag such as `server-v8` has GitHub build the server and publish it as `ghcr.io/alexlovelock22/bay13-server`
(`.github/workflows/server.yml`). Whoever runs it gets it from there: `docker/UNRAID.md` says how to set that up. The number is
`VERSION` in `net/link.gd`, and the build stops if they differ. For another release of the same version, add to it:
`server-v8.1`. It isn't built on every push, as a new `VERSION` shuts out everyone who hasn't got the new game yet.

The server needs none of the pictures, so `tools/stand_ins.py` puts tiny ones in their place instead of downloading 2 GB.

### Reports

The game writes a report each time it's played: the computer, settings, frame rates, stutters and errors (`build/report.gd`).
Esc, then Reports, shows the file. Nothing is sent anywhere.

## Where things are

- `bay13.tscn`: the hangar, and everything in the game. Open this one in the editor.
- `build/`: the game's code: building, driving, weapons, effects.
- `net/`: multiplayer. `server.gd` is the server, `client.gd` the game's end of it.
- `parts/`, `hangar/`: models and textures. `art/`: their Blender files, and `STYLE_GUIDE.md`.
- `tools/`: the scripts that model, paint and export the art.
