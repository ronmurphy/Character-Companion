# The 3D view: a brief

Gabe's job for his week with Codex (from 2026-12-18; see "Working from your own copy, without git"
in [AGENTS.md](../AGENTS.md)): a 3D view of the battle map. **A renderer:** it shows what the 2D map
shows, in 3D. Controls for it (moving the camera, tapping a token) are fine to add too. The 2D map
stays the default and works as it does now.

How it's built is up to you. What follows is what the code gives you, and what keeps the
comparison and the merge easy afterwards.

## Keep it in its own files

- New files for the 3D view, for example `ui/map_view_3d.gd`, and shaders in `ui/fx/`.
- In `ui/map_view.gd` (the 2D map, about 5,700 lines), change only a few lines: a switch on the
  map's bar to turn the 3D view on and off, and the calls that tell it something changed. Don't
  rearrange the file.
- Make the 3D view only when it's switched on, and free it (or stop it) when the 2D map is back.

## What to read

Everything is in the map's record, `current()` in `ui/map_view.gd`. Read it; don't change it.

- **The picture:** the map is a picture (about 2048 px), already loaded as `_tex`. It can be the
  floor.
- **The grid:** `rec.grid` is `{x, y, w, h}`, the first square's corner and one square's size, as
  fractions of the picture's width and height. `_grid()` turns them into pixels.
- **Tokens:** `rec.tokens` (`_tokens()`), each a Dictionary: `id`, `name`, `c` and `r` (its top-left
  square), `color`, `art` (a monster's picture), `frame`, `owner`, `me` (this screen's own), `hp`,
  `hp_max`, and more. `_span(tk)` is how many squares it covers on a side (a Large one 2).
  `_draw_token()` shows how the 2D map draws one, a player's picture included.
- **Walls, doors, windows and rooms:** `rec.walls` and `rec.rooms`. Their format is at the top of
  `core/walls.gd`: a wall runs from `a` to `b`, in squares, and `k` is "wall", "door" or "window",
  with `open` for a door.
- **Light and fog:** `Walls.place(rec)` is the place's own light ("day", "dim" or "dark");
  `Walls.lights_of(rec)` are the lights on the map; `Walls.token_light(tk)` is a token carrying one;
  `Walls.fog_on(rec)` says the fog is on. The 2D map's shading is in `ui/fx/map_shade.gd`.
- **The order things are drawn in 2D:** `_draw_map_inner()`, which is the list of everything the
  map shows (reach, walls, tokens, lights, auras, names, targets, the ruler, effects).

## When it changes

- This screen's own change: `_changed()` in `ui/map_view.gd`.
- The map built again: `refresh()` and `_refresh_body()`.
- Another screen's change (a player moved, the DM opened a door): `TableNet`'s `map_changed`
  signal (`core/table_net.gd`).

## Show each screen only what it may see

This matters most. The 2D map hides things from players, and the 3D view must hide the same
things:

- A monster under the fog or in the dark isn't drawn for a player: `_fog_hides(i)`. The DM sees it
  dimmed: `_unseen(i)`.
- An invisible creature is drawn faded: `_invisible(tk)`.
- Only the DM's screen draws the walls (`_dm_here()`); players see only the doors
  (`MapShade.draw_doors`, in `_draw_walls()`) and the walls in the picture. Raised walls on a
  player's screen would show the shape of rooms they haven't found, so only show them where the
  fog has lifted, or not at all.
- The DM's own lists (`roster`, `encounters`, `loot`, `npcs`, `dm_notes`) never show on a player's
  screen.

## Don't change

- The map record's format, the save files, or the messages in `core/table_net.gd`. The host's
  screen is the authority for the map. If you add controls that move a token, call the same
  functions a tap on the 2D map does, so every screen stays in step.
- The renderer in `project.godot`: it's **Compatibility** (`gl_compatibility`) on every platform,
  for the phones. It has no SDFGI, SSAO or volumetric fog, and few lights per object. Build within
  that.

## Phones and tablets

- Draw again only when something changed, not every frame, so a tablet's battery lasts a game.
- Try it at phone size: a window about 400 × 850, upright and sideways.
- Big maps: one floor picture and simple meshes. Token pictures standing up (billboards) or on
  bases are cheap.

## Art

Our own only (MUST_KNOW.md, section 2): meshes made in code (boxes, cylinders, planes) or made by
you, and the token pictures already in `art/`. No models, textures or shaders from other games or
apps. If you want to use anything else, ask the owner first and add it to `CREDITS.md`.

## A check

Add a check that builds the 3D view from a made-up map record without a window (`godot --headless`),
then checks that the tokens are placed and that a hidden monster isn't made for a player's screen.
Put it in `tests/` and add it to `tests/all.sh` the way the others are added (a `CMD[...]` line).

## An earlier try

The owner's other agent made a first try on 2026-12-09: a tilted "Iso" view and a first-person
view, in `ui/map_view_3d.gd`, with token pictures standing up and a 2D / Iso / 1st switch on the
map's bar. If the owner gives it to you, use what helps. Its code is older than this, so its hooks
into `ui/map_view.gd` would need redoing.

## In your log

As for every change: write it in `CHANGES-<your name>.md`. For choices people will see (the camera's
angle, how it moves, how the switch looks), write down the options you weighed: the owner picks at
the merge.
