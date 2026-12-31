# Fury of the Furries

![The title screen: four angry Furries in front of a volcano](docs/screenshots/title.jpg)

A native Windows remake of the 1993 DOS game by Kalisto, built with Godot 4.8. The rules (movement, collision, enemies, water, the rope) are ported from the original program; the art is redrawn, and the screen is widescreen.

All ten worlds are in: 181 levels with bonus rooms, the tower and the ending, saved games, music, and controller support with vibration.

## Screenshots

| **Desert**<br>![Desert world](docs/screenshots/desert.jpg) | **Lagoon**<br>![Lagoon world](docs/screenshots/lagoon.jpg) | **Forest**<br>![Forest world](docs/screenshots/forest.jpg) |
|---|---|---|
| **Pyramid**<br>![Pyramid world](docs/screenshots/pyramid.jpg) | **Mountain**<br>![Mountain world](docs/screenshots/mountain.jpg) | **Factory**<br>![Factory world](docs/screenshots/factory.jpg) |
| **Village**<br>![Village world](docs/screenshots/village.jpg) | **Castle**<br>![Castle world](docs/screenshots/castle.jpg) | **Machine**<br>![Machine world](docs/screenshots/machine.jpg) |

## Build and play

1. Download **Godot 4.8 stable** for Windows and its **export templates** from [godotengine.org](https://godotengine.org/download/archive/4.8-stable/).
2. Make the folder `tools/godot` (it isn't in Git, the files are too big) and put these four files in it. The last two are inside the export templates file (`.tpz`, an ordinary zip: rename it to `.zip` to open it):
   - `Godot_v4.8-stable_win64.exe`
   - `Godot_v4.8-stable_win64_console.exe`
   - `windows_release_x86_64.exe`
   - `windows_debug_x86_64.exe`
3. Double-click `rebuild.bat`. It needs [PowerShell 7](https://aka.ms/powershell) and makes `build/FuryOfTheFurries.exe`.
4. Double-click `play.bat`.

To change the game, open `game/project.godot` in Godot.

## Controls

| | Keyboard | Controller |
|---|---|---|
| Move | Arrows or WASD | Stick or D-pad |
| Jump | Up or W | Bottom button (A / Cross) |
| Use power | Space or Ctrl | Left button (X / Square) |
| Change Furry | Down, standing still | Down, standing still |
| Menu | Esc or F10 | Back / Share |

F2 switches between the new and the original graphics, F11 is full screen, M turns the music off and on.

Yellow shoots fire, red bites, green swings on a rope, blue dives.

## What's in here

| Path | What it is |
|---|---|
| `game/` | The Godot project: scripts, art, music, level data, tests |
| `tools/` | Scripts that prepare art and data, and that run the tests |
| `docs/screenshots/` | The pictures on this page |
| `build.ps1` | Makes the exe. `rebuild.bat` runs it with a double-click |
| `play.bat` | Starts the exe |

The main scripts in `game/scripts`: `game_sim.gd` has all the rules, `level_data.gd` reads a level, `level.gd` draws it, `scenes.gd` shows the pictures between levels, `menu.gd` is the menu, and `game.gd` has settings, saves, music and controllers.

## Tests

Run these from the project folder in Git Bash. `<folder>` is a full path for pictures and logs.

- `sh tools/check.sh` checks every script for mistakes.
- `sh tools/test.sh <folder> [menu|play|levels]` tests menus, controllers, play-throughs and a selection of levels.
- `sh tools/tour.sh <folder> <level...>` visits levels and saves pictures.
- `sh tools/flow.sh <folder>` goes through every exit and hidden door. It reports level 49 as failed: see below.

To start on a level, set `FURY_LEVEL`. `FURY_PAD=playstation` (or `nintendo`, `xbox`) forces a set of button pictures.

Levels: 1-10 Desert, 11-20 Lagoon, 21-30 Forest, 31-40 Pyramid, 41-50 Mountain, 51-60 Factory, 61-70 Village, 71-80 Castle, 81 and up Machine, 301-303 ending.

## Changing the art and data

The tools need Python with `pip install pillow numpy scipy`. Run them from the project folder.

- After editing a world's `tiles.png` in `game/assets/<world>`, run `python tools/build_world.py --atlas <world>`: the game uses the `atlas.png` it makes. Always give `--atlas`. Pictures in `tools/redrawn.txt` are finished art and are never overwritten.
- After editing `game_over`, `world_complete` or `victory` in `game/assets/scenes`, run `python tools/build_sides.py`, which makes what wide screens show beside them.
- `tools/build_buttons.py` draws the controller buttons.

### Tools that need the original game

The original 1993 files aren't in Git, and playing, building and changing the game doesn't need them: everything taken from them is already in `game/`. Only these tools do. They expect the original game in `source/`, and all but the first also need `fury_loaded.mem`, a memory image of the original program, in `tools/verify/`.

- `tools/convert.py` writes the sounds.
- `tools/convert_levels.py 1 2 3 4 5 6 7 8 9 10` writes the levels, `tools/convert_menu.py` the original menu pictures.
- `sh tools/verify/compare.sh <python> <folder> <seed> <runs> <ticks> <level...>` plays random input through the original program and the remake and compares every step (`pip install unicorn`).
- `tools/music/convert_music.py` plays the original songs through the original music driver and records them. It also needs `pip install unicorn soundfile ziglang`, and its renderer built first: `python -m ziglang cc -O2 -o tools/music/render.exe tools/music/render.c tools/music/opl3.c`.

## Still to do

- Steam features. Through Steam Input a PlayStation controller can look like an Xbox one.
- Try real controllers; so far only simulated ones have been tested.
- Play from start to finish by hand.
- Level 49: a loose block lies on the cracked floor over the exit. Moving it in normal play hasn't been tried.

## Made with

[Godot](https://godotengine.org) (MIT), the Luckiest Guy font (`game/assets/fonts/LuckiestGuy-LICENSE.txt`) and, only as a tool for recording the music, Nuked OPL3 (LGPL, `tools/music/LICENSE`).
