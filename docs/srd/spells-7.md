# Spells: level 7

SRD 5.1 (2014) and SRD 5.2.1 (2024), 20 spells in each, the same names in both. Read 2026-12-25. The class lists agree with both books (by a script).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Arcane Sword | p. 119: 60 ft, attack, 3d10 force; bonus action: 20 ft and again | p. 110: 90 ft, 4d12 + mod; 30 ft | `SrdSpells.SUMMONS`, `ui/sheet.gd summon_turn`, by the conditions of the one it attacks | srd_review2, fight_end, srd_1228_sheet | **fixed** |
| Conjure Celestial | p. 127: 1 minute, a celestial of CR 4 (5 at slot 9) | p. 118: action, 10-ft cylinder: heal 4d12 + mod, or DEX 6d12 radiant half; +1d12; moves 30 ft | 2014: the DM's. 2024: the Cylinder placed, Searing Light on those in it, Healing Light on allies left out of it (`ui/sheet.gd _healing_light`); again from the concentration line; the pillar's move isn't drawn | spells_high | 2014 at the table · 2024 **fixed** |
| Delayed Blast Fireball | p. 133: 150 ft, 20-ft sphere, DEX, 12d6 half, +1d6 a turn, +1d6 a slot | p. 122: the same | `SrdSpells.GROWS`, `ui/sheet.gd roll_later` | srd_duet_1223, review5 | right |
| Divine Word | p. 137: bonus action, 30 ft, CHA, by hit points; Stunned at 30 | p. 125: the same | The DM's card picks by the creature's hit points, death and the way home too (`ui/hit_card.gd _by_hp`); 2014's words put right | spells_high, srd_kinds | **fixed** |
| Etherealness | p. 140: up to 8 hours; 3 more a slot level | p. 128: the same | The words |  | at the table |
| Finger of Death | p. 144: 60 ft, CON, 7d8 + 30 half; a zombie | p. 131: the same | `ui/sheet.gd _cast`; the zombie is the DM's |  | right, no check |
| Fire Storm | p. 145: 150 ft, up to ten 10-ft cubes, DEX, 7d10 half | p. 132: the same | Who's in it is ticked (`SrdSpells.TICKED`); the cubes aren't drawn | spells_high | **fixed** |
| Forcecage | p. 147: 100 ft, 1 hour, no concentration; CHA to teleport out | p. 134: concentration; the dust used up | Concentration by the year, material; asks for a target, sends nothing |  | at the table |
| Magnificent Mansion | p. 162: 1 minute, 24 hours | p. 147: the same | The words |  | at the table |
| Mirage Arcane | p. 165: 10 minutes, 10 days | p. 149: 10 minutes | The words | spells_high | at the table; 2024's time **fixed** |
| Plane Shift | p. 168: you and 8 willing; or a melee spell attack and a CHA save to banish one | p. 153: willing only | 2014: always aims and rolls to hit, then sends nothing: no save. 2024: the words |  | **partly**: 2014: it always aims and rolls to hit, even to travel with friends, and a hit sends the DM nothing: ask travel or banish first, then send the hit with its CHA save. 2024 is the table's. [M · rare · save to the DM's card] |
| Prismatic Spray | p. 170: 60-ft cone, DEX, a d8 each: 10d6 half, Restrained, Blinded, or two | p. 154: 12d6; bards too | `ui/sheet.gd _prismatic`, `SrdSpells.RAYS`; Indigo's and Violet's later saves in a note; Empowered Evocation or Elemental Affinity on one ray's roll | srd_duet_1223, review5, srd_1228_sheet | **fixed** |
| Project Image | p. 172: 500 miles, conc. 24 hours | p. 156: conc. 1 day | Concentration |  | at the table |
| Regenerate | p. 174: 1 min, 4d8 + 15; 1 HP a turn for an hour | p. 158: the same | `core/heal_to.gd`; on a player for the hour, 1 HP as each of their turns starts (`data/in_app.json`, `core/item_play.gd turn_heal`). Out of a fight, and on a creature, by hand | srd_data, spells_two, dec30_rules | **fixed** |
| Resurrection | p. 175: 1 hour, all hit points, −4 for four long rests | p. 158: the same | `core/play.gd REVIVE`; the caster's tiredness after a year dead: words. 2014 asks for a target first (its words say "saving throws") | revive, magic_items | right |
| Reverse Gravity | p. 175: 100 ft, 50-ft cylinder, DEX to hold on | p. 159: the same | No save on the DM's card (known) |  | **partly**: The 50-ft-radius cylinder can't be placed and no DEX save (to hold on) or fall goes to the DM's card. [M · rare · save to the DM's card] |
| Sequester | p. 178: till dispelled | p. 161: Unconscious, Invisible | The words |  | at the table |
| Simulacrum | p. 180: 12 hours | p. 162: 12 hours | The words | spells_high | at the table; 2024's time **fixed** |
| Symbol | p. 184: 60-ft sphere; eight glyphs | p. 167: six glyphs; Discord is WIS | `SrdSpells.start_later`: Death's 10d10 only; the others' saves and conditions are words | srd_data, materials | **partly**: Only Death's 10d10 is there: ask which glyph at the cast (eight in 2014, six in 2024) and send its own save and condition when it goes off. [M · rare · save to the DM's card] |
| Teleport | p. 185: 10 ft, you and 8; a d100 table; mishap 3d10 | p. 168: another table; 2d12 miles off | The words, 2014's d100 table too | srd_data | at the table; 2014's text **fixed** |

## What's left, the ones a table meets most often first

1. 2014 Plane Shift: willing or not asked first; the CHA save to the DM.
2. Symbol: the glyph picked, and its save and condition.
3. Regenerate: 1 hit point a turn.
4. Conjure Celestial's pillar moved on the map.
5. Reverse Gravity's save on the DM's card.
