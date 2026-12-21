# 3D dice: what we could build on (research, 2026-12-20)

The user, 2026-12-20: "instead of us making our own 3d dice (they could roll on the map table? or we
could make a "tray" tab in the sheet for the players?) … search for godot MIT or such licence 3d dice
roller (textures, etc) and then do mock-ups, the DM may want to use this too".

Licences were read from each repo's LICENSE (GitHub API) or the store page. The app is published, so
only MIT / BSD / Zlib / Apache / CC0 / CC-BY will do; nothing GPL, NC, SA or without a licence.

## Godot rollers

1. **PSCactux/godot-dice** (https://github.com/PSCactux/godot-dice): MIT, Godot 4.7, GDScript only,
   Jolt physics. d4 d6 d8 d10 d12 d20, the shapes and the numbers made in code (no outside art). The
   physics decides the face (read after it settles). One commit (2026-10-05), not tried on Android:
   cut its 4096 shadows and the per-face labels for phones. The best base. A d% die: a d10 labelled
   00–90.
2. **dl-devworks/dice-3d** (https://github.com/dl-devworks/dice-3d): CC0, Godot 4.7+, GDScript.
   d6 and d20 only. Its DiceCinematicRoller3D lands on a result chosen first (animated, no physics).
   v0.1.0, "unstable", partly AI-written. Worth reading for the chosen-result animation.
3. **timothy-username/Dice**: MIT code only; it ships uncredited art and fonts. A reference, no
   assets taken.
4. JavaScript, for the "land on a chosen number" method: **byWulf/threejs-dice** (MIT, its
   prepareValues renumbers the faces after a hidden run) and **3d-dice/dice-box-threejs** (MIT, with
   a d100).

Not usable: vokimon/godot-dice-roller (AGPL-3.0), Qubus0/diceRoller (GPL-3.0),
kucukkanat/dice-roller-godot (LGPL-3.0), owlbear-rodeo/dice (GPL-3.0). These have no licence:
A31Nesta/OptiDice, timjklein36/godot-3d-dice, Demborg/rollTheDice, Ggross98/Godot-DiceRoller (also C#).

## Dice art on its own

- **tse-wei-chen/PolyhedralDice**: CC0, glTF D4–D20 and percentile D10, modelled gold numbers (~8.4k
  triangles a d20). The faces are matched to their numbers by hand.
- **3d-dice/dice-themes**: MIT, a .blend with textures d4–d100 (skip the brand-named themes).
- Sketchfab CC-BY sets ("DnD Dice Set" by Logan S., "RPG Dice Set" by ghosted) need a credit.
  OpenGameArt's CC0 sets weren't verified (the site blocked the fetch).

## The pick, and how the result is shared

Build on PSCactux/godot-dice. The app rolls its own numbers and shares them at the table, so the dice
must land on the app's number: **recorded throws**. Real physics throws are recorded ahead (each die's
path and the face it landed on). The app replays one, after turning the die's model by one of its
own symmetries so the wanted number is on the face that lands up (the collision shape is the same).
Every device then shows the same throw from (result, recording), and phones run no physics.
Fallback: dice-3d's animated roll (simpler, less real).

Risks: one author and one commit, not tried on Android; dice bumping each other make recording harder.
Next: mock-ups (on the map table, a Tray tab on the sheet, the DM's view), pictures first.
