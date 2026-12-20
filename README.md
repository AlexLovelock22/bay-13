# Bay 13

Build a robot out of blocks, wheels, hoverblades and guns, then take it out and fight with it. Made with Godot 4.7.

## Running it

1. Install [Git LFS](https://git-lfs.com) before cloning: the models, textures and baked lighting are stored with it.
2. Open the folder in Godot 4.7.2 or newer. The first time, it takes a few minutes to import everything.
3. Press F5.

## Controls

| Building | |
|---|---|
| Mouse, WASD, Space / Shift | look, move, up / down |
| Left / right / middle click | place / remove / copy a part |
| Wheel or R | turn the part |
| Q | parts inventory |
| M | mirror on or off |
| . and , | raise or lower the robot |
| Ctrl+Z / Ctrl+Y | undo / redo |
| F2 | swap to the test robot and back |
| T | drive it in the test area, and back |
| N | multiplayer: join a server, or start one |

| Driving | |
|---|---|
| WASD | drive |
| Space / Shift | hover higher / lower |
| Left click | fire |
| Right click | zoom (rail guns) |
| R | reload (rail guns) |
| F | flip upright |

F1 hides the interface and F11 is fullscreen.

## Multiplayer

Press N while building. "Start one here and join" runs a server on your computer, which closes by itself once everyone has gone;
others join with your address, if UDP port 8442 is let through to you. `server.bat` runs one on its own.

The server decides what every shot does. Destroyed robots come back after a few seconds. There's no score yet.

### Packaging it

`python tools/package.py` makes the two downloads in `builds/`: the game for Windows, set up to join our server, and the server
for Linux. Both need sending out again whenever `VERSION` in `net/link.gd` goes up. They share the password in
`builds/password.txt`, which is made up the first time. It needs the standard (not .NET) Godot and its export templates:
see the top of the script.

Each has a `server.cfg` next to the program, with its address, port, password and so on.

### Reports

The game writes a report each time it's played: the computer, settings, frame rates, stutters and errors (`build/report.gd`).
Esc, then Reports, shows the file. Nothing is sent anywhere.

## Where things are

- `bay13.tscn`: the hangar, and everything in the game. Open this one in the editor.
- `build/`: the game's code: building, driving, weapons, effects.
- `net/`: multiplayer. `server.gd` is the server, `client.gd` the game's end of it.
- `parts/`, `hangar/`: models and textures. `art/`: their Blender files, and `STYLE_GUIDE.md`.
- `tools/`: the scripts that model, paint and export the art.
