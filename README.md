# Peg Solitaire 3D — SOLO

A 3D recreation of the classic Greek **SOLO** peg-solitaire board game,
built with **Godot 4.8**. Jump pegs over their neighbours to remove them
and try to finish with as few pegs as possible — ideally just one.

![SOLO board](preview.png)

## Features

- 3D board and pegs modelled after the original SOLO game
- Start menu with player name and a per-name high-score table
  (best = fewest pegs left), saved locally
- End-of-game rating exactly as printed in the original game:
  from «καθυστερημένος» (9 pegs, 0–50 points) up to
  «σπάνια μεγαλοφυΐα» (1 peg, 180–240 points)
- Orbit camera with mouse or touch, wheel / pinch zoom
- All game logic in a single file: `Main.gd`
- Exports for Android, Windows, Linux and Web

## How to play

1. Enter your name and press **Παίξε** (Play).
2. Click / tap a peg to select it — green markers show valid jumps.
3. Click / tap a marker to jump over the middle peg and remove it.
4. The game ends when no jumps remain. Fewer pegs left is better.
5. The ⟲ button restarts the game; the 🏠 button returns to the
   menu and the high-score table.

### Controls

| Action | Mouse / keyboard | Touch |
| --- | --- | --- |
| Select peg / jump | Left click | Tap |
| Orbit camera | Drag | One-finger drag |
| Zoom | Mouse wheel | Pinch |
| Rotate camera | Q / E | — |
| Reset camera | R | — |

## Downloads

Ready-to-play builds for Android, Windows, Linux and Web are on the
[Releases page](https://github.com/sirxarisios/3D-peg-solitaire-in-greek/releases/latest).

## Running the project

1. Download **Godot 4.8** (standard, non-.NET) from
   https://godotengine.org/download/
2. Import `project.godot` and press **F5**.

## Project structure

- `Main.gd` — all game logic (board, moves, camera, menu, scores)
- `Main.tscn` — main scene (board, camera, light, environment)
- `models/` — board and peg models (`.glb`)
- Renderer: Compatibility (works on Web and Android)
