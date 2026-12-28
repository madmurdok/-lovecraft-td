# BRU-165: painted day lighthouse screen (accepted by the owner 2026-12-28)

The kept copy of the art kit: LT-226 imports from here, LT-289, LT-291 and LT-292 use the sources.
The working folder with every sketch is outside git (`.data/lovecraft-td/BRU-165`). Run the scripts from this folder or from `mocks/`.

| What | Where |
|---|---|
| Accepted look | `mocks/u_day@2x.png`, `u_yith@2x.png`, `u_other@2x.png` (code: `mocks/final11.py`) |
| Pictures for the game | run `uv run --no-project --with pillow python export.py`: it writes `export/` (58 pictures, `manifest.json`, `screen.json`, `room_items.json`) |
| Spec and owner decisions | `kit-spec.md` |
| Editable paint programs | `trace/<name>/paint.py`; hand-fixed sources in `fixed/`; scenery code in `pieces.py`, `mocks/backdrop.py`, `mocks/rift_art.py`; messenger `envoy.py` |
| All rooms in the ladder room | `mocks/ladder_rooms.png` |
| Idea for the grotto on the map (LT-289) | `mocks/G-map.png` |
| Prompts and seeds of the sketches | `sketch-prompts/` (pictures stay outside git) |
| Check reports | `checks/` |
| Composition brainstorm | `brainstorm.md` |

Tasks: LT-226 (screen), LT-290 (free building), LT-291 (houses on the board), LT-292 and LT-277 (buyers), LT-289 (grotto on the map).
