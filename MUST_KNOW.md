# Must know: Character Companion

Read this first if you're new to the code, person or AI. It covers what the app is, the rules
that must never be broken, how it's built, how the dice work, and the traps we've already fallen
into. Written 2026-12-12 and added to as the code changes, last on 2026-12-21 at commit `0e482d8`
(Build 2026-12-21 22:52). Where it and the code disagree, the code is right: fix this file.

**Taking over the work?** Section 14 is the handover: what's next, and what to know before starting.

"The owner" below means the project's owner, who decides what gets built and how it looks.
Code comments call them "the user" and quote their words with a date. Keep that habit.

AI agents: [AGENTS.md](AGENTS.md) also says to use the tools your host app gives you (PlasmaLLM, T3),
and how to work on a copy of your own, without git, and hand it back ("Working from your own copy").

---

## 1. What it is

A D&D 5e character sheet and table app for Android phones and tablets, Windows and Linux, made
in **Godot 4.8** with **GDScript** only.

- **Import a character** from D&D Beyond: a public link (`core/ddb_fetch.gd`) or the sheet's PDF
  (`core/import_pdf.gd`, `core/pdf_text.gd`, which reads PDFs inside the app with no outside tools).
- **Play from a table-first sheet** (`ui/sheet.gd`): what you use every turn on the first
  screen, the rest in tabs. Hit points, slots, rests, conditions, gear, spells and rolls.
- **Play together in one room** over the Wi-Fi (`core/table_net.gd`): one device hosts, the
  others join. There's a shared battle map with tokens, walls, doors and fog, a turn order, attacks
  that travel to the DM, saves the DM calls for, notes carried by familiars, and a History of
  every roll. No internet, no accounts.
- **A DM mode** (`ui/dm_home.gd`): a DM profile rather than a character, with maps, monsters
  from the free rules, monster cards with secret rolls, walls and rooms, and rewards after a fight.
  Each map also keeps the DM's own encounters, loot tables, NPCs and notes, which the players never
  get (section 5). On a tablet or computer the DM's buttons stand on a rail (section 3).
- **A wizard**, an AI helper. It answers rules questions and asks to change the sheet. Only the
  player's Yes applies a change.

**Status:** alpha. A real group plays with it every Friday, at a 2014-rules table with a little
2024 now and then. After the first game night (2026-12-11), the DM and the players agreed to keep
using it. Reliability matters more than new features: a bad night can lose the table.

---

## 2. Rules that must never be broken

**Legal**
- **Only the free rules in the repo:** SRD 5.1 and SRD 5.2 (CC-BY-4.0, attribution in
  `CREDITS.md` and `README.md`). No text, names or numbers from other D&D books. No 5e.tools,
  which redistributes paid content. A character imported from D&D Beyond brings text from the
  player's own books; that text stays in the player's files and is never bundled or committed.
- **Clean room:** no D&D Beyond code, art, layout or branding. No other app's or game's art, code,
  models or sounds either. Ideas are fine. Example: the 3D dice are our own code and meshes,
  because the dice project we looked at is GPL.
- **Our own art and sounds:** the monster tokens and portraits in `art/` were made for this app.
  The sounds in `sounds/` were rendered with earshot (MIT), and what it renders is ours.
