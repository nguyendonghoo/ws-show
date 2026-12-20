---
name: wsshow-build-show
description: Use when asked to build, set up, fill in or change a WS Show show (Wondersound event video playback app, .wsshow folder) from video files, music and an event rundown/script (kịch bản, timeline, chương trình sự kiện), or when the wsshow MCP tools (create_show, import_media, set_script) are available and the task is about event video cues, loops, background music or a quiz PDF.
---

# Building a WS Show show from videos + a rundown

## How the app plays a show (what the script must fit)

- The operator presses **GO** (Space) to start the **NEXT** cue. NEXT walks the cues of **one tab** in order: sections top to bottom, cues left to right. At the end of a tab GO does nothing.
- A **tab** is a whole running order. Use **one main tab for the programme**. Put the time slots in it as **sections**, in rundown order. Add a second tab ("Dự phòng") only for spare material.
- A **cue** = one media file, or a **group** (several files that play in sequence; a loop group loops seamlessly).
- Each **section** can have one **background music lane**: tracks, once/loop, volume, mute, autoStart, stopOnEnter.
- Audio files never go in cues, only in a section's music lane.

## Recipe

1. **Import everything first.** Call `create_show` (or use the given `.wsshow`). Then `import_media` with every video, image and music folder, then `import_pdf` for every PDF. Paths may use `~`.
   - If two folders share file names (game1/01-question-1.mp4, game2/01-question-1.mp4), import each folder in its own call with a `prefix` ("tc1-", "tc2-").
   - If the media come to more than about half of the free disk space, use `link:true` and put the show inside the event folder.
2. Call **`get_show`**. If the names are long or look alike (`gift-of-music-tiet-muc_03-hai-lam`), call **`rename_media`** to short operator labels ("TM 03 · Hải Lâm", "TC1 · Câu 1"); the cells show these names live. Then Use the exact media names it returns (`name`, file name without its extension). PDF pages are named like `Quiz_YEP – trang 1`.
3. Write the **whole script in ONE `set_script` call with mode `replace`**: the main tab with every section in rundown order, including the PDF section (rebuild it from its page names), plus the backup tab. Don't stitch tabs together with append to get the order right.
4. If `set_script` returns errors, nothing was written. Fix every listed problem and call it again.
5. Run **`check_show`**. Write the final message only from its real output.

## Mapping a rundown line to cues

| Rundown says | Cue / section settings |
|---|---|
| Welcome / waiting screen, logo or background "chiếu loop" | Group of the background videos, `mode:"loop"`, **every cell `muted:true`**. Section music = lounge track, `mode:"loop"`, volume 0.3–0.5, autoStart |
| Countdown / opening clip, then MC | Countdown `once`, `endAction:"next"`, `transition:"cut"`; then the MC background `loop`, muted |
| VTC / speech video with its own voice (CEO, sponsor) | `once`, cell volume 1, `music:"off"`, `endAction:"returnToLoop"` (back to the background that was looping) |
| Quiz / Q&A / slides, "MC đọc câu hỏi" | `import_pdf` → hold group (`mode:"hold"`). Operator steps with GO and ◀ Back |
| Award / walk-on / dance section | Background loop **muted**; section music for that part |
| Short sting / SFX "mỗi lần…" | Its own section music lane: `mode:"once"`, `autoStart:false`. The operator fires it with ▶ on that lane or the **N** key |
| End / thank you | `once`, `endAction:"holdLastFrame"` (or `"logo"`) |
| Silence when entering a part | `"music":{"tracks":[],"stopOnEnter":true}` on that section |

- **Background and decorative loops are always `muted:true`.** Event audio goes to the house mixer. A loop's own sound on top of the section music is the most common mistake.
- Mark **one** cue `emergency:true`: the welcome/logo loop, or a still image in the backup tab. The operator's "Backup bg" button toggles to it and back.
- A cue is all videos or all images, never mixed. `hold` is for images only.
- Don't start a section with the same loop the previous section ended on. It would cost the operator an extra GO for no change on screen; `returnToLoop` already goes back to it. Repeat a background only when another cue sits in between.

## Final message to the user

Write it in the user's language, in this order:

1. The path to the show.
2. The running order: section → what plays → what the audio does. One line per section.
3. Operator actions the show cannot automate: the key or button for each (GO/Space, N for music, ▶ on a lane, Backup bg).
4. Mismatches you found: a duration differs from the rundown, a rundown item has no file, a file is not used. Take these from `check_show` plus your own comparison.

Report success only after `check_show` returns. If it lists problems, fix them or list them.

## Common mistakes

| Mistake | Effect |
|---|---|
| One tab per time slot | GO stops at the end of every tab; the operator has to switch tabs live |
| Loops not muted | Two audio sources fight with the lounge music |
| `import_pdf` after `set_script`, then append | Quiz ends up in the wrong place or a duplicate tab |
| Guessing media names | `set_script` fails; read them from `get_show` |
| "Done!" before `check_show` | Missing files or unused media go unreported |
