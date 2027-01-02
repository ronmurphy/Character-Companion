# Spells: levels 8 and 9

SRD 5.1 (2014) pages 114–194; SRD 5.2.1 (2024) pages 107–175. Read 2026-12-25, both years side by side.
The class lists (2014 pages 105–113, 2024 in each class) match `data/srd_spells.json` for both levels.

## Level 8

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Animal Shapes | p. 115: concentration, 24 h; beasts of CR 4 or lower, their hit points | p. 108: no concentration; temporary hit points instead | The words; concentration in 2014 only |  | at the table |
| Antimagic Field | p. 117: 10-ft sphere round you | p. 109: 10-ft Emanation | The words; concentration |  | at the table |
| Antipathy/Sympathy | p. 117: 60 ft, WIS | p. 109: 120 ft, WIS; Bard too | The words; no save on the DM's card |  | **missing**: Antipathy or sympathy isn't asked, and no WIS save (Frightened, or drawn to it) goes to the DM's card. [M · rare · save to the DM's card] |
| Befuddlement | — | p. 112: INT, 10d12 psychic, half; no spells or Magic action on a failure | Damage and half; the card says no spells and no Magic action, in words |  | right; the words **fixed**, no check of their own |
| Clone | p. 125 | p. 115 | The words, its material |  | at the table |
| Control Weather | p. 131: 10 minutes | p. 120: 10 minutes | The words; 2014's three tables in the text now, 2024's time 10 minutes | spells_high | at the table; **fixed** |
| Demiplane | p. 134 | p. 122: Sorcerer too | The words |  | at the table |
| Dominate Monster | p. 137: WIS, advantage in a fight; 8 h with a 9th-level slot | p. 125: the same | `in_app.json`, `save_edge.gd`, `play.gd longer_at`; the save again each time it takes damage: a line and a button for the DM (`core/turn_due.gd _hurts`), in 2024 with advantage when a player's hit did it, else plain; damage the DM types on one turn is one save till it's rolled | srd_kinds, resave_three | **fixed** |
| Earthquake | p. 139: DEX or Prone; CON for concentration; 5d6 from a building | p. 127: one DEX save for Prone and concentration; 12d6 | 2024's note: one failed save breaks concentration too | srd_area, review5 | **fixed** (2024's words) |
| Feeblemind | p. 142: 4d6 psychic, then an INT save | — | The damage made save or not (`ui/hit_card.gd player_attack`); what a failure does, in words | spells_high | **fixed** |
| Glibness | p. 149 | p. 136 | A lower d20 counts as 15 on Charisma checks (`core/play.gd least`) | spells_high | **fixed** |
| Holy Aura | p. 155: chosen when cast; a fiend or undead blinded until it ends | p. 141: while in the aura; blinded to the end of its next turn | On each one's sheet: advantage on saves, attackers at disadvantage; the Blinded fiend in words. 2024: leaving the aura isn't followed | spells_high | **partly**: A fiend or undead that hits one of them in melee isn't asked its CON save or Blinded (words); 2024: leaving the 30-ft aura doesn't end it for them. [M · rare · aura ring] |
| Incendiary Cloud | p. 157: 20 ft, DEX, 10d8 fire, half | p. 142: once a turn; Druid too | Placed, rolled, and again later; it lies on the map (`core/lying.gd`) | lying | **partly**: It stays where it was cast: both years it moves 10 feet away from its caster, in a direction they choose, as each of their turns starts. [S · rare] |
| Maze | p. 163: INT check, DC 20 | p. 148: Investigation, DC 20 | The words; nothing on the DM's card |  | **missing**: The target isn't sent to the DM's card as gone (off the map, no save), nor its action for the DC 20 INT check (2024 Investigation) to come back; it returns when concentration ends. [M · rare · save to the DM's card] |
| Mind Blank | p. 164: immune to psychic and Charmed, 24 h | p. 149: the same | Immune to psychic damage and Charmed, on the target's sheet | spells_high | **fixed** |
| Power Word Stun | p. 170: 150 hit points | p. 154: over 150, Speed 0 | The DM's card compares with 150 (`ui/hit_card.gd _by_hp`). The save: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`) | spells_high, resave | **fixed** |
| Sunburst | p. 184: 60 ft, CON, 12d6 radiant, half; Blinded; undead and oozes at disadvantage | p. 167: no such disadvantage; Cleric too | `in_app.json`, `save_edge.gd`. The save against Blinded again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`) | srd_area, srd_kinds, resave | right |
| Tsunami | — | p. 171: STR, 6d10, half; then 5d10, 1d10 less a turn | Everyone ticked at the cast; the wall isn't placed; the stray heading gone from its text | spells_high, srd_second | **partly**: 2024 only: the wall isn't placed, drawn or moved 50 ft each turn, so who it reaches is ticked by hand. [L · rare · wall on the map] |

## Level 9

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Astral Projection | p. 119 | p. 111 | The words; its materials for each creature | materials | at the table |
| Foresight | p. 147: advantage on attacks, checks and saves; attacks on you at disadvantage; no surprise | p. 134: D20 Tests | Advantage on the target's sheet, attackers at disadvantage. On the passive scores too; cast again, the last one ends (`once`; 2027-01-02) | spells_high, duet02_spells | **fixed** |
| Gate | p. 148 | p. 135: Warlock too | The words; concentration, material |  | at the table |
| Imprisonment | p. 156: WIS | p. 142: WIS | The words, its material; no save on the DM's card | materials | **missing**: No WIS save to the DM's card, nor which prison was chosen as what a failure does. [S · rare · save to the DM's card] |
| Mass Heal | p. 163: 700 divided; ends blindness, deafness, diseases; not undead or constructs | p. 147: Poisoned too | `heal_to.gd pool_of`, `srd_spells.gd ENDS` | srd_duet_1223, srd_second | right |
| Meteor Swarm | p. 164: four 40-ft spheres, 20d6 fire and 20d6 bludgeoning, half | p. 149: the same | Up to four points placed, each creature hit once, one roll. On a phone held upright: who's in it is ticked, once | spells_high, srd_damage | **fixed** |
| Power Word Heal | — | p. 154: all hit points; five conditions; a Reaction to stand | All but the Reaction to stand | srd_second | right |
| Power Word Kill | p. 170: 100 hit points or fewer dies | p. 154: else 12d12 psychic | The DM's card compares with 100: it dies, or 2014 nothing, 2024 the 12d12 (`ui/hit_card.gd _by_hp`); the caster isn't told its hit points. A monster's 2024 one on a player: their hit points against 100, said on the DM's card (`ui/dm_cast.gd cast`; 2027-01-02) | spells_high, monster_cast | **fixed** |
| Prismatic Wall | p. 171: 10d6 a layer | p. 155: 12d6; Bard too | The five damage layers, half on a save; indigo, violet and the CON save near it are words | srd_duet_1223, review5 | **partly**: The five damage layers work; indigo (Restrained, then stone by three saves) and violet (Blinded, then another plane) can't be picked, and the CON save or Blinded for being within 20 ft isn't asked. The wall isn't drawn. [M · rare] |
| Shapechange | p. 178: the form's hit points | p. 161: temporary hit points | The words; concentration | srd_fixes | at the table |
| Storm of Vengeance | p. 183: 360 ft; 1d6 acid on turn 2; Deafened 5 minutes | p. 165: 300 ft; 4d6 acid; Deafened for the spell | `srd_spells.gd SECOND`, `in_app.json` | srd_second, srd_area | right |
| Time Stop | p. 187: 1d4 + 1 turns | p. 169: the same | The words; no roll for the turns |  | **missing**: The 1d4 + 1 isn't rolled, and the caster doesn't get those turns in a row in the turn order. [M · rare] |
| True Polymorph | p. 188: WIS; not a shapechanger | p. 170: WIS | The words; `save_edge.gd` knows its kind, but the cast sends no save |  | **missing**: No WIS save goes to the DM's card (2014 not a shapechanger), and nobody takes the new form: the save is small, the form is Polymorph's work. [L · rare · beast shape] |
| True Resurrection | p. 189 | p. 170 | `play.gd REVIVE` | revive | right |
| Weird | p. 192: WIS, Frightened; 4d10 at its turn's start | p. 174: 10d10, half; then 5d10 at its turn's end; Warlock too | `in_app.json`, `srd_spells.gd SECOND`; 2014 saves at its turn's end: the text said its start. The save again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`). That save and its damage's are one, whichever is rolled first (`core/turn_due.gd again_of`) | srd_area, srd_second, resave, duet30_fight | right; 2014's text **fixed** |
| Wish | p. 193 | p. 175 | The words; its 1d10 a level kept for later | srd_duet_1223 | at the table |

