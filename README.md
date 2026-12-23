# WS Show — event video control (macOS)

Mac screen = control console. External HDMI screen = fullscreen output (video / images / PDF slides), with crossfades, seamless loops, per-section background music and emergency buttons. EN / VI interface (switch at top right).

Measured on M4 Pro (1080p loop + crossfade): **~61 MB physical memory, ~4% CPU playing, ~16% during a crossfade.**

## Build & run
```bash
scripts/build.sh                 # → build/WS Show.app (copy it to /Applications if you like)
open "build/WS Show.app"
scripts/make-samples.sh          # sample media in samples/ (needs ffmpeg), required by the tests
scripts/test.sh                  # unit tests (150)
scripts/scenario.sh              # in-app operator scenarios (clicks at start/middle/end, races, backup bg…)
```
Practice show: after `make-samples.sh`, run `scripts/make-demo-show.sh` → `samples/Demo.wsshow`.

## How it works
- **Show** = folder `Name.wsshow/` (`show.json` + `media/`). Files are copied in (safe to move to another Mac) unless you choose "Link original files".
- **Tabs → Sections → cells.** Drag videos/images/PDF into a section. Select adjacent cells (⌘/⇧-click) → **Group** = they loop together. A PDF becomes a section of pages in **HOLD** mode (GO / → next page, ← back).
- Each video cell shows its **speaker + %**: click = mute/unmute, right-click = volume.
- Under each section: **music lane** (Once/Loop, volume, mute, Auto-play on enter). A section without a lane keeps the current music playing.
- Click a block to edit its settings (play mode, transition, when done, music duck). **Edit** mode: click selects, green ▶ plays live. **LIVE** mode: click plays immediately, editing is locked.

## Keyboard (console window)
| Key | Action |
|---|---|
| Space / → | GO (next) |
| ← | Back (previous page in HOLD group) |
| ↑ / ↓ | Move NEXT pointer |
| 1–9 | Jump to section 1–9 of the open tab |
| B / L | Blackout / Logo |
| N | Music play/pause |
| hold M (1 s) | Mute all |

## Emergency box
Blackout · Logo · **Backup bg** (right-click a block → "Set as backup background") · Mute all · Stop music · Freeze.

## Pre-show checklist (also the **Check** button)
1. Plug in power, turn on **Do Not Disturb (Focus)**, turn off Hot Corners.
2. Displays: extend (not mirror); Mac built-in screen is the main display (menu bar).
3. Choose **Video →** and **Music →** audio devices at the bottom (mixer / USB card). Yellow dot = HDMI/TV audio. Use **Test tone**.
4. Open the show, press **Check**, fix red items.
5. Switch to **LIVE** before doors open.

If the app ever quits mid-show, reopen it: the output comes back black and the console asks to resume the last cue.

## Notes
- Prefer H.264 / HEVC MP4. 25/50 fps files can judder on a 60 Hz output (Check warns).
- If you only have one screen, use **Output ▸ Windowed output** to rehearse.
- Built with `swiftc` (no Xcode / SwiftPM needed). Dev hooks: `kill -USR1 <pid>` writes window snapshots + status to `build/snapshots/`, `kill -USR2 <pid>` presses GO.

## Operator scenario test

`scripts/scenario.sh` opens the app on a fresh demo show and plays 26 operator scenarios: clicks at the start, middle and end of clips, clicks during crossfades, rapid clicks, GO spam, hold groups, section jumps, blackout and mute during a fade. After each one it checks that the screen matches the live cue, that video is actually moving, and that only one player is audible. The results go to `build/scenario.log` and the engine trace to `build/engine.log`. While it runs the app opens and plays by itself, so don't use it until the test finishes.

## MCP for agents (`build/wsshow-mcp`)

An agent can build a show itself: import videos, images, music and PDFs, write the script (loop groups, once/hold, transitions, end actions, per-clip volume and mute, background music per section with once/loop, volume and mute, plus the backup background), then check the show. If the WS Show app is open, it reloads the show by itself within about 1 second.

Add it to Claude Code:

```bash
claude mcp add wsshow -- "$PWD/build/wsshow-mcp"     # run from the repo folder
```

Add it to Claude Desktop (`~/Library/Application Support/Claude/claude_desktop_config.json`):

```json
{ "mcpServers": { "wsshow": { "command": "/path/to/ws-show/build/wsshow-mcp" } } }
```

Tools: `create_show`, `import_media` (files or folders), `import_pdf`, `get_show`, `set_script` (replace or append), `remove_media`, `check_show`. The script format and its rules are in the `set_script` description, so the agent reads them itself.

Example request to an agent: *"Create the show Gala 2027 in ~/Shows, import the ~/Gala/video folder, then build the script from ~/Gala/kichban.docx: welcome loops clips 1–4 with background music at 50%, opening plays clip 5 once and then returns to the loop, the quiz uses quiz.pdf…"*

## Requirements
macOS 14+, Apple Silicon, Swift toolchain (Command Line Tools). Built with plain `swiftc` — no Xcode project needed.

## License
Code: MIT (see `LICENSE`). Fonts in `Resources/` (Bricolage Grotesque, Nunito) are under the SIL Open Font License 1.1 (see `Resources/OFL-*.txt`).
The Wondersound name and logo (`assets/`, `Resources/wondersound-white.svg`, app icon) are trademarks of Wondersound Music Center and are not covered by the MIT license — replace them in your own builds.
