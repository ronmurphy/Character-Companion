# Spells: level 1

SRD 5.1 (2014) pages 105–194; SRD 5.2.1 (2024) pages 107–175. Read 2026-12-25, both years side by side: 49 spells in
2014, 57 in 2024. The class lists, casting times, ranges and durations agree with the books in both years (by script). What was found wrong is marked **fixed**, with its check
(`tests/spells_low_check.gd`, unless another is named).

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Alarm | p. 114 | p. 107: any creature, not only Tiny or larger | The words, as a ritual too |  | at the table |
| Animal Friendship | p. 115: Intelligence under 4 | p. 107: any Beast | `data/in_app.json` save_cond, `core/save_edge.gd`: Charmed, one more a slot level. Damage ends it | srd_kinds, duet30_fight | **fixed** |
| Bane | p. 120 | p. 112: warlocks too | Up to three, one more a slot level, CHA saves on the DM's card; it's kept on the creature ("Baned by …") while the caster concentrates, and said on its turn. The app takes the 1d4 off each of its attack rolls and saves, never a check (`core/save_edge.gd` less); with the DM's own dice there's a box for it | srd_kinds, spells_low | **fixed** |
| Bless | p. 122 | p. 113: a Holy Symbol worth 5 GP | in_app buff: 1d4 on players' attacks and saves; on an NPC the DM counts it | item_play, class_play | right |
| Burning Hands | p. 123 | p. 114 | 15-ft cone, DEX, 3d6 fire, half, +1d6 | srd_saves, item_play | right |
| Charm Person | p. 124: ends at anything harmful | p. 115: ends at damage | Charmed, humanoids only, advantage in a fight, one more a slot level; the DM's note says what ends it, each year's own. Damage ends it by itself | srd_kinds, spells_low, duet30_fight | **fixed** |
| Chromatic Orb | — | p. 115 | The type asked, 3d8, +1d8. Two d8s alike: who it leaps to within 30 ft, with its own roll to hit and damage; as many leaps as the slot's level, each creature once (`ui/sheet.gd _orb_leaps`). The player says whether it hit | srd_spells, attune_leap | **fixed** |
| Color Spray | p. 125: 6d10 hit points, a round | p. 116: CON save, until the end of your next turn | The pool and the save; Blinded until the end of the caster's next turn, by the caster's turn (`core/fight.gd` "Held") | srd_duet_1224, srd_area, spells_low | **fixed** |
| Command | p. 125: not on undead | p. 116 | WIS on the DM's card, one more a slot level; obeying is the DM's. 2024's text has Approach again | srd_kinds, spells_low | **fixed** |
| Comprehend Languages | p. 126 | p. 117 | The words, as a ritual too |  | at the table |
| Create or Destroy Water | p. 132 | p. 121 | The words | spells_low (the text) | **fixed** (2014's text), at the table |
| Cure Wounds | p. 132: 1d8, not undead or constructs | p. 121: 2d8 | `core/heal_to.gd`, touch, +1d8 or +2d8 a slot level | edition, heal_back | right |
| Detect Evil and Good | p. 134 | p. 123 | Concentration; the words |  | at the table |
| Detect Magic | p. 134 | p. 123: warlocks too | Concentration, as a ritual too; the words | srd_casts | at the table |
| Detect Poison and Disease | p. 134 | p. 123 | Concentration; the words |  | at the table |
| Disguise Self | p. 135 | p. 124 | The words; a slip in 2014's put right | duet30_char | at the table |
| Dissonant Whispers | — | p. 124 | 60 ft, WIS, 3d6 psychic, half, +1d6; the player and the DM's card say it runs with its reaction. The move is the DM's | srd_duet_1223, spells_low | **fixed** |
| Divine Favor | p. 136: concentration | p. 125: none, a minute | `_rider_roll`: 1d4 radiant on hits; in 2024 not on an Unarmed Strike | rider, srd_fixes, spells_low | **fixed** |
| Divine Smite | (a feature) | p. 125 | Asked after a hit (`_smite_roll`). Cast from the spell list or the bonus actions too: 1d8 more for a Fiend or Undead, doubled when the hit was a critical one. 2024's after a thrown melee weapon's hit too, and not asked when no spell can be cast | smite, rider, spells_low, duet_options, srd_1228_sheet | **fixed** |
| Ensnaring Strike | — | p. 128 | STR save, advantage if Large, Restrained; 1d6 piercing later, +1d6 | rider, srd_review2 | right |
| Entangle | p. 140 | p. 128: not you; rangers too | 20-ft square, STR, Restrained; its difficult ground is the DM's | srd_area, srd_saves | right |
| Expeditious Retreat | p. 141 | p. 129 | The cast is a Dash, and "Dash (Expeditious Retreat)" is in the bonus actions while you concentrate on it (`core/bonus.gd`) | spells_low | **fixed** |
| Faerie Fire | p. 141 | p. 129 | 20-ft cube, DEX on the DM's card; a creature that fails is "Outlined by …" while the caster concentrates: advantage on each attack on it by one who isn't blinded, and Invisible does nothing for it, a monster's Faerie Fire on a player too. Not for one who can't see it through a Darkness or a fog (`core/fight.gd next_adv`) | srd_kinds, spells_low, duet30_fight, duet31_fight | **fixed** |
| False Life | p. 141: 1d4 + 4 | p. 129: 2d4 + 4 | in_app buff "temp": rolled at the cast, +5 a slot level; 2014's go after the hour | spells_low | **fixed** |
| Feather Fall | p. 142 | p. 130 | Its reaction; the words |  | at the table |
| Find Familiar | p. 142 | p. 130: any CR 0 Beast | Its material (`core/materials.gd`), as a ritual; no token on the map | materials | **partly**: The cast makes no creature: no familiar token with a form's stat block (Beast of CR 0 in 2024), its own initiative, and no way to dismiss it or attack through it. [L · often · summon tokens] |
| Floating Disk | p. 146 | p. 133 | The words |  | at the table |
| Fog Cloud | p. 146: 20-ft sphere, 20 ft more a slot level; round corners | p. 133: the same, straight | Placed on the map before the slot is spent, drawn for everyone, off with the concentration (`core/veils.gd`). Nobody sees into, through or out of it: monsters off the players' maps, attack rolls, hiding (`core/sight.gd`). A wind that blows it away is the DM's: the Light tool takes it off | veils | right |
| Goodberry | p. 150: an action to eat one | p. 137: a Bonus Action | Ten in your Gear, each heals 1 hit point, for you or one next to you: the action in 2014, the bonus action in 2024. They aren't taken away after 24 hours | spells_low | **fixed** |
| Grease | p. 150 | p. 137: sorcerers too | 10-ft square, DEX, Prone; entering it later is in the note | srd_kinds, srd_review2 | right |
| Guiding Bolt | p. 151 | p. 138 | 4d6 radiant, +1d6; "Guiding Bolt by …" on the creature: advantage on the next attack on it, a player's or the DM's, which uses it up; gone as the caster's next turn ends | spellcasting, srd_fixes, spells_low | **fixed** |
| Healing Word | p. 153: 1d4, not undead or constructs | p. 139: 2d4 | `core/heal_to.gd`, a bonus action, 60 ft | bonus, heal_back | right |
| Hellish Rebuke | p. 154 | p. 140 | `core/reactions.gd`: 2d10 fire, DEX for half, +1d10 a level; a 2014 tiefling's own at level 2, 3d10. At one you can see within 60 ft, by the DM's map, and not after a hit that knocked you out or did no damage | duet31_fight, hit, srd_kinds, srd_1228_table, srd_1228_sheet | **fixed** |
| Heroism | p. 154: its temporary hit points go when it ends; one more a slot level | p. 140: they stay; one more a slot level | in_app buff, `core/item_play.gd`: one more a slot level in both years; 2014's temporary hit points go when it ends, 2024's stay. Frightened already: that stays on the sheet and does nothing while it lasts, as with Mind Blank and Heroes' Feast (`core/play.gd immune_to`; 2027-01-02) | item_play, spells_low, duet02_spells | **fixed** |
| Hex | — | p. 140 | 1d6 necrotic on every attack that hits it; the ability with disadvantage is asked at the cast and said in History; moved for a bonus action once the cursed one is at 0. Who it is on: out to 90 ft (it took 5; 2027-01-02) | rider, srd_spells, spells_low, srd_1228_sheet, duet02_spells | **fixed** |
| Hideous Laughter | p. 154: not on Intelligence 4 or less | p. 140: no such limit; one more a slot level | WIS, Prone and Incapacitated; the Intelligence limit is in 2014's note only. The save again: as each of its turns ends a line and a button for the DM, with an Undo (`core/turn_due.gd _again`); each time it takes damage too, with advantage (`_hurts`); on a player, that one is asked for by hand. A success ends 2024's Prone too, 2014's stays | srd_spells, srd_review2, spells_low, resave, resave_three | **fixed** |
| Hunter's Mark | p. 155: weapon attacks | p. 141: any attack roll, force | 1d6 on the marked one, moved for a bonus action, only once it's at 0 (`ui/sheet.gd move_mark`). Who it is on: out to 90 ft (it took 5; 2027-01-02) | rider, srd_fixes, srd_1228_sheet, duet02_spells | **fixed** |
| Ice Knife | — | p. 141 | 1d10 piercing, then the burst: DEX, 2d6 cold, +1d6, hit or miss; Elemental Affinity on the burst | srd_second, srd_1228_sheet | **fixed** |
| Identify | p. 155 | p. 142 | Its pearl, as a ritual; the words | materials | at the table |
| Illusory Script | p. 156 | p. 142 | Its ink; the words |  | at the table |
| Inflict Wounds | p. 157: melee attack, 3d10 | p. 143: CON save, 2d10, half | Each year its own, +1d10 | spells_low | right |
| Jump | p. 158: three times as far | p. 143: 30 ft for 10 ft, a Bonus Action | The sheet's jump distances (`core/play.gd jumps`) | moves | **fixed** |
| Longstrider | p. 160 | p. 145 | in_app buff: +10 ft, one more a slot level | item_play | right |
| Mage Armor | p. 160 | p. 145 | in_app buff: 13 + DEX with no armor on; putting armor on ends it, a shield doesn't (`core/play.gd set_equipped`; 2027-01-02) | item_play, duet02_spells | **fixed** |
| Magic Missile | p. 161 | p. 146 | Three darts, one more a slot level, 1d4 + 1 each; each at one of your choice, picked as Scorching Ray's rays are (`ui/sheet.gd _aim_rays`), from a slot, a wand or a scroll. All the darts at one creature are one hit, so one concentration save | spellcasting, srd_fixes, spells_two, everyday | **fixed** |
| Protection from Evil and Good | p. 173 | p. 157: druids too | in_app buff; the DM's card gives a creature of those six types disadvantage on its attacks. Charmed and Frightened are in words | item_play, materials, spells_low | **fixed** |
| Purify Food and Drink | p. 173 | p. 157 | The words, as a ritual too |  | at the table |
| Ray of Sickness | — | p. 158 | 2d8 poison, +1d8, Poisoned on a hit until the end of the caster's next turn, by the caster's turn | srd_area, srd_review2, spells_low | **fixed** |
| Sanctuary | p. 176 | p. 159 | in_app buff: a ward on the one you pick within 30 ft, nobody aimed at; the DM's card says the WIS save as a creature attacks them. An attack ends it (2014: a spell on an enemy too, by hand), in 2024 a spell or damage too | spells_low | **fixed** |
| Searing Smite | — | p. 160 | 1d6 fire, then 1d6 at each of its turns, +1d6; the hit's fire is doubled on a critical hit | srd_second, srd_saves, spells_low | **fixed** |
| Shield | p. 179 | p. 161 | `core/reactions.gd`: +5 AC till your next turn, over the AC the hit was against (its cover too), no Magic Missile | hit, duet31_fight | **fixed** |
| Shield of Faith | p. 179 | p. 162 | in_app buff: +2 AC, 60 ft | item_play, conc | right |
| Silent Image | p. 179 | p. 162 | Concentration; the words |  | at the table |
| Sleep | p. 180: 5d8 hit points, +2d8 | p. 163: WIS save, twice | The pool, and 2024's first save; damage wakes. 2024's second save is a line on the DM's screen as its next turn ends, with Roll and Undo (`core/turn_due.gd _nap`); a player's own phone asks them. Failed, it's Unconscious while the caster concentrates | srd_duet_1224, srd_saves, spells_low, everyday | **fixed** |
| Speak with Animals | p. 181 | p. 164: warlocks too | The words, as a ritual too |  | at the table |
| Thunderwave | p. 187 | p. 169 | 15-ft cube, CON, 2d8 thunder, half, +1d8; the player and the DM's card say it's pushed 10 ft. The token is moved by hand | spellcasting, spells_low | **fixed** |
| Unseen Servant | p. 189 | p. 171 | The words, as a ritual too; it pours wine, not "wind" (2014) | duet30_char | at the table |
## What's left, the ones a table meets most often first

1. (Done 2026-12-25: Magic Missile's darts at more than one creature; 2026-12-26: 2024 Sleep's second save.)
2. Thunderwave's push and Dissonant Whispers' run: said, the token is moved by hand.
3. (Done 2026-12-29: Fog Cloud on the map, 20 ft wider a slot level.)
4. Players caught in a friend's Faerie Fire or 2014's and 2024's Color Spray: Faerie Fire is only words on them, and Blinded
   ends with their own turn, not the caster's.
5. 2014's Sanctuary ending with a spell on an enemy: by hand (Status). Goodberries after 24 hours: by hand.
6. (Done 2026-12-26, save_spell: Hideous Laughter on a player, and a line with a button when they take damage.)
7. The familiar's token. (Chromatic Orb's leap: done 2026-12-28, attune_leap.)
