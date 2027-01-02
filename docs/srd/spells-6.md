# Spells: level 6

SRD 5.1 (2014) and SRD 5.2.1 (2024), 31 spells in each, the same names in both. Read 2026-12-25. The class lists agree with both books (by a script).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Blade Barrier | p. 122: 90 ft, DEX, 6d10 slashing, half; entering or starting there | p. 113: 6d10 force; at the cast too; entering or ending there | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`): rough ground; who's in it is ticked, one roll for all (`SrdSpells.TICKED`), and later as someone goes in or a turn starts or ends there | spells_high, spell_walls | **partly**: Its three-quarters cover is the DM's. [S · rare] |
| Chain Lightning | p. 124: 150 ft, DEX, 10d8 half; 3 more within 30 ft, 1 more a slot level | p. 114: the same | `ui/sheet.gd _cast` leap_to; 2024's higher-slot paragraph in the text | srd_duet_1224 | right; 2024's text **fixed** |
| Circle of Death | p. 124: 60-ft sphere, CON, 8d6 half, +2d6 | p. 115: 8d8, +2d8 | `ui/sheet.gd _send_area` |  | right, no check |
| Conjure Fey | p. 128: 1 minute, conc. 1 hour; a fey or beast of CR 6, hostile if concentration breaks | p. 118: action, conc. 10 min; melee spell attack 3d12 + mod, Frightened; again as a bonus action; +1d12 | 2014: the words, the DM puts it on the map. 2024: Frightened with the hit, the attack again as a bonus action (`AGAIN_COST`, `_again_attack`). Frightened till the caster's next turn starts | spells_high, duet30_fight | 2014 at the table · 2024 **fixed** |
| Contingency | p. 130: 10 minutes, 10 days | p. 119: 10 minutes | The words | spells_high | at the table; 2024's time **fixed** |
| Create Undead | p. 132: 1 minute, 3 ghouls, more by the slot | p. 121: the same; uncommanded, they Dodge | Material per corpse (`core/materials.gd`); the DM puts them on the map | materials | at the table |
| Disintegrate | p. 135: 60 ft, DEX, 10d6 + 40, nothing on a save, +3d6; dust at 0 HP | p. 124: the same | `ui/sheet.gd _cast`; the DM's card says the dust; a monster's on a player: its dust is said on the DM's card after the roll (`ui/dm_cast.gd cast`; 2027-01-02) | srd_area, monster_cast | **fixed** |
| Eyebite | p. 141: 60 ft, WIS, asleep, panicked or sickened; again each turn | p. 129: sickened is Poisoned | The words; no save on the DM's card (known) |  | **partly**: No choice of asleep, panicked or sickened and no WIS save sent to the DM's card (2014 and 2024), at the cast or with the action on later turns. [M · rare · save to the DM's card] |
| Find the Path | p. 143: 1 minute, conc. 24 hours | p. 131: conc. 1 day | Concentration |  | at the table |
| Flesh to Stone | p. 145: 60 ft, CON, Restrained; 3 saves or 3 failures; not on what isn't flesh | p. 133: constructs succeed; made: Speed 0 a turn | `data/in_app.json`, `core/save_edge.gd`. The save again as each of its turns ends, counted (`Fight.three`): three failed and it's Petrified instead of Restrained, held by the same concentration, three made and it's free; the Undo and a Legendary Resistance put the count right. 2024's Speed 0 in a note for the DM | srd_kinds, resave_three | **partly**: 2024: a first save made doesn't put Speed 0 on it until the caster's next turn, only a note; both years: stone for good after the full minute of concentration is by hand. [S · rare] |
| Forbiddance | p. 146: 10 min, ritual; 5d10 radiant or necrotic, entering or starting; no save | p. 133: entering or ending; aberrations too | `SrdSpells.start_later`, type asked | srd_duet_1223, review5 | right |
| Freezing Sphere | p. 147: 300 ft, 60-ft sphere, CON, 10d6 half, +1d6; a globe kept | p. 134: the same; trapped: Restrained | `ui/sheet.gd _send_area`; ice and the kept globe: words |  | right, no check |
| Globe of Invulnerability | p. 149: Self, 10 ft; spells of level 5 or lower do nothing inside | p. 136: the same | Concentration only: no ring, and the DM's card doesn't say it |  | **missing**: No 10-ft ring round the caster, and the DM's card doesn't say that a spell of level 5 or lower (one more a slot level) cast from outside does nothing to those in it. [M · rare · aura ring] |
| Guards and Wards | p. 151: 10 minutes, 24 hours | p. 137: 1 hour | The words |  | at the table |
| Harm | p. 153: 60 ft, CON, 14d6 half; never under 1 HP; failed: maximum lowered for an hour | p. 139: maximum lowered, not under 1 | `ui/hit_card.gd _dm_apply`: 2014 stops at 1, a failed save lowers a creature's maximum (never under 1), an Undo gives it back. On a player: a failed save lowers their maximum, never under 1, and 2014's stops at 1 hit point (`core/monster_cast.gd LEAVES`, `core/table_net.gd take_hit`) | spells_high, dec30_rules | **fixed** |
| Heal | p. 153: 60 ft, 70 HP, +10; ends blindness, deafness, disease; not undead or constructs | p. 139: ends Blinded, Deafened, Poisoned | `core/heal_to.gd`, `SrdSpells.ENDS` | srd_duet_1223 | right |
| Heroes' Feast | p. 154: 10 min; cures, no poison or fear, advantage on WIS saves, +2d10 maximum, 24 hours | p. 140: 10 min; poison resistance, no fear or poison, +2d10 maximum | A buff for up to 13 (2014) or 12 (2024), 2d10 each, a day; no save, no damage | spells_high, materials | **fixed**; its cures by hand |
| Instant Summons | p. 157: 1 minute, ritual | p. 143: the same | The words |  | at the table |
| Irresistible Dance | p. 158: 30 ft, no first save; disadvantage on DEX saves and attacks, attacks on it with advantage; an action to save | p. 143: WIS save first; failed: Charmed; made: dances till its next turn ends | 2024: Charmed and a note. 2014: to the DM's card with no save, in words. 2014: no effect on one that can't be charmed (`core/save_edge.gd`) | spells_high, srd_kinds, duet30_fight | **partly**: The dancer's disadvantage on attacks and DEX saves and the advantage on attacks against it aren't given to the rolls (a mark, as Faerie Fire's), and 2024's made save (dances till its next turn ends) is a note. [M · rare · dice marks] |
| Magic Jar | p. 160: 1 minute, CHA save | p. 146: the same | The words |  | at the table |
| Mass Suggestion | p. 163: 60 ft, 12 creatures, WIS, 24 hours; longer by the slot | p. 148: Charmed | `data/in_app.json`; the longer times in the text. 2024: damage ends it | srd_kinds, duet30_fight | **fixed** |
| Move Earth | p. 166: conc. 2 hours | p. 151: the same | Concentration |  | at the table |
| Planar Ally | p. 168: 10 minutes | p. 152: 10 minutes | The words | spells_high | at the table; 2024's time **fixed** |
| Programmed Illusion | p. 172: 120 ft, 30-ft cube | p. 156: the same | The words |  | at the table |
| Sunbeam | p. 184: 60-ft line, CON, 6d8 half, Blinded till your next turn; again as an action; undead and oozes disadvantage | p. 166: the same, no disadvantage; cleric too | `ui/sheet.gd`, `AGAIN_COST`, `core/save_edge.gd`; its sunlight on the map isn't there. Blinded till the caster's next turn starts, not its own (`till` in `data/in_app.json`) | srd_area, srd_damage, srd_kinds, duet30_fight | **fixed** |
| Transport via Plants | p. 188: 1 round | p. 170: 1 minute | The words |  | at the table |
| True Seeing | p. 189: touch, truesight 120 ft, 1 hour | p. 171: the same | Truesight 120 ft on the target's sheet (`data/in_app.json`) | spells_high | **fixed** |
| Wall of Ice | p. 190: 120 ft, DEX, 10d6 cold half, +2d6; cold air CON 5d6, +1d6 | p. 172: the same | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`); `SrdSpells.SECOND`; nobody walks or shoots through | spells_high, srd_second, srd_data, spell_walls | **partly**: Its panels' AC 12 and 30 HP aren't counted, so breaking one and the cold air it leaves are by hand. [M · rare] |
| Wall of Thorns | p. 191: 120 ft, DEX, 7d8 piercing half; then 7d8 slashing; both +1d8 | p. 173: the same, once a turn | Drawn on the map before the slot is spent, and it stands there till it ends (`core/spell_walls.gd`, `ui/wall_place.gd`); four feet of movement a foot, no sight through; its cuts asked as someone goes in or ends a turn there (`SrdSpells.SECOND`) | spells_high, srd_second, srd_fixes, spell_walls, duet31_fight | **fixed** |
| Wind Walk | p. 192: 1 min, you and 10; fly 300, resistance to nonmagical weapons, 8 hours | p. 174: hover, resistance to B/P/S, not Prone | The slot only |  | **missing**: Nothing is put on the caster and up to ten others: a fly speed of 300 and resistance (2014 nonmagical weapons, 2024 B/P/S) for 8 hours, and the minute to change back. [S · rare] |
| Word of Recall | p. 193: you and 5, a sanctuary | p. 175: the same | The words |  | at the table |

`data/srd_spells.json`'s 2024 casting times, 2014's materials and a few durations were compared with both books by a script (`tools/srd_spells.py heads`) and put right the same day; a character made in the app before gets its time and save put right as it opens (`core/srd_spells.gd follow`).

## What's left, the ones a table meets most often first

1. The walls (Blade Barrier, Fire, Ice, Thorns): drawn on the map, players' own characters in them.
2. Harm on a player's own sheet: the floor of 1 hit point (2014) and the lower maximum.
3. Flesh to Stone: 2024's Speed 0 after a save made; stone for good when the concentration lasts the whole minute: by hand.
4. Globe of Invulnerability: said to the DM when a spell of its level or lower goes in.
5. Wind Walk.
6. Irresistible Dance's effect on the rolls.
7. Transport via Plants, Eyebite: known, in words.