## Higher levels, every spell (a sweep)

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Damage and healing steps, cantrip steps | each spell | each spell | `data/srd_spells.json`, `heal_to.gd spell_expr` | | right, no check of all of them |
| Conjure Minor Elementals: 1d8 more a slot level |  | p. 118 | `srd_spells.gd rider_of` by the slot, the type asked at each hit, on spell attacks too, within 15 ft | spells_high | **fixed** |
| Freedom of Movement: one more creature a slot level |  | p. 134 | `in_app.json` up, and 2024's Swim Speed | spells_high | **fixed** |
| Confusion: 5 ft more radius a slot level | p. 127 | p. 117 | `area.gd of_spell` gets the level | spells_high | **fixed** |
| Geas: a year with a 7th-level slot, no end with a 9th | p. 148 | p. 135 | `srd_spells.gd days_of` reads the slot | spells_high | **fixed** |
| Flame Strike: fire or radiant, your choice | p. 145 |  | Which one grows is asked | spells_high | **fixed** |
| Chain Lightning: one more bolt a slot level |  | p. 114 | The bolts, and the paragraph in the text | srd_duet_1224 | **fixed** |

## What's left, the ones a table meets most often first

1. True Polymorph, Imprisonment and Maze on the DM's card.
2. Prismatic Wall's last two layers, and the CON save near it.
3. Time Stop's turns, Antipathy/Sympathy.
4. 2024 Holy Aura: only while in the aura; its CON save for a fiend or an undead.
5. A row for "nobody in it" when a wall is cast across an empty corridor: today it's "Someone not on the map".
6. (Done 2026-12-26, save_spell: a monster's Dominate Monster on a player, by Call a save.) A monster's own charm that ends with damage (an aboleth's Enslave): by hand.
7. (Done: 2014 Bear's Endurance rolls its 2d6 temporary hit points; 2024's Enhance Ability asks an ability for each.)
