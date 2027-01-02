# Spells: level 2

SRD 5.1 (2014) pages 114–194; SRD 5.2.1 (2024) pages 107–175. Read 2026-12-25, both years side by side: 54 spells in
2014, 57 in 2024. The class lists match `data/srd_spells.json`: 2014's by a script on pages 105–113, 2024's by the classes
named at each spell. So do the casting times, ranges, components, schools and durations. "In the words" is the spell's own
text on its card. States: [srd-reading.md](../srd-reading.md).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Acid Arrow | p. 114: 4d4 acid, 2d4 at its next turn's end, half on a miss | p. 107: the same | `core/srd_spells.gd SECOND`, `miss_half`; both grow with the slot; the later acid comes once, a monster's too (`ui/turn_due.gd`, 2027-01-01) | srd_second, duet31_fight | **fixed** |
| Aid | p. 114: three creatures, + 5 hit points, 5 more a level | p. 107: the same; Bard, Druid, Ranger too | `data/in_app.json` buff, `core/item_play.gd` | item_play, spellcasting, srd_fixes | right |
| Alter Self | p. 114: concentration; Natural Weapons 1d6, + 1, magic | p. 107: 1d6, your casting ability | The words; Unarmed Strike stays as it was |  | **missing**: The option isn't asked at the cast: Natural Weapons should change the Unarmed Strike (1d6, 2014 magic +1, 2024 your casting ability), Aquatic Adaptation should give a swim speed, and an action should swap the option. [M · rare] |
| Animal Messenger | p. 115 | p. 108: a CHA save, none for CR above 0 | The words | | at the table |
| Arcane Lock | p. 119: 25 gp of gold dust used up | p. 110: the same dust | The words; the dust by `core/materials.gd` | materials | at the table |
| Arcanist's Magic Aura | p. 119 | p. 111 | The words | | at the table |
| Augury | p. 120: ritual; 25 gp tokens | p. 111: Druid, Wizard too | The words; the tokens by `core/materials.gd` | materials | at the table |
| Barkskin | p. 121: an action, concentration, AC at least 16 | p. 112: a bonus action, no concentration, AC 17 | `data/in_app.json` buff, by the year | item_play | right |
| Blindness/Deafness | p. 122: 30 ft, CON, saves again each turn's end | p. 112: 120 ft | save_cond, the condition picked before the cast (closed: nothing spent), one more creature a slot level, a minute (ten rounds). The save again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`) | srd_inspire, srd_review2, wizard_casts, resave | **fixed** |
| Blur | p. 123: attacks on you have disadvantage | p. 114: the same | buff `against`, on the DM's card; not from a monster whose blindsight or truesight has you in reach, as both years say (`senses`, `core/item_play.gd against`, 2027-01-02) | item_play, duet02_fight | **fixed** |
| Branding Smite | p. 123: the next weapon hit, 2d6 radiant; can't be invisible | – | Damage on the concentration line, as far as your weapons reach, once a casting (`ui/sheet.gd roll_later`, `_weapon_reach`). Doubled on a critical hit (`_hit_was_crit`) | srd_fixes, spells_two, spells_low | **fixed** |
| Calm Emotions | p. 123: humanoids, 20-ft sphere, CHA | p. 114: the same, a pick for each | save_cond, in words; humanoids by `core/save_edge.gd` | srd_kinds | right |
| Continual Flame | p. 130: 50 gp of ruby dust | p. 119: Druid too | As Light: on what you hold, on what somebody else has, or at a spot, with no end; the Light button covers it (`core/shine.gd`). The dust by `core/materials.gd` | light_cast, materials | **fixed** |
| Darkness | p. 133: 15-ft sphere, round corners; no darkvision | p. 122: the same, or a 15-ft Emanation from an object | As Fog Cloud, at a spot; 2014 also on something you hold, so it goes with your token (`core/veils.gd`). Truesight and Devil's Sight see through it. The spells' light it puts out, the DM is asked for (`core/spell_light.gd`); covering its object is the DM's | veils | right |
| Darkvision | p. 133: 60 ft, 8 hours | p. 122: 150 ft | buff, by the year; the longer sense counts | item_play | right |
| Detect Thoughts | p. 135: WIS when you probe | p. 123: Sense or Read Thoughts; WIS to probe | The words; concentration | | at the table |
| Dragon's Breath | – | p. 126: 15-ft cone, DEX, 3d6 of a picked type, half; the target's Magic action | Its type and dice; who's in it out to 15 ft (`harm_reach`); on your turn it asks who breathes, and yours takes your action. No cone on the map | sorcerer_warlock_wizard, spells_two | **fixed** |
| Enhance Ability | p. 139: advantage on one ability's checks; Bear 2d6 temporary hit points | p. 127: five abilities, no temporary hit points; one each | buff, by the year, the ability picked; Bear's 2d6 temporary hit points go with the spell. One creature more a level; on several, 2024 asks an ability for each, 2014 one effect for all (`ui/sheet.gd _buff_ask`) | spells_two, everyday | **fixed** |
| Enlarge/Reduce | p. 140: CON if unwilling; Strength; weapons 1d4 more or less | p. 127: Unarmed Strikes too | buff: 1d4 more, Unarmed Strikes too in 2024, or 1d4 less, never under 1 (`ui/sheet.gd _reduced`); a foe's CON save on the DM's card | item_play, spells_two | **fixed** |
| Enthrall | p. 140: WIS; no concentration | p. 128: concentration, - 10 to Perception | The words; its missing save is known already | | at the table |
| Find Steed | p. 143: 10 minutes; a beast's block | p. 130: an action; the Otherworldly Steed | `core/steed.gd`; the 2024 numbers compared one by one. Its own saves (2024's one block for every look; 2014's Intelligence of 6), the slam by your spell attack as it is now, a mastiff's DC 11 save, its own opportunity attack with nobody on it, and a word when a 2014 form is too small to ride | item_play, duet30_char | **fixed** |
| Find Traps | p. 144 | p. 131 | The words | | at the table |
| Flame Blade | p. 145: a bonus action to make it, your action to attack; 3d6, + 1d6 every two levels | p. 132: the same, + the modifier, + 1d6 a level; Sorcerer too | The cast makes it, for the bonus action; Damage attacks with it, for your action (`tools/srd_spells.py` "later", `again_cost`) | srd_damage, spells_two | **fixed** |
| Flaming Sphere | p. 145: DEX, 2d6, half, within 5 ft at a turn's end; a bonus action to ram | p. 132: the same; Sorcerer too | Placed, rolled later on the concentration line; on your turn it asks: rammed takes your bonus action, beside it nothing (`core/srd_spells.gd WHOSE`) | spells_two | **fixed** |
| Gentle Repose | p. 149: ritual | p. 135: Paladin too; 2 copper pieces used up | The words; the coins by `core/materials.gd` | materials | at the table |
| Gust of Wind | p. 152: a 60-ft line, STR as a turn starts, pushed 15 ft | p. 138: at the cast and as a turn ends | save_cond, by the year; the DM moves it | srd_review2, srd_kinds | right |
| Heat Metal | p. 153: 2d8 fire, no save; CON or drop it, else disadvantage; a bonus action again | p. 140: the same, while in range | The damage and the bonus action; the CON save and what follows on the DM's card, at the cast and again (`core/srd_spells.gd then_of`). The bonus action from your next turn on (`later_only`) | srd_saves, srd_damage, spells_two, duet_spells | **fixed** |
| Hold Person | p. 155: a humanoid, WIS, paralyzed; more within 30 ft of each other | p. 141: the same, without the 30 ft | save_cond; humanoids by `core/save_edge.gd`. The save again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`) | srd_inspire, clock, resave | right |
| Invisibility | p. 157: until it attacks or casts | p. 143: deals damage too | buff, the condition, `breaks` by the year; one more a level | item_play | right |
| Knock | p. 158 | p. 144 | The words | | at the table |
| Lesser Restoration | p. 158: an action; a disease or a condition | p. 144: a bonus action; a condition | `core/srd_spells.gd RESTORES`, by the year | srd_kinds | right |
| Levitate | p. 159: CON if unwilling, 20 ft up | p. 144: the same | save_cond, in words | srd_kinds | right |
| Locate Animals or Plants | p. 159: ritual | p. 144 | The words | | at the table |
| Locate Object | p. 160: concentration | p. 145 | The words | | at the table |
| Magic Mouth | p. 161: ritual, 10 gp of jade | p. 146 | The words; the jade by `core/materials.gd` | materials | at the table |
| Magic Weapon | p. 162: concentration; + 1, + 2 from level 4, + 3 from 6 | p. 147: no concentration; + 2 from level 3; Ranger, Sorcerer too | buff on one weapon that isn't magical, asked with several: to hit and damage, by the slot and the year (`core/item_play.gd weapon_plus`) | checks_combat, spells_two | **fixed** |
| Mind Spike | – | p. 149: WIS, 3d8 psychic, half; you know where it is | The damage and the save; the rest in the words | | right, no check |
| Mirror Image | p. 165: a d20, 6, 8 or 11 and up; a duplicate's AC is 10 + DEX | p. 150: a d6 for each, 3 and up | buff on you; a hit with an attack roll is settled as it lands (`core/item_play.gd image_hit`), not one from a creature with blindsight or truesight, or Blinded. What the hit put on with no save (2024's wolf: Prone) comes off when a duplicate took it. 2014: an attack that misses you never goes at a duplicate | spells_two, duet_spells | **fixed** |
| Misty Step | p. 166: 30 ft | p. 150: the same | `data/in_app.json` teleport, on the map | fight_end | right |
| Moonbeam | p. 166: CON as it enters or starts its turn, 2d10, half; shapechangers at disadvantage | p. 150: at the cast too, and as a turn ends | "later" in 2014, "again" in 2024; `core/save_edge.gd`; moving it takes no action | srd_kinds, fight_end, spellcasting | right |
| Pass without Trace | p. 167: + 10 Stealth, those you choose within 30 ft | p. 151: a 30-ft Emanation | buff, on as many as are there | item_play, srd_1228_sheet | **fixed** |
| Phantasmal Force | – | p. 151: INT, then 2d8 psychic on your turns | save_cond in words, the damage later without a save | review5, srd_area | right |
| Prayer of Healing | p. 170: six creatures, 2d8 + the modifier; not undead or constructs | p. 154: five, 2d8; a Short Rest's benefits; once until a Long Rest | The healing by the year. 2024: uses and pact slots back, the Hit Dice asked, once until a long rest (`core/play.gd prayed`) | srd_fixes, spells_two | **fixed** |
| Protection from Poison | p. 173: ends one poison; an hour of advantage and poison resistance | p. 157: the same | Ends Poisoned, then a buff for an hour: poison resistance, advantage on the saves | srd_kinds, spells_two | **fixed** |
| Ray of Enfeeblement | p. 174: a hit halves its Strength weapon damage; CON each turn's end | p. 157: CON; disadvantage on Strength, 1d8 less damage | 2024: the save and the words on the DM's card. 2014: its roll to hit, with what a hit does. Both are counted: Enfeebled halves each type of a Strength weapon's damage, Weakened −1d8 is disadvantage on Strength and a d8 off each damage roll (`core/lasting.gd`), with the save again. Not halved: dice added after the hit was sent (a Smite). 2024's successful save (disadvantage on its next attack) is words | srd_kinds, spells_two, lasting | **fixed** |
| Rope Trick | p. 176 | p. 159 | The words | | at the table |
| Scorching Ray | p. 176: three rays, one target or several, 2d6 each | p. 159: the same | Each ray its own roll and its own target (`ui/sheet.gd _aim_rays`), one more a level; Magic Missile's darts too | srd_fixes, sorcerer_warlock_wizard, spells_two | **fixed** |
| See Invisibility | p. 177: an hour, invisible things as if visible | p. 160: the same | buff: no disadvantage on an invisible creature, nor advantage for its attacks on you (`core/item_play.gd sees_invisible`) | item_play, spells_two | **fixed** |
| Shatter | p. 178: 10-ft sphere, CON, 3d8, half; stone and metal at disadvantage | p. 161: constructs; no Warlock | `core/save_edge.gd` by the year | srd_saves, srd_kinds, spellcasting | right |
| Shining Smite | – | p. 162: after a hit, 2d6 radiant; attacks on it have advantage; can't be invisible | The 2d6, concentration, the bonus action; advantage and no Invisible by its mark on the creature while it's concentrated on (`core/srd_spells.gd leaves`). Doubled on a critical hit (`_hit_was_crit`) | spells_two, spells_low, small_rules | **fixed** |
| Silence | p. 179: 20-ft sphere; deafened, immune to thunder, no verbal spells | p. 162: the same | Placed as Fog Cloud, by its ritual too. Whoever is entirely inside: a player's Deafened, thunder 0, no spell with V (`core/effects.gd no_casting`: the Spells tab, the Attacks list, a reaction, a scroll in 2024); a creature's thunder 0, and the DM is told before it casts one with words (`ui/dm_cast.gd _hushed`) | veils, srd_duet_1223, duet30_cast | **fixed** |
| Spider Climb | p. 182: one willing creature | p. 164: one more a level | buff, by the year | item_play | right |
| Spike Growth | p. 182: 20-ft radius, 2d4 for every 5 ft | p. 164: the same | Placed; 2d4 a tap on the concentration line, so a longer walk takes several | | right, no check |
| Spiritual Weapon | p. 182: no concentration; + 1d8 every two levels; a bonus action to attack again | p. 165: concentration; + 1d8 a level | The dice, the token, 20 ft; "Move and attack" only on your turn with a bonus action left (`ui/sheet.gd summon_turn`), by the conditions of the one it attacks, and with no disadvantage for an enemy beside you | srd_spells, fight_end, spells_two, srd_1228_sheet | **fixed** |
| Suggestion | p. 183: WIS; not one that can't be charmed | p. 166: WIS, Charmed | save_cond, by the year; `core/save_edge.gd`. 2024: damage ends it | srd_kinds, duet30_fight | **fixed** |
| Warding Bond | p. 191: + 1 AC and saves, resistance to all damage; you take the same | p. 173: Paladin too | buff on another: + 1 AC and saves, half of all damage; the caster's device takes the same (`core/table_net.gd bond_hurt`). The 60 ft is in the words | spells_two | **fixed** |
| Web | p. 192: a 20-ft cube, DEX, restrained; fire 2d4 | p. 174: Athletics to get free | save_cond, by the year; the fire later, no save. A player saves at the start of every turn begun in it, till they're caught or it ends (`core/table_net.gd _turn_saves_go`); one who walks in later is asked too, a creature or a player, and an app closed meanwhile doesn't forget it (`_zones_back`, from the cast's line in History) | srd_area, review5, duet_spells, lasting | **fixed** |
| Zone of Truth | p. 194: 15-ft sphere, CHA | p. 175: the same | save_cond, in words, asked as a turn starts: a player once, since no concentration says when it's over | srd_review2, srd_kinds | right |

## What's left, the ones a table meets most often first

1. (Done 2026-12-25: a smite spell's dice twice on a critical hit.)
2. (Done 2026-12-29: Darkness and Silence on the map, and what Silence does to who's in it.)
3. (Done 2026-12-26: Enhance Ability on more creatures, in 2024 an ability for each.)
4. **Alter Self's** Natural Weapons.
5. **Dragon's Breath's** cone on the map.
6. 2014 **Mirror Image:** an attack that misses you may still hit a duplicate. The DM's Undo of a hit under **Warding
   Bond** leaves the caster's share, a line of its own in History.
