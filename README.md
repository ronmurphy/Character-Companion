# Character Companion

A D&D 5e character sheet and table app for phones, tablets and computers: import your character from
D&D Beyond (a link or the sheet's PDF), play from a table-first sheet, roll dice, and play together
on one Wi-Fi network with the DM's map. A wizard (an AI helper, with your own key or a free one)
answers rules questions and keeps the sheet up to date, with your Yes for every change.

The DM has a screen of their own: maps, tokens, fights, loot and notes. Each character plays by the 2014 or the
2024 free rules (SRD 5.1 and 5.2), whichever its sheet says.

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

## For developers (Godot 4.8)

New to the code, person or AI? Read [MUST_KNOW.md](MUST_KNOW.md) first: the rules that must never be broken,
how the dice and the table work, and the traps we've already fallen into. [AGENTS.md](AGENTS.md) says how to
send changes, or how to work on a copy of your own without git.

The code is GDScript. `core/` has the rules, the data work and the network, with no screens, and runs headless.
`ui/` builds every screen in code, so the one scene file is `main.tscn`. Three files run to 4,000-6,000 lines
(`core/table_net.gd`, `ui/sheet.gd`, `ui/map_view.gd`): search them and read them in parts. File comments cite
pictures (`mockups/shots/app/...`) and notes (`../docs/`) that the owner keeps on their own computer, not in this
copy (MUST_KNOW.md, section 13). The line counts below are from 2026-12-17.

### Where things are

Each file is named once, under what it is mostly for. Each line comes from the file's own first comment.

**Start**
- `main.gd`, `main.tscn`: the app's root: opens the last character's sheet, else the character list; a wide window gets the table view.

**Rules and the sheet**
- `core/engine.gd`: the rules engine (our format → computed sheet, every number with its parts). A port of `viewer/index.html` (#engine), which the owner keeps; it isn't in this copy.
- `core/edition.gd`: the rules a character plays by, 2014 or 2024; everything that differs between them asks here.
- `core/effects.gd`: "if this is on, then that changes": toggles like Rage, and passives that fire by themselves.
- `core/checks.gd`: skill checks from `data/checks.json`, rolled for a player from their sheet or a monster from its stat block.
- `core/maker.gd`: our own character creator, without a screen: a class and a species in, a whole character out (either year, any level).
- `core/steer.gd`: Help me pick: what a player would like to do, in their own words, to the classes that fit.
- `ui/make_quick.gd`: the quick character's pages (Add a character, Make a character).
- `core/level_up.gd`: levelling up by the character's own rules: the level, hit points, an ability score improvement or a feat.
- `core/multiclass.gd`: another class at a level-up, by both years' multiclassing rules: what it asks for and what its first level gives.
- `core/build_plan.gd`: a build, the plan a character follows level by level: what came in made usable, what's allowed and what's weak, the character made by it, and what's left of it.
- `core/invocations.gd`: the warlock's invocations and pact boons: what each asks for, and the spells, bonuses and uses it brings.
- `core/build_page.gd`: a build on somebody's page: the site's list, the part of the page the wizard needs, and its answer as a plan. Only the picks are taken, and none is shipped.
- `core/page_reader.gd`: fetches a page and asks the wizard about it, in a chat of its own with no tools, no character and nothing kept.
- `core/my_book.gd`, `core/my_pages.gd`, `core/book_page.gd`, `ui/my_book.gd`: Add from rulebooks. A race, background, subclass or feat the free rules don't have, read from a link the player gives or typed in, checked by them, and kept on their device only.
- `ui/make_build.gd`: Follow a build: find one (Tabletop Builds, any page's link, or your own), then the plan's page: what's allowed and weak, each level with its picks, and Start.
- `core/util.gd`: helpers (JS-like truthiness, number formatting, slug/title).
- `ui/sheet.gd` (6,077 lines): the table-first sheet: what a player uses every turn on the first screen, the rest in tabs; breakdowns, rest, theme picker, quick rolls.
- `ui/xp_bar.gd`, `ui/level_up.gd`: the XP bar under the class line; the XP window and the level-up steps.
- `ui/roster.gd`: the character list (a card each, in its own theme) and the "Add a character" sheet (link, file, sample).
- `ui/splash.gd`: the opening screen: the d20 and the app's name on a badge.
- `ui/tour.gd`: the intro tour on a first run ("I'm a player" or "I'm the DM").
- `ui/back_rule.gd`: the phone's Back in one place: it closes what's on top, and never the app at a table.

**Importing and saving characters**
- `core/import_ddb.gd`: D&D Beyond character JSON → our format ("dndv-character" v1). All D&D Beyond knowledge lives here. A port of `viewer/index.html` (#import-ddb).
- `core/ddb_fetch.gd`: import by link: a pasted link or id → D&D Beyond's character service → our format (public characters only).
- `core/import_pdf.gd`: D&D Beyond's character sheet PDF → our format, for a character whose page is private.
- `core/pdf_text.gd`: a PDF's words with their places, read inside the app (a phone has no `pdftotext`).
- `core/pdf_metrics.gd`: the standard PDF fonts' widths, made by `tools/gen_pdf_metrics.py` (don't edit by hand).
- `core/storage.gd`: one `<id>.dndv.json` per character in `user://characters`, atomic writes, `.bak` kept; a re-import keeps `display` (the art theme).
- `core/backup.gd`: a copy of each character and the DM's maps list in Documents/CharacterCompanion, which an uninstall leaves behind.
- `core/refresh.gd`: refresh from D&D Beyond: the new build, the play state kept, a list of what changed. Gear changed in the app is kept unless D&D Beyond changed the same thing since the last download (`ddbBase`).
- `core/portraits.gd`: one portrait per character, downloaded once from its link or chosen by the player; never bundled.
- `core/update.gd`: is there a newer build on GitHub? A banner on the character list, and Updates in Settings.
- `core/report.gd`, `ui/report_sheet.gd`: "Report a problem": a note, the device, the sheets and the log in one text file, sent to the host or saved.

**Play and gear**
- `core/play.gd` (1,622 lines): play-time changes: damage/heal/temp HP, death saves, uses of slots and resources, short and long rests; gear (equip, attune, charges, quantity, containers, own items, coins with change).
- `core/bonus.gd`: what a character can do with a bonus action, for the turn strip's list.
- `core/reactions.gd`: the reactions a character could take when hit.
- `core/heal_to.gd`: who a heal can go to (you, the other players, creatures on the map) and sending it there.
- `ui/hp_pad.gd`: the HP pad: Damage, Heal and Temp HP, by a number or dice.
- `ui/hurt_heal.gd`: the DM hurts or heals players for anything that isn't a monster's attack (a fall, a trap, a potion).
- `ui/heal_pick.gd`: "Who is it for?" for a healing spell.
- `ui/roll_pad.gd`: "Enter a real roll": one box for every roll a player makes with their own dice.
- `ui/death_saves.gd`: death saves on screen.
- `ui/light_pick.gd`: the player's Light button, from the gear they carry.
- `ui/wild_shape.gd`: Wild Shape: the beasts a druid may become.

**Fights**
- `core/fight.gd`: a fight's turn order: who's in it, initiative, whose turn, the round, conditions. Plain data; the host keeps it.
- `core/attack_mode.gd`: an attack roll's advantage or disadvantage from conditions and distance.
- `core/grapple.gd`: Grapple and Shove by each year's rules.
- `core/rewards.gd`: the DM's record after a fight: what was beaten, the XP, who gets what.
- `core/loot.gd`: the loot claim after a fight: what the creatures carried, random drops, claimed in turn.
- `ui/turn_ui.gd` (3,013 lines): the fight on screen: the turn tracker, the call for initiative, and on your turn the turn strip.
- `ui/fight_pick.gd`: "Fight! Where is it?": the DM picks the room before rolling initiative.
- `ui/fight_chips.gd`: the party split: more than one fight on the map, a button for each.
- `ui/hit_card.gd`: the cards a fight brings up: you were hit, you could react, the DM resolves a reaction.
- `ui/opp_card.gd`: an opportunity attack: the drag stops and asks.
- `ui/target_pick.gd`: "Who are you attacking?" for a player.
- `ui/combat_log.gd`: the combat history drawer; everyone sees it, only the DM has Undo.
- `ui/walk_bar.gd`: turns outside a fight (free play).
- `ui/save_call.gd`, `ui/save_ask.gd`: the DM calls for a saving throw; the player's side of it.
- `core/check_call.gd`, `ui/check_ask.gd`, `ui/check_card.gd`: the DM asks for an ability check from the same
  window; the player's card, and the DM's with everyone's rolls and the group's result.
- `core/metamagic.gd`, `ui/empower.gd`: a sorcerer's Metamagic, picked in the opened spell; Empowered's dice after the
  damage roll.
- `ui/rewards_log.gd`, `ui/reward_card.gd`, `ui/loot_strip.gd`: the DM's Rewards drawer; a player's "Spoils of the fight" card; the loot claim's strip.

**Spells and effects**
- `core/area.gd`: area spells: the shape and size from the spell on the sheet, or from what the spell says.
- `core/in_app.gd`: what the app does when a spell is used, beyond its roll (move, buff, steed...), from `data/in_app.json`.
- `core/spell_list.gd`: adding spells: each class's own list, the wizard's spellbook, the room left.
- `core/srd_spells.gd`: the free rules' spells fill in a character's spells that came without their text.
- `core/steed.gd`: Find Steed: the steed's token beside you, to ride or send in.
- `ui/area_place.gd`: placing an area spell on the map; who's inside lights up.
- `ui/spell_add.gd`: "Add a spell" on the Spells tab.
- `ui/fx/spell_fx.gd`, `ui/fx/attack_fx.gd`: which look a spell gets on the map, its colours and length; weapons, bolts and a smite's burst drawn in code.
- `ui/fx/map_shade.gd`: the dark over a map's picture: fog of war and light.
- `ui/fx/*.gdshader`: 30 shaders (27 spell looks, the ring on a token, fog, light) and `fx_common.gdshaderinc`; the list is in `ui/fx/EFFECTS.md`.

**Items**
- `core/srd_items.gd`: SRD 5.1 and 5.2 weapons, armour and gear for the Gear tab's "Add an item" suggestions (the magic items are in `data/srd_magic_items.json`).
- `core/item_look.gd`: how an item shows in the Gear tab: its picture (`art/items`), a line of what it is, tags of what it does.
- `core/item_rules.gd`: what the free rules' items do in play, by the rules year.
- `core/item_play.gd`: magic items you switch on, and potions that last.
- `core/item_spells.gd` (1,155 lines): spells cast from wands, staffs, rings and scrolls.
- `core/gear_use.gd`: adventuring gear that does something in a fight without being a weapon ("Use an object"), and what Gear's Use one takes in a fight, by each item's own words (`turn_of`).

**The table and the network**
- `core/table_net.gd` (6,124 lines): play together in the room: one device hosts a table on the Wi-Fi, the others find it and join. The host is the authority. No internet, no accounts.
- `core/play_history.gd`: the play history saved as it happens: one file a session, one JSON event a line.
- `core/hurt.gd`: how hurt somebody looks (Bloodied, Barely standing), and how hard a hit was for their size.
- `ui/moments.gd`: a heart on a moment, with a few words; `ui/nights.gd`: the saved nights, and Send to your own computer.
- `core/sfx.gd`: sounds at the table (a natural 20 or 1, your turn, swings, hits, spells).
- `core/buzz.gd`: the phone's buzz: your turn, you're next, you got hit, roll a save.
- `ui/table.gd`: the table view for tablets in landscape and wide windows: a big area, and the sheet in a panel (floating, docked left or right, or folded to a rail).
- `ui/table_banner.gd`: what happened at the table, over every screen (the host went quiet).
- `ui/table_button.gd`: the Join / Map button on the sheet of a phone held upright.
- `ui/table_map.gd`: the table's map on a phone held upright, full screen over the sheet.
- `ui/map_still.gd`: that map as a still picture, with every token and its name; pinch to zoom.
- `ui/name_tags.gd`: where names go over a crowd of tokens.
- `ui/table_call.gd`: the table finds the player: the "Join as …?" card, the gold bar, and the cover over the map until the table's own map has come.
- `ui/table_panel.gd`: the lists: the tables on this Wi-Fi to join, and who asks to come in.
- `ui/familiars.gd`, `ui/familiar_note.gd`, `ui/note_write.gd`: notes passed at the table, carried by a familiar (raven, owl, bat, cat, rat, frog).
- `ui/notes_log.gd`: the DM's list of the notes passed, under the handouts.
- `core/handouts.gd`, `ui/handout_list.gd`, `ui/handout_edit.gd`, `ui/handout_view.gd`: handouts: a letter or a picture the DM makes ready and shows to everyone or one player; they stay on the player's Notes tab.

**The DM's map and tools**
- `ui/map_view.gd` (5,718 lines): the battle map: a saved map with tokens that snap to its squares, pan and zoom, and the DM's bar.
- `ui/map_photo.gd`, `core/map_photo.gd`: a battle map from a photo: straighten it by its four edges, fit the grid, save.
- `core/walls.gd` (1,931 lines): walls, doors and windows on a map, with the rooms, light and fog they make.
- `core/map_prep.gd`: the DM's lists for a map (roster, encounters, loot tables, NPCs, notes), never sent to the players.
- `core/monsters.gd`: the SRD creatures' stat blocks, each year's own.
- `core/monster_names.gd`: a name for each monster the DM places ("Kenny (Bandit)").
- `core/token_copy.gd`: copies of a token at full hit points.
- `ui/dm_home.gd`: the DM's screen, from "Run the game (DM)": host a table, or join one, as the DM.
- `ui/dm_card.gd` (2,096 lines): the DM's card for a monster token: hit points, stats, attacks with Roll.
- `ui/dm_dock.gd`: the DM's column: the turn order and the card down one side of the map.
- `ui/dm_rail.gd`: the DM's rail: the bar's buttons for this part of the night (Prep, Play, a fight).
- `ui/dm_strip.gd` (1,388 lines): the DM's tools in a thin strip over the map (walls, doors, windows, light).
- `ui/door_card.gd`: a door's card: open, shut, lock, pick the lock.
- `ui/enc_place.gd`: the DM's encounters on a map, each in an area of its own.
- `ui/loot_page.gd`, `ui/npc_page.gd`: the DM's loot tables and NPCs for a map.
- `ui/map_menu.gd`: hold or right-click a token or a square for a short list.
- `ui/map_notes.gd`: the DM's notes on the map, never shown to the players.
- `ui/press_watch.gd`: hears every press in the window, for floating things that shut when the DM goes elsewhere.

**The wizard (the AI helper)**
- `core/agent_desk.gd`: the chat per character and the changes it asks for: worked out on a copy, shown with "Should I make that change for you?", applied only on the player's Yes.
- `core/agent_tools.gd` (1,006 lines): the agent's tools (sheet, details, roll, check, notes, srd_items, propose_change, change_status, rules_lookup, web_search, web_fetch and more; the DM's agent has its own set) and its instructions.
- `core/agent_prefs.gd`: which agent answers (Claude Code, another ACP agent, an API key, or through my computer); the key stored encrypted.
- `core/agent_link.gd`: picks the link for that kind.
- `core/acp_link.gd`: on a computer, starts Claude Code's ACP adapter (`claude-agent-acp`, Node.js), or another ACP agent's command, with no built-in tools (no files, commands or web), only the app's tools; stops it after 15 idle minutes.
- `core/api_link.gd`: an API key (Anthropic or an OpenAI-compatible service); the app runs the tool loop itself, so it works on phones.
- `core/plasma_link.gd` (985 lines): "Through my computer": the app as a Plasma LLM companion device over Tailscale.
- `core/mcp_http.gd`: a tiny MCP server on 127.0.0.1 with a random token, serving those tools to the agent the app starts.
- `core/agent_memory.gd`: what the agent keeps per character, in the character's own folder (its name, the chat to resume).
- `core/agent_journal.gd`: the journal and fresh start: a long chat is boiled down to a journal entry between answers.
- `core/agent_voice.gd`: reads the agent's answers aloud, with the device's own text-to-speech.
- `core/free_keys.gd`, `core/free_login.gd`: the free ways to a wizard: a Google Gemini key, or OpenRouter's free models with a log-in in the browser.
- `core/web.gd`, `core/web_get.gd`: DuckDuckGo results, web pages as Markdown, the free rules (SRD 5.1/5.2) through Open5e; and fetching them.
- `core/fill_in.gd`: the wizard fills in a feature, feat or spell the free rules don't have, in a form the app can read.
- `ui/ask_chat.gd`: the Ask chat: the header, the messages, the box to type in.
- `ui/agent_setup.gd`: the agent settings sheet (the gear on the character list).
- `ui/free_wizard.gd`: the screens for the free ways (Gemini, OpenRouter).
- `ui/fill_card.gd`: a wizard's fill-in shown as a card.
- `ui/dm_ask.gd`: the DM's wizard: its chat as a drawer from the right edge, its hat floating on the map.
- `ui/markdown.gd`: the agent's Markdown in the chat.

**UI kit and themes**
- `ui/kit.gd`: building blocks (panels, labels, pips, bars, icons, taps), all built in code. `K.S` is 1 in the app, 2 for pictures.
- `ui/panel.gdshader`: the one panel shader (fill, grain, bevel, border, stitch, highlight).
- `ui/themes.gd`: the art themes, chosen per character: ten (obsidian, walnut, hearthstone, journal, vellum, amethyst, lilac, dragonscale, arcanist, inkmaps), and the DM's own.
- `ui/icons.gd`: made by `tools/make_icons.py` from `fonts/AppIcons.txt` (don't edit by hand).

**Data**
- `data/checks.json`: the skill checks (`core/checks.gd`).
- `data/in_app.json`: what the app does when a spell is used (`core/in_app.gd`).
- `data/loot_drops.json`: the random drops for the loot claim.
- `data/srd_spells.json`, `srd_magic_items.json`, `srd_classes.json`, `srd_origins.json`, `srd_monsters.json`, `srd_monsters_2024.json`: the free rules (SRD 5.1 and 5.2), built by the scripts in `tools/`.
- `art/`: the pictures (`monsters/`, `items/`, `familiars/`, `wizard.png`); how they were made is in `docs/token-art/` and `docs/item-art/`. `docs/3d-view.md` is the brief for a 3D view of the map.
- `docs/srd-reading.md`: the SRD read front to back beside the code, section by section; `docs/srd-rulings.md`: the owner's choices where a rule can be read two ways.
- `fonts/`: SIL OFL fonts (Google Fonts, Noto Sans Runic) and the icon font. `sounds/`: the sound effects.
- `samples/sample.dndv.json`: the owner's sample character, on their computer only: it is never in the repo, so a public build has no "Try the sample".

**Tools** (`tools/`, not in the builds)
- `srd_origins.py`: builds `data/srd_origins.json` (species, backgrounds and each class's start, for `core/maker.gd`) from the free rules' own text, and stops at anything that doesn't match it (`--check`).
- `srd_spells.py`, `srd_magic_items.py`, `srd_monsters.py`, `srd_classes.py`: build the `data/srd_*.json` files from the free rules (they fetch from the internet).
- `gen_pdf_metrics.py`, `make_icons.py`: write `core/pdf_metrics.gd`, and the icon font with `ui/icons.gd`.
- `pdf_to_dndv.gd`: a D&D Beyond sheet PDF → a character file the app opens (needs `pdftotext`).
- `dm_host.gd`: the real app opened as the DM, hosting a table with no hands on it.
- `table_bot.gd`: a copy of the app with no window that sits at a real table as one more device, driven through a file.

### Tests

Run from the folder that holds `project.godot`. You need `godot` (4.8) on the PATH, and bash (Git Bash or WSL on Windows). In a fresh copy, run `godot --headless --path . --import` once first, so the fonts and pictures are imported.

- `tests/all.sh`: every headless check at once, a few side by side (your threads minus two), one line each; a failed check prints its errors. It exits 0 only if every check that ran passed. It calls `godot` from the PATH (there is no `GODOT` variable). Each check gets its own home folder, settings and, for the table checks, its own ports, so none touches your real characters or a real table.
- One check, or a few: `tests/all.sh dice hit` runs the checks whose names contain one of the words. The names are the `CMD[...]` lines at the top of the script.
- Your own test character: `CC_SAMPLE=<file> tests/all.sh`. The file is the app's own `<id>.dndv.json` (import the character, then take it from the characters folder) or D&D Beyond's JSON download. The owner's character and D&D Beyond's PDFs aren't public: 9 of the 78 checks (2026-12-17) say "skip" with the reason, and 14 more need a character of any kind, so without `CC_SAMPLE` 55 run.
- `tests/run_tests.gd` (`unit` in `all.sh`): the importer and the rules engine against D&D Beyond's own PDF numbers, plus links, storage, play, gear and the agent's Yes/No changes.
- Not in `all.sh`: the renders, the `*_live.gd` checks and the relay checks.
  - `tests/render_*.gd` (35 of them) make pictures of screens and need a window, not `--headless` (on a locked laptop, an offscreen X server). Each file's first lines say how to run it and what its arguments are (they write `--path app`: from the project folder use `--path .`), for example `godot --path . -s res://tests/render_shots.gd -- obsidian walnut:Spells`.
  - `tests/*_live.gd` use the internet or a real agent account; run them only on purpose.
  - `tests/relay_check.gd`, `tests/relay_tools_check.gd` need a Plasma LLM test window, never the live one.

Licences: this work includes material taken from the System Reference Document 5.1 ("SRD 5.1") and 5.2 ("SRD 5.2") by Wizards of the Coast LLC, available at https://dnd.wizards.com/resources/systems-reference-document. The SRD 5.1 and 5.2 are licensed under the Creative Commons Attribution 4.0 International License, https://creativecommons.org/licenses/by/4.0/legalcode. The fonts (SIL Open Font License 1.1), the icons (Apache 2.0) and the rest: see CREDITS.md.
