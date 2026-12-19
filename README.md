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
| F4 | swap hangar |
| T | drive it in the test area, and back |

| Driving | |
|---|---|
| WASD | drive |
| Space / Shift | hover higher / lower |
| Left click | fire |
| Right click | zoom (rail guns) |
| R | reload (rail guns) |
| F | flip upright |

F1 hides the interface and F11 is fullscreen.

## Where things are

- `bay13.tscn`: the hangar the game starts in. `main.tscn` is the older one.
- `build/`: the game's code: building, driving, weapons, effects.
- `parts/`, `hangar/`: models and textures. `art/`: their Blender files, and `STYLE_GUIDE.md`.
- `tools/`: the scripts that model, paint and export the art.