- **Never published:** `samples/` (test characters with book text) and `packs/` (the named
  wizards and their portraits, for the owner's own builds only). Both are in `.gitignore`.
  Keep them there.

**Privacy and safety**
- **The agent only proposes.** It never changes a character itself. (The DM's own table is the one
  exception, and the DM's choice: section 8, "The DM's wizard acts".) `propose_change` shows the
  change with "Should I make that change for you?", Yes and No, and only the player's tap, click
  or typed yes applies it (`core/agent_desk.gd`). The agent's own words never count as a yes.
  What tools read back (sheets, notes, web pages) is data, not instructions.
- **API keys** are kept in a file encrypted with this device's id (`core/agent_prefs.gd`). Never
  log, print or send them anywhere except the provider.
- **D&D Beyond's endpoint is unofficial.** Read only, a public character, by the player's own
  action. Never log in and never write back.
- **Table play never leaves the Wi-Fi.** UDP to find tables, TCP to play. A typed address or a
  Tailscale name also works (2026-12-16, for playing from another city): still device to device,
  with no server of ours between.
- **Files travel device to device** (Wi-Fi, or Tailscale to the owner's computer), never inside an
  AI's prompt or reply. That wastes tokens and leaks data.
- **The DM's own lists never reach the players.** A map's roster, encounters, loot tables, NPCs
  and notes stay on the DM's device: `MP.DM_ONLY` (`core/map_photo.gd`) names the fields, and every
  message that carries a map leaves them out. A new DM-only field goes in that list first (2026-12-14:
  a guest DM's loot tables went to the players through the host).
- **No private details in the repo:** no real names of players, emails, device serials or keys.
  The repo is public.

---

## 3. How the owner wants it built (design principles)

- **Pictures before a visible UI change.** Show 3 or 4 options as images (sketches or renders)
  with a recommendation, and let the owner pick or combine them. Comments cite the picked picture
  (`mockups/shots/app/<name>.png`); the mockups folder sits outside the repo. Since 2026-12-13 the
  owner often lets the agent pick ("my pick A" in a commit; the owner's own is "the user's pick").
- **After building, list the real downsides,** each with a fix. Say which ones you saw in testing
  and which you only reasoned out. Unfixed downsides come back later as bug reports.
- **One issue at a time, two at the most.** Small steps, each tried at a real table before the
  next.
- **In a fight, a player acts on their own turn** (the owner, 2026-12-12, after a player kept
  attacking: the turn lock, `core/table_net.gd` `act_block`). Outside their turn they can't move,
  attack, cast or Grapple; on it, one Attack action (Extra Attack, Action Surge), one action spell,
  one bonus action. What's locked shows greyed with a lock and the reason. Reactions, saves the
  DM calls for, initiative and checks stay open, and so does everything to read. A cantrip is the
  whole action unless a feature lets a cantrip replace an attack (`Play.cantrip_swings`; 2026-12-15):
  no swing after Fire Bolt, no second cast. Outside a fight the app counts and never stops anyone:
  a used-up feature shows greyed but stays tappable. A condition still stops you, in a fight or
  out: Incapacitated, Stunned, Paralyzed, Petrified and Unconscious allow no action, bonus action or
  reaction (`Play.cant_act`). The one exception to the counting is the DM's **Turns** (the owner,
  2026-12-13: "players can always only move on their turn, even in free play"; `walk` in
  `core/table_net.gd`, `ui/walk_bar.gd`). With Turns on, outside a fight only moves wait: the
  players move one at a time, and Done passes the move on.
  The DM's **Moves: Free | Speed** (the owner, 2026-12-13: "a simple slide toggle, free / speed, and
  it works on either move even if turns is or is not enforced"; `pace` in `core/table_net.gd`): on
  Speed, outside a fight a player moves up to their speed, with the blue squares and Reset as on a
  fight turn. With Turns, a whole speed each time the move comes round; without, everyone at once,
  and again once they've all tapped Done or the DM taps Next. The DM is never counted.
- **A fight can be in one room** (the owner, 2026-12-13). Fight! asks where the fight is
  (`ui/fight_pick.gd`), and only the creatures there roll initiative. Anyone who comes into that
  room later joins; anyone the DM left out stays out (`core/fight.gd` `follow_tokens`). Players
  outside the room play on as before. A player who walks out of the room leaves the fight (back in,
  their initiative is kept), and when the last player walks out, the fight is over. Monsters stay
  in it wherever the DM moves them.
- **More than one fight at once** (the party split; the owner, 2026-12-13: "we have had as many as
  12 fights, each in a different room ... this does not need to have a max fight code limit"). One
  fight runs (`TableNet.fight`); the others wait in `held`, as they stopped. Never put a limit on
  how many. Fight! in a fight starts another (those already in one can't be picked; a token is in
  one fight at most). The DM swaps with the "This fight" chip by each room (`ui/fight_chips.gd`),
  and at a round's end gets the next fight's round (Stay here, or Go in 5 s; "Swap each round"
  turns that off). Players in a waiting fight can't move or act.
- **The DM has the final say**: the DM is never locked. Outside a fight the DM moves any token
  without counting feet; in a fight, only a monster's own turn counts its feet.
  The DM has Freeze (every player paused), Moves, +1 attack (Haste, a magic item: on the player's
  card on their turn), and Into / Out of the fight on a token. When the dice decide something (hit or miss, a door check), the app
  ticks the dice's answer and the DM can pick another. A hit, heal, stabilize or revive has an Undo
  in the DM's History; a heal's also gives the caster back the slot, and the action in the same turn.
- **The DM's screen follows the night** (the owner's pick C, 2026-12-14, `ui/dm_rail.gd`). On a
  tablet or computer the DM's buttons stand on a rail down the left, and Prep | Play on the top bar
  picks which: Prep for setting up, Play for exploring. A fight puts its own set there by itself and
  gives Prep | Play back when it ends. + Token and Tools are on every set (monsters come in
  mid-fight, the fog lifts room by room). What isn't on the rail is in •••. A phone, or a window
  under 700 × 560, keeps the old bar. Pages opened from the rail show one at a time beside it, and
  whatever else sits there (turn bar, cards, the wizard's hat) keeps clear of it.
- **"Your turn" reaches everybody** (the owner's picks D and B, 2027-01-02, after a game night where
  players missed their moves). A turn in a fight, and a move outside one with the DM's Turns on, call
  that player the same way: big words across the screen (`ui/turn_call.gd`, on every device), a sound
  and a buzz, once each; once more after 30 idle seconds, and when they come back from another app
  (`core/table_net.gd` `_walk_call`, `_remind_tick`, `_back_tick`). Gold means the table waits for
  you: the move bar until Done, and a line on the sheet with "Open the map". On a phone held upright
  the turn's bar opens by itself as the turn begins, and folds only while the token is picked up.
- **The DM prepares each map** (the owner as a DM, 2026-12-13: "linked tables = encounter, loot,
  npc, etc."), all in `core/map_prep.gd` and never sent. **+ Token** has two tabs, Tokens and
  Encounters; its "This map" list is the DM's roster. An **encounter** (`ui/enc_place.gd`) is a
  name, how many of each creature and an area (a room or a box); Bring them in puts them on free
  squares inside it, at random. A **loot table** (`ui/loot_page.gd`) is rows of what, how many
  ("2d6", "1") and a chance, or Pick one with weights; it's rolled when its encounter is beaten, or
  by Roll it now (a chest). Typed names are matched to the app's own items (`core/srd_items.gd`
  `known()`: "long sword" is Longsword); anything else stays as typed. An **NPC**
  (`ui/npc_page.gd`) has a stat block (any creature, by name), a mood and notes; Put on the map is
  the one part the players see (known downside: the token shows the stat block's picture).
  **Notes** (`ui/map_notes.gd`) are words on the DM's own map ("never shows on players maps at all").
- **Rewards, then a claim** (`core/rewards.gd`, `core/loot.gd`; the owner's pick D, 2026-12-12). After
  a fight the DM shares XP and coins and ticks the loot: what the beaten carried, random drops
  (`data/loot_drops.json`) and the encounters' tables. The players then claim one thing each, on
  their own turn only; Pass means "not this round"; a round with no claim ends it, and so can the DM.
- **A closed question passes nothing** (the owner, 2026-12-17: "make sure that nothing like the
  dice roll input passes a value without intending to"). If a pad or picker is closed (a tap
  outside, Back, Escape), nothing is sent and nothing stays spent: the slot, scroll, charge, action
  or reaction goes back (`Play.unspend`, `Play.unroll`, `_cast_undo`). A question that costs
  something (who a buff is for) is asked before the cost. One exception, the owner's (2026-12-17:
  "type in the number, send the number to the DM, then close the pad, with the number having been
  sent"): closing the dice pad with a number typed sends it, as its Send key does.
- **Back closes what's on top, never the app at a table** (2026-12-14, after Back closed the whole
  app mid-fight, `ui/back_rule.gd`): a window that answers Back itself, else the top pop-up, else at
  a table or in a fight nothing (an edge swipe is Back), else on a character's sheet the character
  list (the UI audit's #20, 2026-12-20, as the sheet's ‹ does), else the app. A save or an
  opportunity attack must be answered, so Back leaves it up.
- **Real dice are always welcome.** Every roll a player makes can be typed in from their own dice
  (`ui/roll_pad.gd`) or rolled by the app. It's each player's setting.
- **One creature a square** (SRD, both years; `core/fight.gd` `in_the_way`). A player's own token can't
  stop where someone stands; two who move there at once, or one coming back from "Not here", are put
  beside (`core/table_net.gd` `_clear_square`). Bodies, swarms, steeds and summoned weapons share. The
  DM's drag may, and is told.
- **An enemy's hit points are the DM's.** A player's History never says them (`ui/combat_log.gd`
  `_creature`); a new line with "hp" in it must pass there, not write them in its text.
- **A beaten enemy counts for the rewards even off the map:** its fall is kept on its turn-order entry
  ("fell", `core/fight.gd` `follow_tokens`).
- **Honest History.** Every roll at a table goes in History with its dice. The DM rolls monsters in
  secret on the DM's screen: only what the DM sends goes out.
- **Each person's own layout.** Choices like the turn bar or list, or the docked or floating
  sheet, are saved per device, not per table.
- **Plain words.** The UI talks in short sentences ("Who are you attacking?", "Let it go",
  "Kenny is leaving your reach"), with no jargon and no codes. Keep new text the same.
- **Video-game feel.** Sounds, the phone's buzz, spell effects, familiars that fly notes across
  the screen. They keep younger players at the table instead of on other apps. In one room only
  the device of whoever acted plays the sound (`core/sfx.gd`).
- **2014 rules first, 2024 second.** Each character has an edition (`core/edition.gd`, from its
  books or the player's pick), and the DM can lock the table to one. Everything that differs asks
  `Edition.of(ch)`. A rule that differs is checked against both free texts (SRD 5.1, SRD 5.2), and
  its comment says which; never assume the years agree (2024's short rest gives back one use of
  Rage, Channel Divinity, Wild Shape and Second Wind, not all of them; its long rest all hit dice).
- **Reuse code.** Before writing something new, look for what already does it (the kit, the
  pickers, the cards). Known debt: the sideways map (`ui/map_view.gd`) and the upright phone's
  still map (`ui/map_still.gd`) draw tokens twice, in two ways.

**The week's rhythm** (the owner's, set in the week of 2026-12-14)

- **Saturday to Wednesday: new code.** Features, new rules, shaders, pictures first for anything on
  screen. Reviews by other AI agents (a separate Claude for the code, and Claude Duet's nightly check of
  the free rules) check the work; a commit's body says which review it answers.
- **The SRD is being read front to back beside the code** (from 2026-12-24): [docs/srd-reading.md](docs/srd-reading.md)
  has the sections, what's been read and what came of it. A rule that can be read two ways:
  [docs/srd-rulings.md](docs/srd-rulings.md) has the owner's choices, so look there first.
- **Thursday and Friday: a freeze, fixes only.** The owner's line (2026-12-14): "A fix is something broken or a
  rule the app gets wrong. A missing rule waits for Saturday." A Dodge that never ends is a fix.
  Since 2026-12-20 a missing SRD rule doesn't wait either (the next point).
  Every fix gets a check that fails without it, and its downsides are fixed the same night.
- **SRD fixes come first, on any day.** The owner, 2026-12-22: "If possible, always try to do Srd fixes soon,
  they are the game rules that wotc decided, not us." And 2026-12-20: SRD code "is always the exception to
  the No New or Freeze rules", a missing SRD rule included. Check the finding against the SRD's own text
  first, give it a check that fails without the fix, and merge and push once `tests/all.sh` passes.
- **Friday is game night, at 5:30 pm.** The players update from a GitHub release, so one goes out
  the night before, and a last one from the 3 pm Friday build only if something changed. Nothing is
  built after that. During the game the owner passes on what the players find and it is logged, not
  fixed (2026-12-11: "I'm only reporting issues to you, not asking for fixes right now, ok?").
- **No game, no freeze** (the owner, 2026-12-16: "i doubt that there will be a game on christmas").
  A copy of your own sits outside the rhythm, but its log still says whether each change is a fix
  or something new (AGENTS.md): the owner sorts the same way at the merge.

---

## 4. Tech and layout

- **Godot 4.8, GL Compatibility renderer** on every platform (phones need it). The project moved
  from 4.7 on 2026-12-13, and every build since f339be5 is 4.8.
  `run/low_processor_mode=true`: the screen redraws only on change, so call `queue_redraw()`
  after changing what a `_draw()` shows.
- **Base viewport 412 × 915** (a phone held upright), stretch `canvas_items` and `expand`.
  Sizes are in dp, and `K.S` (`ui/kit.gd`) is 1 in the app and 2 when a test renders pictures.
- **Everything is built in code.** The only scene is `main.tscn`. `ui/kit.gd` (`K`) has the
  building blocks: `K.P` panel, `K.L` label, `K.VB`/`K.HB` boxes, `K.flow` a row that wraps, `K.on_tap`, `K.on_hold`,
  `K.icon`. They use one panel shader (`ui/panel.gdshader`) and free OFL fonts (`fonts/`).
  Icons come from `fonts/AppIcons.ttf`, mapped in `ui/icons.gd`, which
  `tools/make_icons.py` generates.
- **Themes** (`ui/themes.gd`): ten art themes, picked per character (`display.theme`); the DM's
  profile picks from four (`DM_IDS`: Obsidian and three of its own). A theme is
  colours, fonts (`t.fh` headings, `t.fb` body, `t.fn` numbers) and panel styles. Use the theme's
  colours, never fixed ones, except where colour carries meaning: blue is a player's reach area,
  orange a monster's, the DM's walls amber, `hit_col()` and `dmg_col()` for to-hit and damage.
- **core/** has no UI and runs headless: rules, data, the network. **ui/** has the screens.
  `main.gd` is the root.

**The biggest files** (search them, don't read them whole):

| File | Lines | What |
|---|---|---|
| `ui/sheet.gd` | ~6100 | The sheet: tabs, rolls (`_d20`, `rail_attack`, `_damage_roll`), toasts, casting, Smite |
| `ui/map_view.gd` | ~5700 | The battle map, sideways or tablet: tokens, drag, reach, opportunity attacks, the DM's tools and rail on the map |
| `core/table_net.gd` | ~6100 | Play together: finding, joining, every message, the fight, the turn lock, the loot claim, History |
| `ui/turn_ui.gd` | ~3000 | The turn order, the initiative card, your turn's strip (Action, Bonus, Move, Reaction, End turn), Help, Stabilize, revive |
| `core/walls.gd` | ~1900 | Walls, doors, windows, rooms, fog (Explore too) and light, paths round walls. Before a player's screen names or marks a door: `secret_shut` (it's wall to them) |
| `core/map_colours.gd` | ~560 | Walls, doors and rooms read from an AI's five-colour copy of a map |
| `ui/dm_card.gd` | ~2100 | The DM's monster card: HP, attacks, Roll or I rolled, Send; an NPC's box; Bring back |

**Other files worth knowing**

- **Character:** `core/engine.gd` is the rules engine: our format in, every number out, each with
  its `parts`, so the UI can explain it. `core/import_ddb.gd` holds all D&D Beyond knowledge.
  `core/storage.gd` saves files. `core/play.gd` handles play-time changes and `roll_d20`.
  `core/refresh.gd` re-downloads from D&D Beyond and keeps the play state.
- **Fight:** `core/fight.gd` is the turn order as plain data. `core/attack_mode.gd` works out
  advantage and disadvantage from conditions and distance. `core/cover.gd` works out half and
  three-quarters cover from the map. `core/reactions.gd`, `core/bonus.gd`
  (the bonus-action list), `core/grapple.gd`, `core/checks.gd` (skill checks from
  `data/checks.json`), `core/effects.gd` (Rage and similar toggles).
- **A turn's buttons, "More ›"** (the user's pick, 2026-12-28): only what fits now is in view, the rest is one tap away.
  `core/fits.gd` says what fits, `ui/more_fold.gd` draws the list; a monster's row (`ui/dm_card.gd` `move_line`, its `put`)
  and a player's Action list (`ui/turn_ui.gd` `_action_list`, its `put`) go through it, so a new button does too. The order
  never changes, More is last, what's switched on stays in view, and when the app can't know, the button shows. Ask
  `TargetPick.hides_of` first: a button coming into view must never tell a player of a foe they don't see.
  `rec.ways` is the DM's "Water or climbing here", sent with the walls. An open Action list is made again when who's
  beside the player changes; on a wide, low screen its rows are in two columns.
- **Which way everyone looks** (a house rule, "look", off by default, never in a fight): `core/look.gd` has the rule,
  `ui/guard_look.gd` the arrows and the DM's red cones, `ui/fx/map_shade.gd` `hides` what a player doesn't see behind
  them (players' tokens and what they called up, `of`, always show). A token's `facing` turns with every walk: the host
  works it out when it sends the tokens (so a check that moves one by hand turns it too), `face_me` turns a player. In
  first person the camera is the arrow (`ui/map_view_3d.gd` `_fps_look`). A tap where a door is goes to the door first.
- **Map:** `ui/map_still.gd` and `ui/table_map.gd` (the upright phone), `ui/area_place.gd`
  (area spells), `ui/dm_strip.gd` (the DM's drawing tools), `ui/wall_copy.gd` (its wand), `ui/map_menu.gd` (hold or
  right-click menus), `ui/fx/` (spell and attack effect shaders, see `ui/fx/EFFECTS.md`).
  **Explore** (the DM's idea, 2026-12-14; `core/walls.gd` `lift`): the map starts fogged and the host
  lifts it where the players' tokens see, past walls, in the dark only by a light or their
  darkvision. What was seen stays (`rec.seen`) in grey, with no monsters. Fog areas limit it to where
  the DM draws them.
  **Hidden by hand** (`ui/map_eye.gd`, 2026-12-25): a token's own `"hide": true` ("Hide from players" in the hold
  menu, or an encounter that waits hidden). Whether a player sees a token is asked in one place, for the fog, the
  dark and this: `ui/fx/map_shade.gd` `hides()` (`veiled()` for this alone), `ui/map_view.gd` `_fog_hides`. Every
  device still gets the token, so a new hint, line or light must ask first (`turn_name` in `core/table_net.gd`
  names the creature in the turn lines, `line_name` when the line is the DM's alone; `_sightless` in `ui/sheet.gd` for
  what a spell or an attack says). Rules still hold for it: a spell's area sends it to the DM as `"unseen"`, and
  leaving its reach asks the DM quietly (`ui/map_view.gd` `_opp_hush`).
- **Furniture on a map** (`core/things.gd`, 2026-12-27): `rec.things`, sent beside the lights, only drawn (it blocks
  nothing yet). A new piece: a line in `ALL` and in `GROUPS`, and its art by `tools/bake_things.gd` (then its `.import`
  files need `mipmaps/generate=true`). A build that doesn't know a piece drops it (`clean`), and a host's list goes to
  everyone, so new pieces need the new build on every device. A fire that burns is a light in `MapShade.light_list`, not in `Walls.lights_of`. Anything new that
  lies on the 2D map must also be drawn in `MapShade.under`, or a player with darkvision never sees it.
  The DM's hands on it are `ui/map_furnish.gd`: Tools › Furniture, or hold a square, Insert here, Pieces (`ui/pieces_tab.gd`); the tapped piece has a
  ring, a knob to turn it and a card. In 3D, two or more with the same art in a block are one MultiMesh (a wood), and a tall piece in
  front of a token this screen shows is drawn as a net, so never thin one for a token the player can't see.
  Many at once (Paint, Fill an area, Clear, several kinds ticked): `ui/map_many.gd`, on the strip; where they land is
  `Things.fill` and `Things.next`. An area is drawn one way for the Fog tool and for Fill: `ui/dm_strip.gd` `area_way`,
  `area_chips`, `_area_done` (Box, Shape, Round, and the loop: `Walls.loop_pts`). Use those for the next tool that needs one.
  The table can send the map's list anew in the middle of a stroke (a door opened, the host's answer to the last one), so a
  stroke keeps what it did and does it again on the new list (`map_many.gd` `_again`, `dm_strip.gd` `_nogo_again`).
  A row's width: `dm_strip.gd` `wide(row)`, since Godot leaves out margins and gaps until the row is on the screen.
  Trees, firs and bushes come in a few shapes (`Things.art`, from the piece's id): ask for a mesh or a picture by its art,
  never by its kind. Each model has coarser ones inside (`tools/bake_things.gd`, `core/lighten.gd`).
- **The DM's strip: Undo** takes back only what its step changed (`did`), not a door a player opened since, a room revealed or
  what Explore lifted. `_push(["things"])` says it beforehand; without that, `walls_saved` looks what changed.
- **Cards over every screen:** `ui/hit_card.gd`, `ui/target_pick.gd`, `ui/heal_pick.gd`,
  `ui/opp_card.gd`, `ui/save_ask.gd`, `ui/check_ask.gd`, `ui/check_card.gd`, `ui/save_call.gd`, `ui/door_card.gd`,
  `ui/familiar_note.gd`, `ui/handout_view.gd`.
- **Handouts** (a letter or a picture the DM shows): `core/handouts.gd` (both lists, the picture
  files, what may come off the wire), `ui/handout_list.gd` (the DM's list in Notes, the player's on
  the Notes tab), `ui/handout_edit.gd` (making and showing one), `ui/handout_view.gd` (the player's
  screen); on the wire, `show_handout` in `core/table_net.gd`.
- **The DM's side:** `ui/dm_rail.gd` (the rail), `core/map_prep.gd` (a map's roster, encounters,
  loot tables, NPCs, notes) with its pages `ui/enc_place.gd`, `ui/loot_page.gd`, `ui/npc_page.gd`,
  `ui/map_notes.gd`; `ui/fight_pick.gd` and `ui/fight_chips.gd` (where a fight is, the party
  split); `ui/walk_bar.gd` (Turns); `core/rewards.gd`, `core/loot.gd`, `ui/rewards_log.gd`,
  `ui/reward_card.gd`, `ui/loot_strip.gd` (XP, coins and the claim); `ui/tour.gd` (the intro tour:
  parts for the player's list, sheet and map, and the DM's list, home and map; a control is marked
  where it's built, `K.tour`, so a new DM button wants its step checked).
- **Rules at play time:** `core/play.gd`, `core/item_play.gd`, `core/item_spells.gd`,
  `core/item_rules.gd` (section 5), `core/spell_list.gd` (adding spells by class), `core/area.gd`
  (an area spell's reach), `core/steed.gd`.
- **Presses and Back:** `ui/back_rule.gd` (the phone's Back), `ui/press_watch.gd` (hears every
  press before any control, so a floating list can close on a tap elsewhere), `core/backup.gd`
  (copies of characters, section 5).
- **Monsters:** `core/monsters.gd` reads `data/srd_monsters.json` (2014) or
  `data/srd_monsters_2024.json` (2024) plus the DM's own
  `Documents/CharacterCompanion/Monsters/monsters.json`, with pictures beside it. The map's
  monsters follow the table's rules (2014 when it's "each sheet's own"); a player's own (Wild
  Shape) follow their sheet's year.
  `core/token_copy.gd` copies a token at full HP. `core/monster_names.gd` gives each monster the
  DM places a name from our own list ("Kenny (Bandit)").
- **Wizard:** see section 8.

---

## 5. Data and where it lives

**The character format** is `"format": "dndv-character"`, `"version": 1`, one
`<id>.dndv.json` per character in `user://characters/`. Writes are atomic (a temp file, then a
rename) and keep a `.bak`. The top level:

- `id`, `identity` (name, species, `avatarUrl`…), `abilities`, `classes`, `hp`, `speeds`
- `features`, `modifiers` (D&D Beyond's model: bonuses, proficiencies, sets), `items`,
  `currency`, `spells`, `spellSlots` (`standard`, `pact`), `resources`, `text`
- `state`: play-time state (`damage`, `tempHp`, `conditions`, `deathSaves`, `effects`,
  `inspiration`, uses spent, the one-roll advantage, Wild Shape, `itemsOn`, `turnAt` (the last
  turn's key), `healSpent`…). Refresh keeps it.
- `display.theme`: kept on re-import
- `meta`: `rules` ("2014" or "2024"), `rulesSet` (the player picked it), `source`,
  `warnings` (what a PDF import couldn't explain)
- `maps`: the character's saved battle maps. A **map's record** has the picture's file name, the
  grid, `tokens`, the walls, doors and rooms (`core/walls.gd`), Explore's `explore`, `seen` and
  `fog_areas`, and the DM's own lists (`core/map_prep.gd`): `roster`, `encounters`, `loot`, `npcs`,
  `dm_notes`: those five are `MP.DM_ONLY` (section 2). The DM's profile keeps its maps the same
  way, in `user://dm.json`.
- `handouts` (what the DM showed this player) and `handouts_dm` (what a DM made ready, with who was
  shown it and who opened it). Each picture is a file of its own in Documents/CharacterCompanion/Handouts,
  one per copy, deleted with its entry; neither list goes to the table with the sheet (`SHEET_SKIP`).
- `ddbBase`: the last download's gear, so Refresh can tell the player's changes from D&D Beyond's

**Data files** (`data/`): `srd_monsters.json`, `srd_monsters_2024.json`, `srd_spells.json`,
`srd_magic_items.json`, `srd_classes.json` (SRD 5.1 and 5.2, made by
`tools/srd_*.py`), `checks.json` (skill checks: ability, DC, cost, effect), `loot_drops.json` (the
random drops of a loot claim) and `in_app.json`
(what a spell does on the map, e.g. Misty Step teleports 30 ft). The DM's or player's own
`in_app.json` and `monsters.json` add to them, for homebrew the public app can't carry.

**Fixing the free rules' data.** Open5e and 5e-bits are wrong in places (2026-12-17's sweeps of every
spell, monster and item found many). Fix a number in the tool that writes the file, in its `FIXES`
table (`tools/srd_spells.py`, `tools/srd_monsters.py`; the classes' is `FIX` in
`tools/srd_classes.py`), with the SRD's own words in a comment, so a fresh fetch keeps it, and make
the same change in the JSON. Magic items are fixed as they load, in `core/srd_items.gd` (`_fixed`,
`ATTUNE_FIX`, `HEALING_2024`). Each fix has a check in `tests/srd_fixes_check.gd` that fails without
it (2026-12-17: the 2014 Cult Fanatic has 33 HP, not 22).

**What an item does in play** lives in `core/item_rules.gd`, by rules year (`WORN`: modifiers
while worn and attuned; `PICKS`: a damage type the DM picks). It's worked out with the sheet
(`engine.gd active_modifiers`), so items added before a rule was written get it too. It applies to
the app's own items only (`"own": true`: Add an item, loot, rewards); D&D Beyond's items bring D&D
Beyond's modifiers. Armour rules (loud armour's Stealth, the Strength need, untrained armour) count
for every item. A skill's `advFrom`/`disFrom` must reach the roll (`_roll_check(..., more)`).
A magic weapon's extra damage on a hit (`RIDERS`: Flame Tongue, Holy Avenger, Vicious…) counts for
every item too: it rides on the attack (`atk.riders`) and `sheet.gd _rider_roll` rolls it, sending
it to the DM only when the aimed-at creature's stat block proves it counts. Check a new rule against both years' text in `srd_magic_items.json`; `tests/item_rules_check.gd`.
Items you switch on (Flame Tongue, Boots of Speed, wings) and potions that last (Giant Strength,
Speed, Invisibility) are `core/item_play.gd` (`SWITCHES`, `POTIONS`; on in `state.itemsOn`): Status
lists them under ITEMS IN PLAY, a bonus-action one is in the turn's Bonus list, an action one in
"Use an object" (the user's picks, 2026-12-13). While on they reach the sheet as modifiers
(`ItemPlay.mods` in `active_modifiers`) and the d20 rolls (`ItemPlay.adv_for` in `d20_effects`);
rests and the fight's end end them. `tests/item_play_check.gd`.
Spells cast from items (wands, staffs, rings, scrolls) are `core/item_spells.gd` (`SPELLS`, by year,
checked against every item's text): the turn's Cast a spell (FROM YOUR ITEMS), Use an object and
the item's card cast them through `sheet.gd cast_from_item`, which adds the free rules' spell to the
character's spells for the cast only (`item: {…}`: its DC, attack bonus, charges) and runs `_cast`.
A spell with `item` is never the character's own: skip it in lists of their spells. A Spell Scroll
reads only if its spell is on one of the character's classes' lists (`ItemSpells.scroll_class`; an
Eldritch Knight or Arcane Trickster reads the wizard's), and its check uses that class's ability. A
to-hit pad closed on an item's spell gives the scroll or the charges back (`ItemSpells.unspend`).
What a spell does to its targets (Bless, Shield of Faith, Haste, Mage Armor, Aid…) is the "buff"
verb in `data/in_app.json`, by year: the sheet's `_buff_cast` asks who it's for (`_buff_ask`, before
the slot, the action or your old concentration is spent), puts it on you
(`ItemPlay.add_spell`, SPELLS ON YOU in Status) or sends it to a player's device
(`TableNet.send_buff`), which builds it from its own file and rules year; the caster's
concentration ending ends it everywhere (`_conc_watch`, `buff_end`); so does a rest (a long one
any spell, a short one a spell of an hour or less, `Play._rest_conc`). Bless's d4 (and Heroism's)
reaches every save, the DM's calls and death saves too. New effects: data first.
"save_cond" (Hold Person…) puts a condition on the creature that fails the save (the DM's card,
`hit_card.gd _cond_apply`; off with `spell_end`); its "up" is one more creature a slot level above the
spell's, picked after the first (`sheet.gd _aim_more`, `TargetPick.ask_more`); "stays" names those that
don't end with the spell (Earthquake's Prone), "fail" says a failed save in words when it's no condition
(2024 Phantasmal Force). "steed" is Find Steed (`core/steed.gd`): its token
is a summon with `steed: true` (a creature: monsters can attack it, `_is_monster` is false for any
token with `of`), ridden through a "mount" record in `state.itemsOn`, followed by `_steed_tick`.
**When a spell's damage comes** is `damageWhen` in `data/srd_spells.json`, from `DAMAGE_WHEN` in
`tools/srd_spells.py`: none at the cast, "again" (then and on later turns), "later" (nothing sent at
the cast; Damage waits on the concentration line, or on the status row by `SrdSpells.start_later`, and
`sheet.gd roll_later` rolls it), "special" (a rare case, never sent). Look a spell up by name
(`SrdSpells.damage_when`): D&D Beyond's copies have no such field. After changing FIXES or DAMAGE_WHEN
run `tools/srd_spells.py fix data/srd_spells.json`. Characters made before a data fix are filled again
by `SrdSpells.follow`. By name in `core/srd_spells.gd`: `NO_CONC` (a slot that frees a spell from
concentration), `GROWS` (Delayed Blast Fireball), `RAYS` (Prismatic Spray, `sheet.gd _prismatic`: each
creature's own damage goes in `_send_area`'s `how.each`), `LAYERS` (Prismatic Wall), `SAVES` (the save a
later damage asks for, whatever the sheet's copy says: `engine.gd` puts it on). Half on a save is
`SrdSpells.half(sp)`, never the words by hand (2024 has "Half"). In the sheet, `_changed()` comes before
`_toast`: drawing the sheet again takes the message away.

**On the device**

- `user://` on Linux is `~/.local/share/godot/app_userdata/Character Companion/`.
- The app's log is `user://logs/godot.log`, with 10 kept.
- **History of a table:** one `.jsonl` file per session, one event per line, saved as it happens
  (`core/play_history.gd`). It's written on the **host's** device (and on a DM's device at someone
  else's table), in `Documents/Companion/`, named like `2026-12-11 19-30 Morrow's table.jsonl`.
  File names have no `:`, because Windows forbids it. On Android: `Documents/CharacterCompanion/History`.
  The group's weekly comic is drawn from it. The DM's device writes everything; any other writes only what
  its player may know (`for_player`, `_show_named`): every device gets all the tokens, those under the fog
  too, so a new event or field must not give them away. Of the walls it has what their own token has had in
  sight (`core/seen_walls.gd`, 2026-12-27; the furniture the same), never a secret door. A player's device keeps a copy only when asked
  (`NIGHT_KEY`). `ui/nights.gd` lists them ("Saved nights") and sends one to the player's own computer.
- **The players' faces** (`core/faces.gd`): every device at a table keeps the others' pictures, one JPEG by
  character name, in `Documents/CharacterCompanion/Players`; the session file has them too (`face`). They stay
  on the device: never sent on, never in the repo. A check writes none without `CC_FACES_DIR`.
- **Map photos:** `Documents/CharacterCompanion/Maps`. Android lets the app write there, but not
  into Pictures or DCIM. A map that arrives goes into the app's own folder when Documents won't
  take it (an old install's file of that name, 2026-12-14: `write_received` in `core/map_photo.gd`).
- **Copies of characters** (the owner's pick A, 2026-12-14, `core/backup.gd`): every save also
  writes the character, its portrait and the DM's maps list to `Documents/CharacterCompanion/
  Characters`, which an uninstall leaves behind. An empty list after a fresh install offers them
  back (Bring them back or Start fresh); an older copy is moved to `Earlier`, never written over.
  What an earlier book there has and this one lacks, Settings offers ("From your rulebooks before",
  `earlier_book`).
  Android 11 and later need "All files access" on to see them.

---

## 6. Dice: how every roll works

**A player's d20 always comes from `Play.roll_d20(ch, kind, ab, extra, more)`** (`core/play.gd`).
Don't roll a d20 for a player anywhere else.

- It always rolls 1 to 20 (`randi_range(1, 20)`). It rolls two dice when anything gives
  advantage or disadvantage, and one die when both apply, since they cancel.
- `d20_effects` collects what changes the roll:
  - **conditions:** Poisoned, Prone, Restrained, Blinded, Invisible…
  - **exhaustion:** 2014 gives disadvantage on checks, and on attacks and saves from level 3;
    2024 takes 2 off every d20 per level, as `minus` (`minus_why` says what: Exhaustion, or Raise
    Dead's 4 off after a return from the dead). The DM's calls for saves and death saves take it too
  - A creature's Exhaustion is a condition with its level in the name, "Exhaustion 3" (`core/attack_mode.gd tired`), so an
    older app shows it. `core/save_edge.gd less` has what 2024's takes off, with Bane's d4.
    A creature's save is rolled with `SaveEdge.at` then `SaveEdge.roll` (2026-12-26: it was written out in seven places).
  - **effects:** Rage and other toggles
  - **the one-roll advantage or disadvantage** (used up by this roll), the roll's own asked-for
    mode, and the target's conditions (`more`, from `core/attack_mode.gd`)
  - `skipOnce` leaves a condition out "this time"
- It returns `{d, dice, mode, why, minus, fail, line}`. `line` says it in words: "Advantage
  (Invisible): 14 and 7, keeps 14".

**The sheet's `_d20(kind, ab, bonus, title, extra, more)`** (`ui/sheet.gd`) wraps it.

- With real dice on (Settings → Dice), `RollPad.ask` opens a number pad. It accepts only what the
  dice can show (1 to 20 for a d20, never 0) and adds the bonus itself. Its big key is **Send**
  (a paper plane; it said OK until 2026-12-17, the owner's pick B of the options): it sends the
  number and closes. Closing any other way with a number typed sends it too; with none, or an
  impossible one, it cancels (section 3, "A closed question passes nothing").
- It returns `[text, total, d, lines]`. The text reads "d20 (14) + 5 = 19", or "your d20 (14)…" for
  real dice, with "natural 20!" or "natural 1" added.
- A 20 or a 1 plays a sound (`core/sfx.gd`) as its 3D die lands. With the 3D dice off, an attack's
  waits until the hit lands on the map.
- `_last_d20` keeps the last roll for 2024's Heroic Inspiration reroll.

**Fit the grid** (`ui/map_photo.gd`; the owner's pick A, 2026-12-21, mockups/shots/app/grid-fit-options.jpg):
- On a flat picture (`MP.is_flat`: its corners make an upright rectangle) across and down go together,
  so the squares stay square and the map isn't stretched; "Square: off" sets both by hand and says how
  much the map will be stretched. The first number comes from the picture's shape (`MP.default_grid`).
- A photo taken at an angle sets both by hand: its shape is only a guess.
- A tap moves the gold square and the three figures and leaves the grid alone; dragging the gold
  square fits it to a printed one. The map's first square is by the picture's corner (`MP.grid_home`).

**Walls from a colour copy** (Ann's idea, 2026-12-21; the owner's pick A + C, mockups/shots/app/annart-options.jpg):
- The DM gives any art AI the prompt (`core/map_colours.gd PROMPT`) and the map's picture; its flat
  five-colour picture is read on the device. The app itself never sends the map anywhere: no key, no
  agent.
- The colours mean kinds (wall, door, window, floor, the rest), never rooms: a room is floor closed in
  by walls.
- A window is a "maybe" and counts as wall until the DM says otherwise: art AIs make most of them up
  (11 of 17, then 4 of 5, in the two tests; with the newer prompt 14 of 14 were real), and a window
  lets sight through the fog.
- A straight wall snaps to the grid as one piece (`_lines`), never corner by corner: halfway between
  two lines its ends went apart. A fence's posts go with the thin lines (`_posts`).
- Lines drawn thin (under two thirds of the usual wall) are caves, bridges and rails: one switch.
- Nothing changes and nobody else sees it until Use these, which is one Undo. Not on a map with a
  fight on (its rooms are the fight's). A room in the same place keeps its id, revealed and look.

**The 3D dice only act a roll out** (`ui/dice_hand.gd`, `ui/dice_tray.gd`; the owner's picks,
2026-12-21). The number is made first, as above, and never by the dice.

- Whatever rolls adds its dice to a hand (`_hand.add`, `add_d20`); those of one breath fly together.
- Whatever says how it went goes through `_hand.then(…)`: the message, the attack to the DM, the
  History line. It runs when the dice lie still, or at once with the 3D dice off or no screen (the
  checks). `then` hangs on the tray, so an attack still goes when the sheet is gone. Mark what a roll
  spends (a slot, the action) at once, never in `then`.
- The others at the table get the throw as a `dice` message (`core/table_net.gd show_dice`): to look
  at only. A monster's dice stay on the DM's screen: `ui/dm_card.gd` never sends them.
- A new kind of roll needs those two lines, `add` and `then`, or it shows no dice.
- The HP card keeps its old number while the sheet's dice roll (`_hp_held`), so a heal isn't given away.
- Rolled outside the sheet: `sheet._show_dice(Play.take_dice(), d20, said)` (the HP pad, a level up);
  the agent's rolls go through `desk.say_roll`.
- Monsters' rolls are the DM's choice (the map's View menu, `DiceHand.monsters()`; the owner,
  2026-12-21): the quick message, the default, or 3D dice first. Then a monster's save, grapple or
  bash settles when its die lands, the damage too (`hit_card.gd _monster_d20`; an area spell's fly as
  one throw). A new monster roll goes through that or `fly_monster`, never straight to `throw`.
- **Dice sets where each die has a color of its own** (`core/dice_looks.gd SETS`: starter, gummi, gems; the
  owner's own dice, 2026-12-23): ask `Looks.look(id, kind)` with the kind of die, `"d%"` for a d100's tens
  (`dice_mesh.gd which`). Starter is what a character rolls until they choose; `ch.dice.look` "theme" is the
  art theme's own. Gummi and "engraved" are shaders in `ui/dice_mesh.gd`, on a mesh that knows how far each
  point is from its face's edge. The gems' pictures and the curls are drawn in code, no photo in them.
- **Dice skins are earned** (`core/dice_feats.gd` the feats and counts, `ui/dice_moment.gd` the rest;
  the owner's picks, 2026-12-21). Only a player's own rolls at a table count, typed real dice too;
  never a monster's, the agent's or the tour's. A new kind of player's d20 needs
  `DiceMoment.d20(tree, ch, hand, d, kind)` after its throw; a hit's damage dice `_feat_start` before
  them. The counts are in `ch.dice`, saved 8 seconds after the last roll and never sent with the sheet:
  don't write the character at each roll (it stops Christmas).
- Keep the tray's materials static (`ui/dice_tray.gd`): Godot drops a shader with its last material,
  and the next throw stops to make it again. `warm` makes it all ready after the sheet or map opens.

**Cover** (`core/cover.gd`, 2026-12-22; both years: half +2, three-quarters +5, to AC and DEX saves):

- The rules don't say how to measure it on a map, so it's our own: lines from where the attacker sees
  best to points all over the target. Half of them stopped is half cover, three-quarters is
  three-quarters. A creature between gives half at most, never one that's down, prone or two sizes
  smaller. Only the best one counts. Total cover stays `Walls.sees`.
- An area spell's cover is from where it lands (`r.origin`), a breath's from the monster. A monster's
  spell at a point it picks has no place on the map: only the DM's tap.
- The DM's device decides for monsters. **One chip everywhere** (`DmCard.cover_chip`): a tap goes none,
  half, three-quarters. The DM's tap holds until either of the two moves. A new card with an attack or
  a DEX save gets that chip, not one of its own.
- What ignores it comes from the words of the player's own sheet (`Cover.ignores`, `spell_ignores`:
  Sacred Flame, a Wand of the War Mage) and is sent with the attack as `no_cover`.
- The table's rule "Cover" (`house_rule("cover")`) turns the suggestions off; the chip stays.

**Surprise** (`core/fight.gd`, 2026-12-22; the two years differ):
- 2014: no move, action, bonus action or reaction until the first turn is over (`cant_yet`). 2024:
  disadvantage on the initiative roll, nothing more. Whose year: a player's sheet's, a monster's the
  table's (`table_net._surprise_year`).
- The entry keeps `surp` ("2014" or "2024") and `surp_over` (its first turn ended); both go when round 2
  begins. `caught` (all of round 1) is for a bugbear's Surprise Attack and the doppelganger's Ambusher.
- Who: the Fight! picker's chip (nobody, the party, the monsters), or one from the conditions list while
  it can still change something (`surprise_open`). The wizard: `start_fight`'s `surprised`, and `surprised`.
- The host applies it, and the host isn't always the DM: read a player's sheet for a rule with
  `_rules_sheet`; `sheet_for` answers only on the DM's device.
- Can't be surprised: a feature's or an item's own words (`Effects.no_surprise`). A 2014 barbarian's Feral
  Instinct: rage first, then the turn is theirs (`table_net.feral_instinct`).

**The monsters' initiative**: each 2024 creature has its own bonus in the SRD ("init" in the data, read
from the PDF by `tools/srd_monsters.py`; 106 of them aren't its Dexterity). Both years: one roll for a
kind of monster. The house rule `mon_init` has two more ways: "all" (one d20 for every enemy, each
with its own bonus; the user's own table) and "each" (Gabe's). Those that share a roll have the
same `pack` on their entry (`Fight.mates`), so the DM can set it for all of them. An NPC rolls their own.

**The play test** (the Golden Girls: Dorothy, Rose, Blanche and Sophia; the owner's pick, 2026-12-22): a
party of four the DM puts on the map from ••• › Play test, to try a fight with no other player.
- Each is a real character (`core/maker.gd`) and a real player to the table: a `table_net` of her own on the
  host's device (`seat_tester`, `as_dev` "test:dorothy"), joined through `core/loop_pipe.gd` in place of a
  socket. So hits, saves, conditions, death saves and Undo run what real phones run. Code that asks "which
  device am I" on an instance uses `my_id()`, not the static `device_id()`; a sheet or what it opens asks
  `TableNet.at(tree, ch)` for its table, never the root node.
- `core/brain.gd` chooses (where to stand, whom to hit, whom to heal, a doorway to hold), with no scene and no
  net, for the girls and for monsters on Auto; friendly NPCs can use it next. `core/ally.gd` rolls her
  attacks and spells by the sheet's rules; `core/play_test.gd` runs the turns. The cards are
  `ui/girls_bar.gd`, her real sheet `ui/girls_sheet.gd`, the start window and the report `ui/play_test.gd`.
  Her picture is `art/party/<key>.png` when it's there, else her initials (`PlayTest.face`).
- **Nothing is kept but the log:** no XP or loot, never saved among the characters (`_saved`,
  `core/storage.gd save`), and the map's monsters, doors and explored squares go back as they were (`keep` /
  `put_back`; the map holds `test_was` meanwhile, so an app closed mid-test puts them back when the DM's screen
  next opens). Every map shown during the test is kept that way (`TableNet.share`), and only the DM's own
  tokens: a real player's stays where they walked it. `test_was` never goes to a player (`MapPhoto.DM_ONLY`).
  **Reset map** (`reset_map`) does it with the test still on, every monster at full hit points; what the DM
  changes after it (a monster moved, a door locked) stays when the test ends.
- **A map only the DM has seen** isn't shown to real players by starting a test: the window asks first, and
  the players' own map comes back at the end.
- **The log** (`core/test_log.gd`, `ui/test_shot.gd`; the user's idea, 2026-12-23): each fight and each Explore
  writes `user://playtests/<date> <map>/`: `start.jpg` and `end.jpg` (from above, squares numbered) and
  `log.txt` (who stood where, every walk square by square, roll, hit point, door, and why: `_why`). On the DM's
  device only, the newest 10. Read it before guessing at what the girls did: it's how Undead Fortitude was
  found missing. `~/.config/plasmallm/tools/cc-fight-trial.sh` on the owner's laptop makes one without a screen.
- **Several characters are on this device during a test**, so damage goes to the sheet it's about
  (`table_net._tell_sheets`), never to every open one (`call_group("cc_sheets", "outside_hit", …)` with a number).
- **One of them leads** and the whole party plays her way: `core/party_style.gd`, numbers only (how early they
  heal and rest, whether they hold a doorway, whom they go for first). A new way of playing is a number there.
- **Explore:** `core/adventure.gd` walks them through the map a `step()` at a time between fights, to clear it
  or to kill one monster, and reports on the level at the end. `core/scout.gd` holds what they've **seen**, and
  they choose by that alone: never let them use the map's own knowledge (a room, a monster or a secret door
  nobody has seen). Its fights are started with no room (`_start_fight`'s area {}), because a player who walks
  out of a fight's room leaves the fight.
- **Asked for square after square, a look past the walls is dear** (a real dungeon has 175 pieces): take
  `Walls.look_ends` once, then `Walls.sees_past`, as `Brain.spot` does.

**House rules** (`core/house.gd` the words, `ui/house_rules.gd` the window, `core/table_net.gd` the
values; the user, 2026-12-22: one place, with a main switch, "if this is off, then the game runs by the
srd rules always"):
- A house rule is a key in `HOUSE_SRD`, whose value there is the free rules' way. A new one needs its
  default and choices (`HOUSE_DEFAULT`, `HOUSE_CHOICES`), its `HOUSE_SRD` value, a row in `House.RULES`,
  and its words in `core/dm_do.gd _house_step`. Ask `house_rule(k)` for what holds now, never `house`.
- The main switch (`use`) off sets each to its `HOUSE_SRD` value and keeps the DM's own in `house.kept`.
  So `house_rule` needs no second question, and an older phone at the table follows it too.
- The rules edition and who works out cover aren't house rules: they change with the switch off too.
- Each DM has their own (`house_of` in the host's table.cfg, by the DM's device): `make_dm` brings them back.
- The DM's other switches (Turns, Speed, All targets, Swap each round) are kept the same way (`switches_of`, `_switches_on`), on the
  DM's own device too. A new one the DM flips at the table goes in there. The Freeze isn't kept.
- Carried weight (`weight`) reaches the sheets through `Edition.weigh`, set like the edition's lock
  (`_sync_edition`); "own" is each sheet's setting, from D&D Beyond. The variant rule isn't the table's.
- Spell materials (`materials`) reach the sheets the same way, through `Materials.rule` (`core/materials.gd`):
  "off", "costly" (what has a cost or is used up), "all" (a pouch or a focus for the rest too). It reads the
  need from the spell's component text, D&D Beyond's or the free rules', and an item's worth from its **name**,
  "Diamond (300 gp)". `Play.cast` takes what's used up and `Play.unspend` gives it back, so a new way to cast
  must go through them. A spell from an item, or by a feature "without … material components", asks for none.
  Before a cast the sheet asks (`ui/sheet.gd` `_material_ask`, `_worth_ok`, `_how_many`): no pouch or focus (add
  one, or 2024's Subtle Spell for a point: `Materials.subtle`), a gem with no worth written, one for each corpse
  or creature (`Play.cast`'s `many`). Every costly spell's material has a name in `srd_items.gd` GEAR (`called`).
- The window opens from the table menu, the map's ••• and the DM's home screen. What's set at home is this
  device's; the host has its own copy of each DM's, so `_rules_to_table` sends them once when it makes them the DM.
- What a rule allows on a sheet (Max at a level-up) counts only while that player is at the table.

**The game clock** (`core/clock.gd` the time in words and what runs on a sheet, `core/table_net.gd` "the game
clock", `ui/clock_card.gd` the window; the user's pick A, 2026-12-16):
- The host keeps it, one for each DM (`clock_of` in table.cfg), and sends it with the players list and when it
  moves. Read it with `the_clock()` ({} off a table); the DM's steps go through `clock_op`, never by hand.
- `e` is the seconds passed and is all that effects count by. `off` is only the calendar: Set the day and time
  changes that, so no spell runs out by it. `on`: the DM has used it; till then the players don't see it.
- A fight's round is 6 seconds, from the fight's own `t0`, so two fights side by side count once. ‹ Back takes
  them off again (`sec` in the step kept). A play test's rounds don't move it.
- Each player's device ends its own: `Clock.running` lists what has a time (a new kind of effect with one goes
  there, and in `Play.time_up` and `time_up_back`), `stamp` writes when each began, so a cast needs to do nothing.
  What ended is kept a few steps (`state.clkBack`) for Keep it and for the DM's Undo.
- While the DM uses it, only its time counts for these, at home too (`Clock.holds`), not this world's.
- In a fight a player's time is their own fight's rounds, not the table's clock: read it with `_my_time()`. A
  minute lasts to the start of their own turn ten rounds on (`slack`; `ItemPlay.prune` the same), and a fight
  that waits (the party split) stands still. After a DM's step the fights go out too (`_clock_fights_told`).
- `tag` says whose step the last one was, so the wizard's Undo never takes back a newer one of the DM's.
- One long rest a day: `Clock.rest_soon` (16 hours between them, both years). "Rest anyway" is the DM's word.

**A player's attack** (`rail_attack`, `ui/sheet.gd`):

1. Pick a target (`ui/target_pick.gd`: nearest first, those in reach or range outlined).
2. Roll to hit: `_hit_roll` → `_d20("attack", …)`.
3. **A natural 1** misses on the player's own device and is never sent (a spell attack's too).
4. Otherwise roll damage with `_damage_roll(a, crit)`. It reads the first `NdM ± K` in the
   weapon's damage, and **a critical hit doubles the dice**, not the bonus. Weapon riders roll
   after it (`_rider_roll`), and after a melee hit Divine Smite is asked (below).
5. `_send_attack` sends `{roll, dmg, type, crit, rolls…}` to the DM, **only when the damage is
   over 0 (or a failed save puts a condition on them) and there's a target.** If the to-hit pad was
   closed, nothing is sent and the cost is given back. `roll` null is "no roll" (a total under 0 is a
   roll). A rider of its own type (Hex's necrotic, Divine Smite's radiant) is in `dmg` and also in
   `parts: [{n, type}]`, so the DM's card (`_defended`) and `take_hit` put each type through the
   defences on its own; a hit without `parts` reads as before.
6. The DM's device (`ui/hit_card.gd player_attack`) compares the roll with the monster's AC and
   applies its resistances (`after_defences`). It shows "It hits" or "It misses" with the dice's
   answer ticked, and the DM decides.
   - `crit` is the natural 20 (it always hits); **`critical`** is a critical hit however it came (a wider
     range, a Paralyzed target). Send both: a rule about critical hits asks `critical`.
   - A zombie at 0 HP makes its **Undead Fortitude** save by itself (`Monsters.fort_rolls`, `fort_save`):
     not for radiant damage or a critical hit. With no card (`hurt_token` without a `log_id`: Hellish
     Rebuke, the wizard) the table rolls it.
   - Every way to take a creature's hit points goes through `after_defences`, the wizard's too.

The roll's message shows **"to-hit / damage"** as one big number pair, in two colours
(`hit_col()`, `dmg_col()`), so the two are never mixed up.

**Weak spot, said since 2026-12-13:** a weapon whose damage has no dice the app can read (blank,
"—") does 0 damage and sends nothing. A player once saw "a 0" after a to-hit roll; the message now
says "no damage dice on the sheet for <weapon>", and a flat number (a Blowgun's 1 + DEX) is summed.

**The other rolls**

- **Checks and saves on the sheet:** `_roll_check` → `_d20`. At a table, `_check_said` puts the
  roll in History with its dice.
- **Initiative:** the "Roll for initiative!" card (`ui/turn_ui.gd _ask_card`) offers the app's
  roll or "I rolled real dice". It sends `fight_op {"op": "init", total, d}`. Ties go to the
  higher Dex score (`core/fight.gd`).
- **Saves the DM calls for:** `ui/save_call.gd` on the DM's side and `ui/save_ask.gd` on each
  player's. The DM can also type a number a player says out loud.
- **Checks the DM asks for:** the same window's Check. They live only in the history, one line a player
  (`core/check_call.gd` has the shape), never as a "hit": an older app would roll a save. The player's card is
  `ui/check_ask.gd`, the DM's `ui/check_card.gd`. With the DC hidden, no player is told who made it. A number the DM
  typed (`typed`) beats the player's own roll when the two cross on the way, on every device (`late`).
- **Metamagic:** `core/metamagic.gd` says which spell takes which option, its points and what it changes; a cast
  gets them as `_cast(…, meta)` (`ui/sheet.gd`), only from the opened spell's buttons. On the wire: `heavy` (that save
  has disadvantage), `heavy_all` (2024: the later ones too), `save_by` (2014's Careful: the save succeeds). An older app
  ignores them, so its DM or player rolls a plain save. Empowered's point comes back when the attack missed (`_emp_watch`),
  not when half of it lands on a miss. 2014's Twinned goes by name for a spell whose data doesn't say what it's cast on
  (`ONE`, `NOT_ON`, `SEVERAL`). An item's own power (`sp.power`) is no spell: no option goes on it.
- **Death saves:** `ui/death_saves.gd` with the rules in `core/play.gd`. Every one goes in
  History.
- **Monsters:** the DM's card (`ui/dm_card.gd`) has Roll (the app's dice) or I rolled (the DM's
  dice, the app adds the rest). `core/attack_mode.gd` gives advantage, disadvantage and automatic
  crits (Paralyzed within 5 ft). The result stays on the DM's screen until Send.
- **Dice strings** like "4d6 fire" can be typed in the HP pad, the DM's hurt and heal
  (`ui/hurt_heal.gd`) and a save call's damage. The DM's are rolled once, and the same roll goes
  to everyone picked.
  A fall there is feet instead, and each one who fell has their own dice.
- **`tests/dice_check.gd`** rolls thousands of every die and fails if any is lopsided or stuck
  (Godot's `randi_range` is PCG32, seeded fresh at every start).

**Rules that change a roll or what it does** (both years; each comment cites SRD 5.1 or 5.2)

- **Saves:** Unconscious, Paralyzed, Petrified and Stunned make a STR or DEX save fail by itself (no
  pad; History says why). Restrained starts DEX saves at disadvantage. Bless's d4 counts on every
  save. Concentration is saved for each hit. At 0 HP, damage all taken by temporary HP is still a
  failed death save. Resistance, then vulnerability: both count.
- **A halfling's Lucky** (2014) or **Luck** (2024), the species trait only (`Play.lucky`; not the 2024
  feat Lucky): a d20 test's 1 is rolled again at once (`Play.luck_dice`, in `roll_d20`, the save card,
  `take_hit`), one die of two with advantage or disadvantage; with real dice the pad asks again
  (`RollPad.lucky_again`), and so do the DM's "Type the number" and "Set initiative" pads
  (`turn_ui.gd _type_init`: a total of 1 and the sheet's bonus is a natural 1).
- **A 2024 monk's Patient Defense and Step of the Wind** have a free button and one that spends a point,
  with a dot (`Bonus._focus`, `paid`; the owner's pick A of `mockups/shots/app/monk-focus-options.jpg`);
  the paid Patient Defense rolls Heightened Focus's temporary HP from level 10. 2014's always cost 1 ki.
  Whether a turn has a Dodge or a Disengage in it: `Bonus.did`, not the end of the words.
- **Bardic Inspiration** is held on the ally's sheet (`Play.inspired`: the die, the bard, the bard's
  year; one at a time; 10 minutes in 2014, an hour in 2024, by the clock; a rest ends it). After their
  next attack, check, save or initiative roll, "+ d8 Inspiration" is asked before the roll goes on, on
  the card of the next rule.
- **What can still help a failed roll** (Indomitable, Stroke of Luck, a monk's point, Tactical Mind, Dark
  One's Own Luck, Peerless Skill, a bard's die; the owner's pick A of
  `mockups/shots/app/srd-4-6-options-roll-again.jpg`) is one row on that roll's own card. `core/again.gd`
  has the rules, `ui/again.gd offer` the card and its dice. Asked by `sheet.gd _again` (checks, saves,
  attacks, initiative), `save_ask.gd`, `door_card.gd` and `death_saves.gd`; a new kind of roll asks there
  too. With the DC known, only on a fail it can still turn; unknown or hidden, always, "Did it fail?".
  A missed attack is asked when the DM's device says "miss" (`sheet.gd _turn_watch`).
- **Spell slots got back or made** (Arcane and Natural Recovery, Font of Magic, Wild Resurgence, Nature Magician;
  the owner's pick A of `mockups/shots/app/srd-4-6-options-slots-back.jpg`): the rules in `core/slots_back.gd`,
  one window in `ui/slots_back.gd`. A slot made while none of its level is spent is one more than the level has,
  until a long rest (`state.slotsMade`): read the slots with `Play.std_slots(ch)` or `Play.trackers(ch)`, never
  `ch.spellSlots.standard` (the character's own numbers, for a level-up and a refresh).
- **What else a hit can do** (Stunning Strike, Open Hand Technique; the owner's pick A of
  `mockups/shots/app/srd-4-6-options-after-a-hit.jpg`): one card once the DM's device says it hit. The rules are in
  `core/after_hit.gd` (`groups`: what's offered), the player's card and the DM's rows in `ui/after_hit.gd`, asked by
  `sheet.gd _after`. A new "when you hit" choice goes there, not in a question of its own. The attack is sent first;
  the picks follow as a message of their own (`after`: {on: the hit's log id, do: [{p, dc, y24}]}). The DM's device
  rolls the saves and puts it all on that hit's card, where a tap changes a result and "It misses" takes it all back.
  What stays on the creature sits in its fight entry's `mast`, whose `till` says when it ends (the start or the end of
  the attacker's next turn, or the start or the end of its own). An attack deflected to nothing is thrown back from the
  hit card (`throw_back`, `throw_row`).
- **2024's Cunning Strike** (the owner's pick A of `mockups/shots/app/srd-4-6-options-cunning-strike.jpg`): the effects
  and their price in d6 are in `core/cunning.gd`, the card in `ui/cunning.gd`. A rogue who has it doesn't send Sneak
  Attack's dice with the swing: they wait for the DM's device to say it hit (`sheet.gd _sneak_wait`, `_sneak_ask`), then
  go as damage of their own, with the saves in `after` as above. Tapped away, the card rolls all the dice. A 2014 rogue's
  still go with the swing. A condition with a save at the end of each turn has it in `again` ("CON save, DC 15"), which
  the turn's reminder says; the DM rolls it and takes the condition off.
- **A paladin's Channel Divinity** (the owner's pick A of `mockups/shots/app/srd-4-6-options-paladin-channel.jpg`): the
  cleric's window (`ui/channel.gd`) with the paladin's uses; their rules are in `core/oath.gd`. Ask `core/channel.gd`
  `menu`, `pool_of`, `left_of` and `turn_of` for either class: each use has its own counter (a cleric and paladin has two) and
  takes its own part of the turn. Sacred Weapon and 2024's Divine Sense are records in `state.itemsOn`, kind "feature", so
  Status, the clock, a rest and the turn's undo treat them as a potion. `Oath.entry` runs while the sheet is worked out:
  nothing in it may ask `Rules.compute`. Divine Sense asks the DM in a private note any version shows; this one answers
  it from a card (`ui/sense_card.gd`), and nothing is told until the DM taps Tell.
- **Initiative:** 2014 Jack of All Trades adds half proficiency (a 2014 Champion's Remarkable Athlete
  half rounded up instead, on STR, DEX and CON checks too: `engine.gd _half_prof`; 2024's is advantage); 2024 Incapacitated gives
  disadvantage; real dice take the same minus and advantage as the app's roll.
- **Attacks:** 2014's Brutal Critical and a half-orc's Savage Attacks add weapon dice to a critical hit
  in melee (`Play.crit_more`, in `sheet.gd _damage_roll`). A spell attack's natural 20 doubles its dice and goes to the DM as a critical.
  Scorching Ray sends each ray on its own roll (a row each on the DM's card). Hex, and 2024's
  Hunter's Mark, add to spell attacks too. **Reckless Attack** gives advantage on Strength attacks
  (2014: melee only) and ends at the start of your next turn; the turn bar then asks "Attack
  recklessly again this turn?" (Keep it or Drop it). Rage ends at 0 HP.
- **Divine Smite** (`Play.smite_*`, `sheet.gd _smite`): asked after a melee weapon hit's damage, a
  chip for each slot level it can spend (2024: Free too, once a long rest) and No smite. At a table
  it waits for the DM's device to say the swing hit, then goes to the one it hit as its own radiant
  damage. Not asked for a thrown weapon past its reach. 2014: a slot, no action; 2024: the spell, a
  bonus action. Doubled on a critical hit.

**Planned:** 3D physics dice for every roll, our own Godot 4 code and meshes (no copied models,
art or code). They should replace the plain roll message while keeping the same results path.

---

## 7. Play together (the network)

- **Finding:** a joining device asks "who's hosting?" by UDP broadcast on port **47231** every
  second, and hosts answer on **47233**. Android needs the multicast lock: the
  `change_wifi_multicast_state` permission, and Godot takes the lock. The answer also says who's
  at the table (`who`, names only).
- **The table finds the player** (`ui/table_call.gd`, put on by `main.gd _show_character`; the user's
  pick, 2026-12-23): while a sheet is open and it's at no table, the app asks by itself
  (`TableNet.watch`: each second for a minute, then every 5 s). Upright, a card asks "Join as …?",
  and after Not now a gold bar stays above Ask. With the map in view, the buttons sit on a cover over
  the map, so an old map never shows as if it were tonight's. "Not now", leaving and a No all count
  as "not this table" for eight hours (`passed`). With the screen off it doesn't ask.
- **A guest's map is the table's only once it has come since joining** (`map_in`): anything that
  shows the map to a guest asks `map_here()` first (`ui/map_still.gd` does, for every picture of it). A
  minute away covers it again, until the host has sent the map as it is now; a laptop's sleep, which
  nothing announces, is seen by the clock (`_slept`).
- **`CC_NO_WATCH=1`** switches the asking off. `tests/all.sh` sets it, so checks don't find each
  other's tables (or the owner's); only `join_call` runs without it.
- **The host lets a device it knows straight in** for a month (`KNOWN_DAYS`).
- **Playing:** TCP on **47232**, one JSON message per line, a ping every 3 s (a guest gives up a
  quiet host after 12 s, the host a quiet guest after 15 s). The message list is at the top of
  `core/table_net.gd`. A message name may already be taken: search for it before adding one. The
  address box takes a number or a name (a Tailscale name works), for playing from another city.
- **The host is the authority** for the map and tokens. A guest moves only its own token.
- **The DM** may be the host, or join someone else's table "as DM". `dm_device()` and `is_dm()`
  say who it is. Don't assume the DM is the host.
- **Who owns what:**
  - A player's HP, slots and sheet live on **the player's device**. A hit from the DM arrives
    there (`take_hit`), with resistances, temp HP and concentration worked out on that device.
  - Monsters' HP lives on **the DM's device**.
  - The fight (`core/fight.gd`: round, whose turn, initiatives, conditions) is plain data. It
    changes through `fight_op` (ops such as start, end, swap, next, init, order, cond, help,
    reacted, remove, join, sheet_conds: the `match` in `_fight_apply_one`), checked in
    `_fight_apply` (most need the DM, some only the entry's own player), and is sent whole after
    every change. The fights that wait (the party split) are `held`; a few ops reach a waiting
    fight too (`HELD_OPS`).
- **Away and back:** Android pauses an app in the background, so a device says "away" as it goes
  and "here" when it's back. The host keeps an away player's token (marked), and a device let in
  before comes straight back in. `ui/table_banner.gd` shows what happened. A guest's seat is kept
  (each minute, and as it goes to the background): if the app restarts within the hour, opening
  that character goes back to the table by itself, for a minute at most. Leaving forgets it.
- **What waits for a sleeping phone.** A device that said "away" (or went quiet past 15 s) gets
  these when it's back, in order: notes, handouts (of one shown twice, the last), buffs, hits, heals and their Undo, a fight's conditions,
  Help, stabilize and revive (`_relay_or_wait`). A new message that changes a player's sheet must
  wait there too, or the DM's card says Sent and the sheet never knew (2026-12-17: a phone asleep
  past 15 s lost a goblin's 7).
- **The fight survives the app closing** (2026-12-14: Android closed the host's app and the fight
  was gone). The host writes the fight, the waiting fights, Turns, Speed and History to
  `user://table_fight.json` on every change, under the map the fight began on. Hosting that map
  again asks "Pick it up?" (`fight_saved`): Pick it up keeps a spot for players not back yet. A
  fight that ends takes its save with it.
- **History:** `log_put({"k": …, …})` adds a line. The host keeps the list, passes it on, and
  writes the `.jsonl` file. Only the DM can Undo. A heal's line keeps the caster's device, so its
  Undo (`heal_back`) gives back the slot and the turn's action (`state.healSpent`, the last 10).
- **Lay on Hands** (`core/lay_hands.gd`, its window `ui/lay_hands.gd`): 2014 an action, 2024 a bonus
  action. A heal can carry `cure` (conditions it ends): `HealTo.give(…, cure)`, then `cured` on its
  history line is what really came off, so the Undo puts back only that.
- **2024's Weapon Mastery** (`core/mastery.gd`, its window `ui/mastery.gd`): the attack carries `mastery`
  (`Mastery.sent`), and only the DM's device does it, once it's known whether it hit
  (`hit_card.gd _mast_apply`), so a changed call takes it back. Sap, Slow and Vex sit on the creature's
  fight entry (`mast`, `core/fight.gd mast_put`); a roll that uses something up goes through
  `dm_card.gd _roll_used` (monsters) or `sheet.gd _help_spent`, `_vex_spent` (players). Cleave and Nick
  are attacks of the player's own (`rail_attack(…, free)`).
- **Fight rules the table keeps** (both years):
  - **Conditions:** Grappled, Restrained, Paralyzed, Petrified, Unconscious (and 2014 Stunned) make
    speed 0: the Move tile, the lit squares and a dragged token stop and say why. 0 HP is
    Unconscious and Prone: a heal ends the Unconscious, a long rest the Prone, and there's no long
    rest at 0 HP. Dodge ends when you're Incapacitated, can't move or are down.
  - **Reactions:** one a round. It's spent in the fight it was spent in (`reaction_spent`) and comes
    back on your turn. None for someone at 0 HP, and no Shield, Uncanny Dodge or Parry against a
    trap or a fall (no attack). An opportunity attack isn't offered against an invisible creature,
    from a blinded one, or (2014) against a Friendly or Indifferent NPC leaving. In the dark of the map
    the DM's device answers for a monster that doesn't see the player leave: the stripes never say which.
    One that takes some of a hit off (Cutting Words, Uncanny Dodge) goes through `table_net.gd
    _fix_part`: the hit again from its roll, and the HP from before it less what's left. Then every
    hit after it again (`core/play.gd hits_again`), as an Undo does. Never add HP back by hand:
    4 off a 20 on 5 HP leaves them at 0.
  - **Help** gives an ally advantage on a coming attack or check; it's kept in the fight until the
    helper's next turn and used up by the roll it counts for. **Stabilize** (Medicine, DC 10,
    beside you) and **Spare the Dying** (in its reach) make a downed player Stable on their own
    phone: no more death saves, still 0 HP.
  - **Back from the dead:** a heal does nothing to the dead (History says "no effect"). Revivify,
    Raise Dead, Resurrection and True Resurrection, cast from the sheet, list who's dead in a
    touch's reach (Revivify: within 10 rounds) and aren't cast with nobody; the DM's card has Bring
    back. Raise Dead and Resurrection leave -4 on d20 tests.
  - **A question the rules owe an answer is kept with the character, not only shown:** the sheet is
    made again at anything from the table, and its pop-ups go with it. The concentration save
    (`state.concDue`, `Play.conc_due`) is asked until it's answered (game night 2026-12-18: the
    question vanished and Shield of Faith stayed on). A chip question (`ui/sheet.gd _ask_type`) comes
    back after a redraw; what a hit still asks goes over to a turned phone's new sheet (`_carry`: a
    new `_…_wait` belongs in `CARRY`). Send the swing first and ask after: a question before it can lose it.
  - **A question or a roll that a function waits on holds the turn** (`ui/hold_turn.gd`, 2026-12-25): turning the
    phone frees the sheet, and what it was awaiting went with it (a save counted as Keep, a point spent for nothing, an
    attack never sent). `HoldTurn.by(window)` for a window of its own, `HoldTurn.start(self)` … `let_go` round a longer
    wait: `main.gd _turn_later` makes the new screen once they are gone. A new awaited window needs one of the two.
  - **Counting:** an area spell's range uses the table's count (a diagonal step is one square,
    `core/area.gd feet_from`); a Large body takes each square's step round walls; a dragged token
    stays on the grid.

---

## 8. The wizard (AI helper)

- **Links** (`core/agent_prefs.gd` kinds):
  - `claude`: Claude Code's ACP adapter on a computer (`core/acp_link.gd`)
  - `acp`: another ACP agent's command
  - `api`: an API key (Anthropic or any OpenAI-compatible API, `core/api_link.gd`); works on
    phones
  - `relay`: through the owner's computer, over Tailscale (`core/plasma_link.gd`)
  - The free ways: Google Gemini keys, and OpenRouter with a PKCE login in the browser
    (`core/free_keys.gd`, `core/free_login.gd`, `ui/free_wizard.gd`).
- **Tools** (`core/agent_tools.gd`): sheet, details, roll, check, notes, srd_items, rules_lookup,
  propose_change, change_status, voice, fill_in_guide, optional web search and fetch. The DM's
  wizard has a list of its own (`core/dm_tools.gd`: table, map, party, monster, roll, do…); each
  side's tools are refused to the other (`Tools.list_for`).
- **The DM's wizard acts** (`core/dm_do.gd`, 2026-12-22; the owner: "be able to do honestly anything
  that the DM can do"). One tool, `do`: a list of steps (STEPS: monsters, damage, saves, turns,
  doors, fog, NPCs…), told by the part of the night, so a small model reads a short list. A new
  thing the DM can do gets a step there, not a tool of its own.
  - It shows as **a plan to tick** (`ui/ask_chat.gd _plan_card`), its new monsters as ghosts on the
    map (`ui/map_view.gd _draw_ghosts`: drag one to move it). One button does it, one Undo takes it
    back. One bad step and nothing is asked: the wizard hears which, and why.
  - **"Wizard asks before doing"** in the map's ••• is the DM's switch (`display.wizard_asks`, on to
    begin with). Off: done at once, with Undo. After reading a web page it always asks
    (`desk.read_web`): a page's words must never act at the table.
  - **A player's sheet is never touched by it.** Damage, healing and saves go to the player's device
    as the DM's own cards do, and the player answers there.
  - A step that Undo can't take back (a note sent, a save asked, a fight's end) says `stays: true`. What
    stayed is in `p.stayed`, and Undo says so (`undone_text`): never "Undone" for something that wasn't.
  - The map it reads and acts on is the one **the DM looks at**, which can be another than the players' (it's
    told so). No fight starts on a map that isn't the table's: `map_view.fight_elsewhere()`, for the DM's own
    Start fight too, with "Show to the table" beside it.
  - What it sends the players hides the same things the DM's cards hide (a save's DC, `hide_dc`).
- **Fill-ins** (`core/fill_in.gd`, `ui/fill_card.gd`): the wizard writes a feature, feat or spell from
  a book in the app's own format, as a `fill_in` change (the level-up window's "From the wizard",
  and "Fill in with the wizard" on anything with no text). The owner's line (2026-12-12): read the
  web, then "our own words while keeping the numbers and math the same so that the app can read
  and use them". So:
  - a spell's fields say what it DOES too (2026-12-26, `_does`): `on_fail`, `on_save`, `damage.when`, `teleport`,
    `healing_per_slot`, `add_modifier`. They're kept on the spell (`sc`, `onSave`, `damageWhen`, `jump`…): read a spell's
    condition or teleport with `InApp.save_cond_in(sp, year)` and `teleport_in(sp)`, not by its name;
  - a mix of those fields the app can't do is turned down with why, and the card never says more than a cast does. A new
    field or mix gets a CAST in `tests/wizard_casts_check.gd`, not only a look at the entry (the review, 2026-12-26: 40
    checks passed while eight mixes did something else at the table). A save after a hit (`SrdSpells.saves_after`: an
    attack with a save, a smite, `on_save: all`) is words on the DM's card: nothing goes on by itself;
  - the source must be a page the wizard read through the app (`desk.pages`; the relay's own web
    is taken as given), and the sheet says "This information came from <site>", written by the app;
  - a text sharing 8 words in a row with that page is turned down (`COPY_RUN`);
  - the numbers go in fields the app runs: modifiers from the catalogue in `FillIn.mod_error` and
    `FillIn.guide`, a counter with the same name, a spell's damage, save and area. Nothing reads
    numbers from a feature's text;
  - a feature or spell with its own text (D&D Beyond's, the free rules') is never written over;
  - any site may be read (the owner allows wikidot, named on the sheet). Nothing in the code
    points the wizard at a site, and 5etools stays skipped (`core/web.gd`).
- **A change of race** (`core/species_op.gd`, the wizard's `species` change; characters made in the
  app only): `Maker.change_species` takes the old species' things off and puts the new one's on. A
  free one goes by name; a book's comes with its traits, each checked and built as a fill-in, and
  is kept in the character's `made.own_species`. `AgentDesk.understood` reads a wizard's near misses
  (`type` for `kind`, `set_race`), and after a change that only wrote a note the wizard is told the
  sheet itself is as it was: a free one once wrote a note and said the race was changed.
- **Local agents get no built-in tools** (no files, shell or web). They get only the app's tools,
  served by `core/mcp_http.gd` on 127.0.0.1 with a random token.
- **Long chats get a journal entry, then a fresh chat** (`core/agent_journal.gd`), so they stay
  cheap and quick. Answers can be read aloud (`core/agent_voice.gd`).

---

## 9. Testing

- **`tests/all.sh`** runs every headless check in parallel (`tests/all.sh move hit` runs only
  those). Each check gets its own temp `HOME`, `XDG_*`, `CC_AGENT_CFG` and `CC_AGENT_FILES`, so
  it never touches the real app's characters, settings, keys or Documents. Run it before every
  commit: every check that ran must pass (skipped ones say why), judged on `all.sh`'s own exit
  status (section 12). There are 285 checks now (the `CMD[...]` lines of `tests/all.sh`;
  `maker` is eight of them, parts of one long check: a new part goes in its `for` line), and a run takes
  two and a half minutes on the owner's laptop (longer with helpers at work: their
  runs and yours share one memory limit, so it waits for room; "exit 137" is a check the kernel killed: run that one again). The longest start first: a slow new one goes in that list.
  A script error in a check's log fails it too: it ends the function it's in, so the rest never runs
  and "0 failed" says nothing (2026-12-22).
- **Table checks shift every port by `CC_TABLE_PORTS`**, a negative number in `all.sh` (about
  -18880 to -19900: 20,000 down, below the ports Linux lends to outgoing connections, which a
  browser once held). A test once joined the owner's live table, so never run a table check
  without it.
- **Two-device checks** start a host and a guest on 127.0.0.1 (`CC_TABLE_ASK`).
- **The test character.** The owner's is a D&D Beyond download kept out of the repo
  (`../samples/`: book text and account details), so use one of your own:
  `CC_SAMPLE=<file> tests/all.sh`. The file can be the app's own (import your character in the
  app by link or PDF, then take `<id>.dndv.json` from its characters folder: on Windows
  `%APPDATA%\Godot\app_userdata\Character Companion\characters\`, on Linux
  `~/.local/share/godot/app_userdata/Character Companion/characters/`) or D&D Beyond's JSON.
  `tests/test_char.gd` reads either. With it, all but 9 of the checks run. The other 9 test the
  owner's character's own features and numbers, or D&D Beyond's PDFs, and say "skip" with the
  reason. Without any character, 140 run. (Counted from the `NEED` lists in `all.sh`.)
- **What you need:** `godot` (4.8) on the PATH, and bash (Linux, macOS, or Git Bash or WSL on
  Windows). In a fresh copy, run `godot --headless --path . --import` once first, so the fonts
  and pictures are imported.
- **`tests/render_*.gd`** make pictures of screens and need a window (or an offscreen X server
  when the screen is locked). Use them for the option pictures and to check a change looks right.
  "Lambda capture freed" errors in renders come from the render scripts and are harmless.
- **`*_live.gd`** checks use the internet or a real agent account. Run them only when asked.
- **A fix gets a check that fails without it.** Put the old code back and run the check: commit
  messages say "each failing without its fix". A check that passes on the old code tests nothing
  (2026-12-14: `map_notes_check` had no note left to press). A rule the SRD check found wrong goes
  in `tests/srd_fixes_check.gd`. A new check needs its line in `tests/all.sh` (and a `NEED` entry if
  it needs a character) and its `.uid`. A check's presses go through the window in the root's own
  units: the window's are stretched, and a press once landed beside the note it aimed at.
- **Clean up** after tests: temp folders, background processes. `all.sh` removes its own.

---

## 10. Builds and releases

- **Export presets** (`export_presets.cfg`): Android (`dev.dndabove.companion`), Linux and
  Windows. Builds go to `../build/`, outside the repo. They pack `*.json`, `fonts/*.txt` and
  `CREDITS.md`, and leave out `tests/` and `tools/`. The Android signing details live in
  `.godot/`, which isn't committed.
- **`build_stamp.json`** holds the build's date and time, written at build time and committed with
  it. Settings shows it, and the update check compares it. Each build is a commit of its own that
  changes only this file ("Build 2026-12-17 19:27"), so the log shows what a build holds. Builds are
  Godot 4.8 since f339be5 (2026-12-13).
- **Releases** on GitHub are tagged `build-YYYY-MM-DD-HHMM`, with fixed file names
  (`CharacterCompanion.apk`, `CharacterCompanion-Windows.zip`, `CharacterCompanion-Linux.zip`),
  so `releases/latest/download/<name>` always works. `core/update.gd` checks for a newer one
  as the app opens or comes back, as a table is joined and every half hour (10 minutes apart at least).
  `ui/update_bar.gd` says so over every screen, in the builds from 2027-01-02 on: an older app looks twice a day
  and says it on the character list only, so the release before the first game with the bar is still told by hand.
  The bar takes its own room: `main.gd`'s screen moves down by it. A pop-up over the whole window has to mind it itself:
  its middle with `K.full_room`, its height from `K.room(self)`, its top from `K.top_room` (`tests/under_bar_check.gd`).
- **Apps of another version can't share a table** (`VERSION` in `core/table_net.gd`; 9 since 2027-01-02). Raise it in
  any release that changes what happens at a table, and say in the notes that the host and the DM update first (the
  owner, 2027-01-01, on turning old apps away: "yes, please yes").
- **Android:** the app never asks to install apps itself (no `REQUEST_INSTALL_PACKAGES`, which
  Play Protect flags). The APK downloads to Download/ and the player taps it. It does ask for "All
  files access" (`manage_external_storage`), for the copies of characters (section 5). **Never
  install your own build over a player's app:** it's signed with a different key, so Android asks
  to uninstall the app first, and the characters on it can be lost. Use the desktop build.
- **Windows** builds aren't signed (SmartScreen warns once).
- **Public releases never contain `samples/` or `packs/`.** The owner's own devices get local
  builds with the wizard pack.

---

## 11. Code conventions

- **Indentation:** GDScript with tabs, `preload` constants for other scripts (`const K :=
  preload("res://ui/kit.gd")`, `Play`, `Themes`, `TargetPick`…).
- **Static functions** for pure logic, which tests can call without a scene.
- **A header comment on every file** says what it is, why, and which of the owner's picks it
  follows, with their words and the date. Keep these up to date when you change a file's job.
- **Comments say why**, in plain sentences. Example: "q.foe_id is me, whose reach it is: aimed
  there, the 2026-12-11 test's opportunity attack went at Kheldar himself". The past bug is the
  reason the line exists.
- **`.uid` files are committed** with their scripts (Godot 4.4+). A new script without its `.uid`
  gets one at the next import, so commit it then.
- **Numbers from JSON are floats** (a saved `2` comes back `2.0`), in files and in table messages.
  Compare with `int()`, and show with `U.ns(v)` (`core/util.gd`, no ".0").
- **Test hooks are environment variables** starting with `CC_` (`CC_TABLE_PORTS`, `CC_TABLE_CFG`,
  `CC_HISTORY_DIR`, `CC_AGENT_CFG`, …), never test-only branches in the UI.
- **Commit messages** say what changed for the player, in plain words. A fix's says which rule or
  review it answers and which check fails without it.

---

## 12. Traps we've already fallen into

- **`K.on_tap` sets `MOUSE_FILTER_PASS`,** so a button inside a tappable row fires both. Set
  `mouse_filter = STOP` on the inner one **after** calling `on_tap`.
- **Draw order on the map matters:** the reach area is drawn before the walls, so walls stay on
  top. Reach areas follow the reachable squares' edge, not a rectangle.
- **A guest's view of tokens is the host's copy.** Change a token through `table_net`, never only
  locally.
- **A DM at someone else's table is a second device.** It sends the map up and gets it back from
  the host, so whatever the host rebuilds or drops, the DM's device must keep: the host once dropped
  a new NPC token's `npc` and an encounter's mark, and a DM's loot tables went out to the players.
  Try each DM feature as a guest too. An erased key isn't sent, so the host kept the old stat
  block's HP (2026-12-15): send the new value.
- **The two maps are two copies.** The upright phone's `ui/map_still.gd` repeats what
  `ui/map_view.gd` does for tokens: on 2026-12-16 it showed initials, not faces, and a dead player
  looked alive; on 2026-12-17 it counted range its old way. Change both, or the shared function
  (`core/area.gd feet_from`). Until 2026-12-26 a move on the upright phone never asked for opportunity
  attacks: who may make one is `core/opp.gd` now, for both. A monster's attack is still rolled on the
  sideways map only (`ui/dm_card.gd`), so an upright DM's pick waits on `ui/opp_card.gd` for the turn.
- **A closed pad that keeps the cost** or still sends a value turned up again and again on
  2026-12-17 (a spell's to-hit pad, Find Steed's attack, a thrown net, a buff's "who?"). Section 3.
- **A press can land on something you can't see.** A transparent control still takes a press: a
  note's words, a card still flying in (a familiar's note), a label in the bar's empty middle. A card
  that is only words lets presses through (`_let_through`); one not yet shown takes none (`_hush`),
  so don't start its fade-in from `_ready`.
- **Android:**
  - It pauses the app in the background, so nothing runs there; send "away" first.
  - Use the multicast lock for discovery.
  - Write only to Documents or Download.
  - The keyboard covers the bottom of the screen: lift panels with text boxes by `K.keyboard(self)`, never
    `DisplayServer.virtual_keyboard_get_height()` itself. Coming back from another app with its keyboard
    up, Godot 4.8 keeps that keyboard's height, and every pop-up stood half a screen up (2026-12-22).
  - A phone held upright has no live map, only `ui/map_still.gd`.
  - Android 16 sends each Back twice in one frame (the tablet's 15 sends one): each handler takes the
    first (`BackRule.once`).
  - Coming back to the app runs your code inside a notification: a redraw done then once left the
    list grey. Defer it (`call_deferred`).
  - A phone's Display size setting changes the dots per inch it reports, so don't measure inches
    from them: use `U.is_tablet`.
  - A new install can't write over an old install's files in Documents: use the app's own folder
    (`write_received`).
- **Windows:** no `:` in file names. Paths come from `OS.get_system_dir`.
- **`Edition.lock` is a static var** for the whole device while at a locked table. Use
  `Edition.own(ch)` for the sheet's own edition.
- **Godot in the Android emulator** needs `-gpu host`; with software rendering the screen stays
  grey.
- **Big files:** search before adding. Most things you need already exist (`_token_index`,
  `table_token`, `my_target`, `aim_my_token`, `sheet_for`, `players`, `device_here`…).
- **Rolls:** don't add a second d20 path. Use `Play.roll_d20`, or `_d20` on the sheet, so
  advantage, exhaustion, real dice, sounds and History all keep working.
- **A sheet's `rebuild()` (through `_changed()`) frees all its children:** its overlay with any
  open window, and its timers. While a window stays open, save with `_changed_quiet()` and redraw
  when it closes (`ui/level_up.gd`). Make a timer again in `rebuild()`, or check it's still valid.
- **The SRD data from 5e-bits and Open5e can be wrong:** the 2014 Warlock's invocations were off by
  one at levels 4 and 6 (D&D Beyond showed 2 at level 4); a monster's AC came from the first armour
  entry; a spell's higher-level dice were missing. Check a number against a real character or the
  SRD's text; fix it in the builder (`tools/srd_classes.py` FIX, the `FIXES` of `tools/srd_spells.py`
  and `tools/srd_monsters.py`), not only in the JSON.
- **Numbers from JSON are floats.** A round saved as `2` came back `2.0`, so the DM's "+1 attack"
  never reached a phone, and charges spent in the app came back as `0.0` after a Refresh. Compare
  with `int()`, and show with `U.ns()` (2026-12-14 and 2026-12-17).
- **A lambda keeps a local's value from when it was made.** In `var b = null` then
  `b = make(func(): use(b))`, `use` gets null: the DM's Dock ▾ never knew its own button, so its menu
  opened at the map's top left (2026-12-20). Hand it over through an array (`ui/dm_dock.gd` `strip`).
- **Caches keyed too narrowly.** The turn's attack count was cached by character id alone, so a level
  up to 5 in the middle of a session kept one attack. Key a cache on everything the value depends on.
- **Commit on `all.sh`'s own exit status,** never on its output piped through `grep` or `tail`: the
  pipe's status is `tail`'s, so a failing check still commits (2026-12-13: `cc0011d` went in with
  `dm_column` failing). Write `tests/all.sh > /tmp/x.log 2>&1 && git commit …`, then read the log.
- **A check run straight from `godot` uses the app's own data and wizard:** a tap on "Fill in with
  the wizard" sent a real question to the laptop's wizard and left a chat folder in user://
  (2026-12-12). Run checks through `tests/all.sh <name>`, which gives each its own HOME and
  `CC_AGENT_CFG`; a check that taps the wizard refuses to run without them. If you must run one by
  hand, set `HOME`, `XDG_DATA_HOME` and `XDG_CONFIG_HOME` to folders inside `/tmp` first (and
  `CC_AGENT_CFG`, `CC_AGENT_FILES`; a table check also `CC_TABLE_PORTS`), as `all.sh` does. Without
  them a check writes into the real `user://` and Documents: one put a guest's map in the real
  Documents (2026-12-10), and a review's check overwrote the real `dm.json` (2026-12-15).

---

## 13. Outside this repo (the owner has them; you may not)

- `../docs/`: the design document (from when the plan was a Kotlin app; Godot replaced it, but
  the legal ground rules and engine maths still hold), the character format, play together, and
  agent tools notes.
- `../mockups/shots/app/`: every option picture the comments cite.
- `../TASKLIST.md`: the to-do list. What waits for Saturday is marked "SATURDAY" with its date.
- `../viewer/index.html`: the HTML viewer that `engine.gd` and `import_ddb.gd` were ported from.
- `../samples/`: test characters.

The README's "Where things are" lists every file and what it's for. Where it and this file differ,
the code is right: fix both.

---

## 14. What's next (as of 2026-12-22)

### The handover: our own character creator

**The owner's next big project,** ahead of furniture on maps and the one-shot (both in the to-do
list). The first thing the players asked on the first night was "how do I make a char?", and several
don't want to pay for D&D Beyond. Its import stays, but nobody should need it. No game on Friday
2026-12-25, so there's no freeze that week.

**Where it is (2026-12-22): the quick character is built.** Add a character › Make a character
(`ui/make_quick.gd`; the owner's pick, A with C's help, `mockups/shots/app/creator-quick-options.jpg`):
a class, a species and a name on one page, then who you got, with every line to change.

- `core/maker.gd` makes the character: choices in, a whole one out, either year, any level. What the
  player doesn't pick, `fill` does. The choices stay in `ch.made`, and changing one makes it again.
- `core/steer.gd` is Help me pick: a player's own words or taps to the classes that fit, with no
  wizard and no internet. A new wish is a row in `WISHES`; try sentences in `tests/steer_check.gd`.
- `data/srd_origins.json` is written by `tools/srd_origins.py`, which stops at anything that isn't in
  the SRD's text. Change the tool, never the JSON.
- A made character's bonuses are `modifiers` the maker writes. A class feature that adds a number or a
  use goes in `class_mods` or `class_uses` there, and a level-up brings it (`LevelUp.apply` calls `grow`).
- **Next:** builds (the first question, Tabletop Builds or a pasted link, a plan the level-up follows:
  `mockups/shots/app/creator-build-flow.jpg`) and "Add from rulebooks". The second class at a
  level-up is in (`core/multiclass.gd`); still needed: pickers for a level's choices, and what a book's
  feat does. The to-do list has the owner's words.
- **Not there yet:** the class faces are tokens standing in. "Try the sample" is still the old one.

**If you're the owner's new chat:** you lead the development now. Read this file, then "Our own
character creator" in `../TASKLIST.md`, then the project's journal. You commit straight to
`friday-prep` and push, once `tests/all.sh` exits 0 (the pull requests in AGENTS.md are for
everyone else). Another agent compares the app with the SRD every night, so stay on the creator.

**The order it was built in** (1 to 3 done, 4 for the quick character):

1. **Pictures of 3 or 4 designs,** with your pick, before any screen is built. They're for someone
   new to D&D, on a phone. The owner picks or combines them.
2. **The data:** species and backgrounds for both years, and each class's level 1 choices. A tool in
   `tools/` writes the JSON, and a check compares it with the SRD's text.
3. **The maker,** in `core/` with no screen: choices in, a character out. Its check makes the four
   level 5 examples: a Human Wizard (Evocation), a Half-Orc Barbarian (Berserker), a Tiefling
   Warlock (Fiend) and a Halfling Rogue (Thief). They then become "Try the sample".
4. **The screens.** "Make a character" comes first in Add a character (`ui/roster.gd show_add`) and
   on the empty list. The tour's "add" step (`ui/tour.gd`) names only D&D Beyond, so change it too.

**What's there to build on:**

| What | Where |
|---|---|
| 12 classes, levels 1 to 20, one subclass each, both years; feats (1 for 2014, 17 for 2024) | `data/srd_classes.json`. `levels[0]` is null, so a level is its own index |
| Going up a level: hit points, slots, features, a feat | `core/level_up.gd` (`plan`, `apply`, `undo`) |
| The feats a level offers | `core/level_up.gd` `feats` (every one they qualify for, boons first at 19), `feats_missed` (the "Not yet" line), `lacks` (a feat's `needs`), `feat_cap` (30 only by a boon). `core/maker.gd` `level_feat` makes an origin feat or a fighting style work, `feat_asks` is Skilled's three skills. Needs and repeats come from `tools/srd_classes.py --needs` |
| A second class at a level-up: the 13s, what it trains you in, what isn't gained twice | `core/multiclass.gd` |
| A build: the plan kept on the character (`ch.build`), its check (allowed, weak, from a book), what's left of it | `core/build_plan.gd`, its page `ui/make_build.gd`; the level-up follows it, `ui/level_up.gd` `_by_plan` |
| Reading a build from a page: Tabletop Builds' own list (read from its menu, none shipped), what of a page the wizard gets, its answer | `core/build_page.gd`; the fetching and the wizard's own chat with no tools and no character, `core/page_reader.gd`. Real pages: `tests/build_page_live.gd` |
| The wizard reading pages (a build, something from a book) | `core/page_reader.gd` (one question, its answer), `core/page_helper.gd` (ONE agent on the computer for all of them: a fresh chat in the same tab every 5, the tab closed when its window goes or after 2 minutes; an API key gets an empty chat each time). **Never open a chat per question through Plasma LLM: each is a tab and an agent that stay** (51 of them, 12 GB, 2026-12-22). `core/plasma_link.gd` `leave()` closes the tab; `sameTab` only once the link has a tab, or it takes the one in front on the laptop. Check: `page_helper` |
| What the free rules don't have, from the player's own book: a race, a background, a subclass, a feat | `core/my_pages.gd` ("Your pages": the links they pasted, with the names on each and none of the page's words, `user://my_pages.json`; the app itself never names a site for these), `core/my_book.gd` (the list on this device, `user://my_book.json`, copied with `my_pages.json` beside the characters' backups by `core/backup.gd` `keep_file` and offered back with them; joined after the free ones in `core/maker.gd` and `core/level_up.gd data`, so they work the same; a character carries what it uses), `core/book_page.gd` (what the reader is told, the draft, the entry), `ui/my_book.gd` (the page), `ui/page_ask.gd` (shared with Follow a build). A page that only lists names: its same-site links are numbered in what the wizard gets (`cut`), and each ticked one's own page is opened (`_open_it`, the next one's fetched ahead). Several ticked: one list that fills in as they're read (`_list_page`, the user's pick A of `mockups/shots/app/book-all-options.jpg`), each row redrawn on its own (`_list_touch`); only what's ticked, read and right as it is (`_addable`, `_why_not`) goes in, in one tap, while the rest are still read; a late answer after Stop changes nothing (`_read_it` checks the row is still being read). Back, or the app closing, keeps the list for later (`Pages.keep_list`, `user://book_list.json`: the drafts and ticks, not the page's words, fetched again for the rest) one for each page, 8 at most, and the first page shows them as "Not finished" (`_unfinished`, `_list_back`); Done asks about what's ticked and not added, the ones that need a look too (`_unadded_win`). Never ship an entry, never name or suggest a site there, and keep tests to made-up ones. Real pages: `tests/book_page_live.gd` (`list URL "Names"` goes through the app's own page) |
| The choices inside a level (Expertise, a style, an order, invocations, Metamagic): what can be picked, and the app's own pick | `core/maker.gd` `asks`, `choice.picks` of `core/level_up.gd` `apply`. A choice inside another's pick (a Pact of the Tome's cantrips): `_inside`, so `asks` needs the level's `picks` so far |
| What an invocation or a pact asks for, and what the app runs of it (a spell at will, once with a slot, a bonus) | `core/invocations.gd`; the words in `data/srd_origins.json` by `tools/srd_origins.py`. Its spell is a row of its own (`apart`), and `uses.with: "pact"` means each use takes a pact slot too (`core/play.gd` `_slots_now`) |
| An option given up for another at a level-up (an invocation, 2024's Metamagic, a 2024 fighter's style): what goes, what comes, and back again | `core/swap_option.gd`; the level's record keeps it (`swap`, with what came off in `took`, and which of the record's entries are its own in `put`). With a feat at the same level, ask it about `Swap.beside(ch, rec)`, not `ch`, or the feat's things are offered twice |
| Spells by class, and how many | `core/spell_list.gd`, `ui/spell_add.gd` |
| Weapons, armour and gear | `core/srd_items.gd` |
| Every number on the sheet | `core/engine.gd` |
| A whole character made from plain values: the shape to copy | `core/import_pdf.gd` `convert`, `_mod` |

**What's missing:** the choices inside a feature when a level is taken (the maker picks a made
character's by itself), and another class at a level up.

**Know this** (checked 2026-12-21):

- **The engine reads bonuses from `modifiers`,** which D&D Beyond's import brings. A made character
  has none until the maker writes them: species traits, proficiencies, saves, Unarmored Defense.
- **The 2014 free rules don't say how to make ability scores.** The 2024 ones do: the standard
  array, 4d6 dropping the lowest, and 27 points. Use that text for both years.
- **What the free rules hold.** 2014: nine races, and one background (Acolyte) with "Customizing a
  Background". 2024: nine species, and four backgrounds (Acolyte, Criminal, Sage, Soldier). Anything
  else a player types in from their own book, and it stays in their files (section 2).
- **2014 subclasses don't all start at level 3:** Cleric, Sorcerer and Warlock choose at 1, Druid
  and Wizard at 2. In 2024 everyone chooses at 3.
- **Some class features aren't in the code yet:** Sneak Attack, Evasion, Improved Critical and Brutal
  Critical (Martial Arts came on 2026-12-22). The example Rogue needs Sneak Attack. A missing SRD rule
  may go in on any day, freeze or not.
- **The SRD's text** is outside this repo, in `~/.local/share/dndabove-work/srd`. The 5.1 file has
  tabs and odd spaces between its words: turn every run of white space into one space before you
  search it, or you'll wrongly find nothing.

### Still open

- **Not tried on real devices:** the three fixes in Build 2026-12-21 22:52 (one creature a square,
  an enemy's HP only in the DM's History, a beaten enemy off the map still giving XP and loot), and
  what "Still to try" at the top of the to-do list names.
- **Fixed after that build, so it goes out with the next one:** when one attack earned two dice skins,
  the second's card and History line never came (`ui/dice_hand.gd then`).
- **Not reproduced from the game of 2026-12-18:** Shield of Faith staying after a failed save, and
  two bonus actions in one turn.
- **After the creator:** furniture and objects on maps, with a fire that brings its light; then the
  one-shot made from the wand's map. Pictures first for both.
- **Waiting since last week:** the DM's game clock, 2014
  monsters' riders, and costly spell materials. Check the code before starting one.

The to-do list has the rest.
