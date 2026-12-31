# Fury of the Furries

![The title screen: four angry Furries in front of a volcano](docs/screenshots/title.jpg)

A native Windows remake of the 1993 DOS game by Kalisto, built with Godot 4.8. The rules (movement, collision, enemies, water, the rope) are ported from the original program; the art is redrawn, and the screen is widescreen.

All ten worlds are in: 181 levels with bonus rooms, the tower and the ending, saved games, music, and controller support with vibration.

## Download and play

**[Download FuryOfTheFurries.exe](https://github.com/martinmaskell/fury-of-the-furries/releases/download/v0.9.0/FuryOfTheFurries.exe)** (422 MB, 64-bit Windows 10 or 11), then double-click it. It's free, and there is nothing to install.

Windows may say "Windows protected your PC", because the game isn't signed. Choose **More info**, then **Run anyway**.

This is version 0.9, an early release: the whole game is there, but it hasn't been played by hand from start to finish. Please [report problems](https://github.com/martinmaskell/fury-of-the-furries/issues). All versions are on the [releases page](https://github.com/martinmaskell/fury-of-the-furries/releases).

## Screenshots

| **Desert**<br>![Desert world](docs/screenshots/desert.jpg) | **Lagoon**<br>![Lagoon world](docs/screenshots/lagoon.jpg) | **Forest**<br>![Forest world](docs/screenshots/forest.jpg) |
|---|---|---|
| **Pyramid**<br>![Pyramid world](docs/screenshots/pyramid.jpg) | **Mountain**<br>![Mountain world](docs/screenshots/mountain.jpg) | **Factory**<br>![Factory world](docs/screenshots/factory.jpg) |
| **Village**<br>![Village world](docs/screenshots/village.jpg) | **Castle**<br>![Castle world](docs/screenshots/castle.jpg) | **Machine**<br>![Machine world](docs/screenshots/machine.jpg) |

## Build it yourself

Only needed if you want to change the game. You need a 64-bit Windows 10 or 11 PC, an internet connection the first time, and about 4 GB of free space. There is nothing to install first: no Node, no npm, no Godot.

1. **Get the project.** Click the green **Code** button at the top of this page, choose **Download ZIP**, and unzip it. Or, with Git:
   ```
   git clone https://github.com/martinmaskell/fury-of-the-furries.git
   ```
2. **Build it.** Double-click `rebuild.bat` in the project folder. The first time it downloads Godot 4.8 (1.4 GB) from Godot's official releases, checks it, and then builds the game. Later builds skip the download.
3. **Play it.** When it says "Done", double-click `play.bat`.

The finished game is one file, `build/FuryOfTheFurries.exe`. It runs by itself, so you can copy it anywhere.

If Windows warns about running `rebuild.bat`, choose **More info**, then **Run anyway**. If the download is interrupted, run `rebuild.bat` again and it carries on.

**To change the game,** run `rebuild.bat` once, then start `tools/godot/Godot_v4.8-stable_win64.exe` and open `game/project.godot` with it. After your changes, run `rebuild.bat` again.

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
| `build.ps1` | Downloads Godot if it's missing and makes the exe. `rebuild.bat` runs it with a double-click |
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

Licences are in `THIRD-PARTY-LICENSES.txt`.

[Godot](https://godotengine.org) (MIT), the Luckiest Guy font (`game/assets/fonts/LuckiestGuy-LICENSE.txt`) and, only as a tool for recording the music, Nuked OPL3 (LGPL, `tools/music/LICENSE`).
