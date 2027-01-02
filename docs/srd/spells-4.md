# Spells: level 4

SRD 5.1 (2014) pages 105–194; SRD 5.2.1 (2024) pages 107–175. Read 2026-12-25, both years side by side: 31 spells in
2014, 34 in 2024. The class lists (2014 p. 105–112, 2024 by each spell's own line) match `data/srd_spells.json`
for every spell of the level, both years. Every sentence of the app's text was looked up in the PDFs by a script.
The states are those of [srd-reading.md](../srd-reading.md).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Arcane Eye | p. 118; an action moves it | p. 110; a bonus action, invulnerable | Concentration, the words | | at the table |
| Aura of Life | – | p. 111; 30 ft: resistance to necrotic, maximum can't drop, 1 HP at 0 as a turn starts | On each one picked within 30 ft: resistance to necrotic; a turn begun at 0 hit points gives 1 (`core/table_net.gd _lifted`), not more than 30 ft from the caster's token. The maximum that can't drop: words | spells_mid | **fixed** |
| Banishment | p. 120; 60 ft, CHA, one more a slot level; not incapacitated on its home plane | p. 112; 30 ft, demiplane, five kinds don't return | `data/in_app.json` save_cond: Incapacitated until concentration ends; its token stays on the map | srd_saves, srd_inspire | right |
| Black Tentacles | p. 121; DEX as it enters or starts a turn there; one already held takes 3d6, no save | p. 113; STR at the cast, entering, ending a turn | in_app save_cond, 20-ft square; 2014's held one takes the 3d6 with no save (`ui/sheet.gd roll_later`) | srd_area, spells_mid | **fixed** |
| Blight | p. 122; 8d8, not undead or constructs, plants at the most | p. 113; plants fail | `core/save_edge.gd` KINDS | srd_kinds | right |
| Charm Monster | – | p. 115; WIS, advantage in a fight, ends when you or allies damage it | Charmed, one more a slot level; damage ends it (`wake`), anyone's. A 2024 dryad's lasts 24 hours | srd_kinds, spells_mid, duet30_char | **fixed** |
| Compulsion | p. 126; those who can't be charmed succeed | p. 117; Charmed | in_app save_cond, up to 12 picked | srd_kinds | right |
| Confusion | p. 127; 10 ft radius, 5 more a slot level; no reactions | p. 117; no bonus actions either | Placed on the map, wider with a higher slot. A failure puts Confused on (`core/lasting.gd`): no reactions, and by 2024's spell no bonus actions; a line and a button as its turn starts for the d10, with a d8 (2014) or a d4 (2024) for a 1's direction (`core/turn_due.gd _wild`), on a player's own phone too; the save as its turn ends. What the d10 says is said, not enforced | srd_review2, spells_high, resave_three | **fixed** |
| Conjure Minor Elementals | p. 128; a minute, elementals of CR 2 or less, more at 6 and 8 | p. 118; 15 ft: 2d8 of a picked type on any attack, 1d8 a slot level | 2024: on any attack at a creature in its 15 ft, the type picked each time, 1d8 more a slot level (`core/srd_spells.gd rider_of`). 2014: the words | spells_high | **fixed** |
| Conjure Woodland Beings | p. 129; fey of CR 2 or less | p. 118; 10 ft: WIS, 5d8 force, half; Disengage as a bonus action | 2024: damage from the concentration line; Disengage in the bonus action's list (`core/bonus.gd`). 2014: the words | srd_duet_1223, spells_mid | **fixed** (2024) |
| Control Water | p. 130; whirlpool 2d8, STR, half | p. 119; as a turn ends there | Damage later | | right, no check |
| Death Ward | p. 133; 1 HP instead of 0, 8 hours | p. 122; the same | `core/play.gd zero_hp`: 1 HP instead of 0, and the spell over; the DM's Undo of the hit gives both back. An instant death: words | item_play, spells_mid | **fixed** |
| Dimension Door | p. 135; 500 ft, no sight needed, one friend | p. 123; the same | in_app teleport 500: the map's squares; away from the map: "you can see, picture, or say how far off it is" | fight_end, spells_mid | **fixed** |
| Divination | p. 136; 25 gp used up, ritual | p. 125; the same, druid and wizard too | `core/materials.gd`, ritual | | right, no check |
| Dominate Beast | p. 137; longer with slots 5, 6, 7 | p. 125; ranger too | save_cond, KINDS, `core/play.gd longer_at`; the save again each time it takes damage: a line and a button for the DM (`core/turn_due.gd _hurts`), in 2024 with advantage when a player's hit did it, else plain; damage the DM types on one turn is one save till it's rolled | srd_kinds, resave_three | **fixed** |
| Fabricate | p. 141; 10 minutes, a 10-ft cube | p. 129; 10 minutes | 2014's cube is 10 ft. 2024 says 1 minute | spells_mid (the cube) | **fixed** (2014), **wrong** (2024's casting time) |
| Faithful Hound | p. 142; its bite is an attack roll, 4d8 piercing | p. 129; DEX, 4d8 force | Damage on the status row; 2014's bite rolls to hit with your spell attack (`core/srd_spells.gd BITES`) | spells_mid | **fixed** |
| Fire Shield | p. 144; cold or fire resistance, 2d8 back at a melee hit | p. 132; the same | Asks warm or chill, ring, 2d8; the resistance counts (`core/srd_spells.gd shield_resist`); 2014's text is the book's | fight_end, spells_mid | **fixed** |
| Freedom of Movement | p. 147 | p. 134; a swim speed, one more a slot level | Rough ground, paralyzed, restrained and slowed by magic, a foe's Spirit Guardians and a Ray of Frost too (`core/item_play.gd free_of`, `core/engine.gd _exhausted`); out of a grapple for 5 ft of movement, no check (Get free, `ui/turn_ui.gd _slip_free`). Manacles are the DM's word | item_play, rough_ground, small_rules, dec30_rules, monster_hold | **fixed** |
| Giant Insect | p. 149; insects made giant | p. 135–136; one, with its own stat block | The words; 2024's stat block is nowhere in the app |  | **missing**: 2014: no giant centipedes, spiders, wasps or scorpion on the map. 2024: no Giant Insect stat block or token, nor its attacks by the slot's level. [L · rare · summon tokens] |
| Greater Invisibility | p. 150 | p. 137 | in_app buff: Invisible, attacks don't end it | item_play | right |
| Guardian of Faith | p. 151; as it moves within 10 ft | p. 137; as it starts a turn there too | 20 radiant later, DEX, half, both years; gone from the status row at 60 dealt, by the hits the DM's device settled (`GONE_AT`) | fight_end, spells_mid | **fixed** |
| Hallucinatory Terrain | p. 152; 10 minutes | p. 139; 10 minutes | The data has the book's time in both years | spells_high | **fixed** |
| Ice Storm | p. 155; 2d8 and 4d6 cold | p. 141; 2d10 and 4d6 cold | Placed, both parts, the higher slot right; the hail's difficult terrain is the words only | srd_damage | right |
| Locate Creature | p. 159 | p. 145 | Concentration, the words | | at the table |
| Phantasmal Killer | p. 167; Frightened, a save at the END of its turns | p. 152; damage at once, disadvantage, saves at the end | 2014's text and note say the END of its turns: a line and a button for the DM (`core/turn_due.gd _again`). 2024's leaves no condition, so it has no line. 2014: that save and its damage's are one, whichever is rolled first (`core/turn_due.gd again_of`) | srd_area, srd_second, spells_mid, resave, duet30_fight | **fixed** |
| Polymorph | p. 169; the beast's HP, ends at 0; nothing to a shapechanger or one at 0 HP | p. 153; keeps its HP, gains temporary ones, ends when they're gone | The save; each year's own end in the note; 2014 does nothing to a shapechanger (`core/save_edge.gd`). No beast for a player who isn't a druid. Who it's for is asked: a friend makes no save (2027-01-02) | srd_kinds, spells_mid, duet02_spells | **partly**: The save and words are right; a player (or a creature) made a beast doesn't get its stat block, attacks, hit points and token: open the Wild Shape list by CR for whoever it's cast on, no use spent, and end it at 0 HP (2014) or no temporary HP (2024). [L · sometimes · beast shape] |
| Private Sanctum | p. 172; 10 minutes | p. 156; 10 minutes | The data has the book's time in both years | spells_high | **fixed** |
| Resilient Sphere | p. 175; DEX | p. 158; the same | save_cond "fail", in words. Nothing on one bigger than Large (`core/save_edge.gd KINDS`). Who it's for is asked: a friend makes no save (2027-01-02) | srd_kinds, duet30_fight, duet02_spells | **fixed** |
| Secret Chest | p. 177 | p. 160 | The words, the materials | | at the table |
| Stone Shape | p. 183 | p. 165 | The words | | at the table |
| Stoneskin | p. 183; nonmagical only | p. 165; any | in_app buff, `core/play.gd after_defenses` | item_play | right |
| Vitriolic Sphere | – | p. 172; 10d4, then 5d4 for those who failed | Placed, half; the 5d4 from the status row; a monster's comes once, and knocks nobody Prone (2027-01-01) | srd_second, duet31_fight | **fixed** |
| Wall of Fire | p. 190; DEX as it appears; later 5d8 with NO save | p. 172; the same | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`), with the side that burns; who it appears on is ticked, each with a save; later 5d8 with none, asked as someone goes in or ends a turn there. No cover from an area | spell_walls, spells_mid, monster_zones, duet31_fight | **fixed** |

## What's left, the ones a table meets most often first

1. Wall of Fire: everyone it appears on, not one; its line or ring on the map.
2. Polymorph: the beast's form for a player who isn't a druid.
3. (Done 2026-12-26: Confusion.) Dominate Beast on a player in a beast's shape: from
   a monster, by Call a save (save_spell); a player's own can be aimed at creatures only.
4. Conjure Minor Elementals 2024: spell attacks, the slot, the type, 15 ft. Freedom of Movement 2024's extra targets.
5. Giant Insect 2024's stat block.
6. Casting times of 2024: Fabricate, Hallucinatory Terrain, Private Sanctum (and other levels').
7. Death Ward against what kills with no damage or kills outright; Aura of Life's maximum that can't be lowered.
