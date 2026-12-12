# Character Companion

A D&D 5e character sheet and table app for phones, tablets and computers: import your character from
D&D Beyond (a link or the sheet's PDF), play from a table-first sheet, roll dice, and play together
on one Wi-Fi network with the DM's map. A wizard (an AI helper, with your own key or a free one)
answers rules questions and keeps the sheet up to date, with your Yes for every change.

## Download

The newest build, always at the same links:

- **Android:** [CharacterCompanion.apk](https://github.com/ronmurphy/Character-Companion/releases/latest/download/CharacterCompanion.apk).
  Open it on the phone or tablet; Android asks once to allow installs from your browser or files app.
- **Windows:** [CharacterCompanion-Windows.zip](https://github.com/ronmurphy/Character-Companion/releases/latest/download/CharacterCompanion-Windows.zip).
  Unzip and run `CharacterCompanion.exe`. The app isn't signed, so Windows may say it "protected your
  PC": choose More info, then Run anyway.
- **Linux:** [CharacterCompanion-Linux.zip](https://github.com/ronmurphy/Character-Companion/releases/latest/download/CharacterCompanion-Linux.zip).
  Unzip and run `CharacterCompanion.x86_64`.

Every build: [Releases](https://github.com/ronmurphy/Character-Companion/releases). The build's date
and time are in the app's Settings.

## For developers (Godot 4.7)

New to the code, person or AI? Read [MUST_KNOW.md](MUST_KNOW.md) first: the rules that must never be broken,
how the dice and the table work, and the traps we've already fallen into. (The list below dates from early
December.)

Core (no UI, runs headless):
- `core/engine.gd`: the rules engine (our format → computed sheet, every number with its parts).
- `core/import_ddb.gd`: D&D Beyond JSON → our format. All D&D Beyond knowledge lives here.
- `core/ddb_fetch.gd`: import by link: a pasted link or id → `character-service.dndbeyond.com/character/v5/character/<id>` → our format.
- `core/storage.gd`: one `<id>.dndv.json` per character in `user://characters`, atomic writes, `.bak` kept; a re-import keeps `display` (the art theme).
- `core/play.gd`: play-time changes: damage/heal/temp HP, uses of slots and resources, short and long rests; gear (equip, attune, charges, quantity, containers, own items, coins with change).
- `core/refresh.gd`: refresh from D&D Beyond: the build from the download, the play state kept, a list of what changed. Gear changed in the app is kept unless D&D Beyond changed the same thing since the last download (`ddbBase`).
- `core/srd_items.gd`: SRD 5.1 weapons, armour, gear and some magic items for the Gear tab's Add suggestions.
- `core/agent_desk.gd`: the agent's chat per character and the changes it asks for: worked out on a copy, shown with "Should I make that change for you?", applied only on the player's Yes (tap, click or a typed plain yes).
- `core/agent_tools.gd`: the agent's tools (sheet, details, roll, srd_items, propose_change, change_status, rules_lookup, web_search, web_fetch) and its instructions.
- `core/web.gd`, `core/web_get.gd`: DuckDuckGo results and web pages as Markdown, the free rules (SRD 5.1/5.2) through Open5e; fetching them.
- `core/plasma_link.gd`: "Through my computer": the app as a Plasma LLM companion device over Tailscale.
- `core/agent_prefs.gd`, `core/agent_link.gd`, `core/api_link.gd`: the agent settings (key stored encrypted), picking the link, and the API-key link (Anthropic or OpenAI-compatible, works on phones).
- `core/mcp_http.gd`: a tiny MCP server on 127.0.0.1 with a random token, serving those tools to the agent the app starts.
- `core/acp_link.gd`: on a computer, starts Claude Code's ACP adapter (or another ACP agent's command from the settings) (`claude-agent-acp`, Node.js) with no built-in tools (no files, commands or web), only the app's tools; streams its answers into the chat; stops it after 15 idle minutes.
- `core/util.gd`: helpers (JS-like truthiness, number formatting, slug/title).

`engine.gd` and `import_ddb.gd` are ports of `viewer/index.html` (#engine, #import-ddb), which stays the reference.

UI:
- `ui/kit.gd`: building blocks (panels, labels, pips, bars, icons, taps), from `mockups/godot/render.gd`. `K.S` is 1 in the app, 2 for pictures.
- `ui/panel.gdshader`: the one panel shader (fill, grain, bevel, border, stitch, highlight).
- `ui/themes.gd`: the five art themes (obsidian, walnut, hearthstone, journal, vellum), chosen per character.
- `ui/sheet.gd`: the table-first sheet with tabs, breakdown sheets, rest, theme picker and quick rolls; the Ask pill (bottom right, draggable, tucks away while scrolling) and the agent chat.
- `ui/agent_setup.gd`: the agent settings sheet (the gear on the character list). `ui/markdown.gd`: the agent's Markdown in the chat.
- `ui/table.gd`: the table view for tablets in landscape and wide windows: a big area (a tab now; the map and dice later) and the sheet in a panel, floating (default), docked left or right, or folded to a rail.
- `ui/roster.gd`: the character list (design A) and the "Add a character" sheet (link, file, sample).
- `main.gd`: opens the last character, else the list.
- `samples/sample.dndv.json`: the sample character (our format), on the building computer only: it is never in the repo, so a public build has no "Try the sample".
- `fonts/`: SIL OFL fonts (Google Fonts, Noto Sans Runic).

Tests:
- `godot --headless --path app -s res://tests/run_tests.gd`: against D&D Beyond's own PDF numbers, plus link parsing, storage, play, casting, refresh and prepared spells, gear, coins and item uses, the agent's Yes/No changes web and Markdown conversion (207 checks).
- `godot --headless --path app -s res://tests/fetch_live.gd -- <link or id>`: downloads and converts a public character, live.
- `godot --path app -s res://tests/render_shots.gd [-- obsidian walnut:Spells journal:breakdown ...]`: pictures of the sheet in `mockups/shots/app/` (needs a window).
- `godot --path app -s res://tests/render_roster.gd`: the character-list design options.
- `godot --path app -s res://tests/render_spells.gd -- <D&D Beyond JSON> [theme] [spell]`: the Spells tab (ready, spellbook, opened, cast).
- `godot --path app -s res://tests/render_refresh.gd -- <character files>`: the list with Refresh, and the "what changed" sheet.
- `godot --path app -s res://tests/render_table.gd -- <D&D Beyond JSON> <out dir> float left right folded slid`: the table view at tablet size.
- `godot --path app -s res://tests/render_gear.gd -- <D&D Beyond JSON> <out dir> page coins add item ...`: the Gear tab with sample items, and its pop-ups.
- `godot --path app -s res://tests/render_ask.gd -- <D&D Beyond JSON> <out dir> pill tucked left empty chat yes typed`: the Ask pill and the chat (made-up agent words); `live` asks Claude for real; `md` shows a Markdown reply.
- `godot --headless --path app -s res://tests/relay_check.gd -- 127.0.0.1:18777 "question"`: "Through my computer" against a Plasma LLM test window (`~/.config/plasmallm/tools/plasmallm-test-window.sh`), never the live one.
- `godot --headless --path app -s res://tests/web_live.gd -- <query>`: the three internet tools for real.
- `godot --path app -s res://tests/render_agent_setup.gd -- <out dir> list claude acp api`: the gear and the settings sheet.
- `godot --headless --path app -s res://tests/mcp_check.gd`: the MCP server over real HTTP (token, tools, a change held until Yes).
- `godot --headless --path app -s res://tests/acp_live.gd -- "<question>" [yes|no]`: a real question to Claude through the link (uses the Claude account). While the screen is locked, run renders through `~/.config/plasmallm/tools/godot-offscreen.sh WxH <godot args>`.

Licences: this work includes material taken from the System Reference Document 5.1 ("SRD 5.1") and 5.2 ("SRD 5.2") by Wizards of the Coast LLC, available at https://dnd.wizards.com/resources/systems-reference-document. The SRD 5.1 and 5.2 are licensed under the Creative Commons Attribution 4.0 International License, https://creativecommons.org/licenses/by/4.0/legalcode. The fonts (SIL Open Font License 1.1), the icons (Apache 2.0) and the rest: see CREDITS.md.
