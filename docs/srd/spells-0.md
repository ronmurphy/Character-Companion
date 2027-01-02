# Spells: cantrips

SRD 5.1 (2014) pages 105–113 (the lists), 114–190; SRD 5.2.1 (2024) pages 33–79 (the lists), 107–172. Read and fixed 2026-12-25, both years
side by side: 24 cantrips in 2014, 27 in 2024. The words, ranges, components and classes in `data/srd_spells.json` were compared with
both PDFs by script. *Ran*: seen in a headless run of the sheet at a table; the rest is from the code.

## For all of them

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Dice at character levels 5, 11, 17, all classes together | p. 114–190 | p. 107–172 | `core/engine.gd compute`; *ran* at 1, 4, 5, 10, 11, 16, 17, 20 with Druid 3 / Sorcerer | | right, no check |
| Eldritch Blast's beams: 2, 3, 4 | p. 139 | p. 127 | `ui/sheet.gd _beams` (all classes together) | srd_fixes, turn_lock | right |
| Which class has which cantrip | p. 105–113 | p. 33–79 | `data/srd_spells.json` classes: every list the same | | right, no check |
| The heading over what grows | "At higher levels" words | "Cantrip Upgrade" | `tools/srd_spells.py apply_fixes`: each year its own words (2024's 15 said "Using a Higher-Level Spell Slot") | cantrips | **fixed** |

## A to Z

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Acid Splash | p. 114: 60 ft, one creature or two within 5 ft of each other, DEX or 1d6 acid | p. 107: a 5-ft-radius sphere | 2024 placed on the map; 2014 asks for a second creature when a foe is within 5 ft of the first (`ui/target_pick.gd foe_beside`), one roll, a save each | sorcerer_warlock_wizard, cantrips | right; 2014's second **fixed** |
| Chill Touch | p. 124: ranged, 120 ft, 1d8; no healing until your next turn starts; undead: disadvantage against you | p. 115: melee, touch, 1d10; no healing until your next turn ends | A hit marks it (`core/mastery.gd OF_SPELL`, `core/fight.gd mast_put`): a player's heal gives it nothing (`core/table_net.gd _heal_tok_in`), 2014's undead rolls with disadvantage against you (`ui/dm_card.gd adv_rules`) | cantrips | **fixed**; on a player's character still words |
| Dancing Lights | p. 133: concentration, a minute; bonus action moves them | p. 121 | Concentration; its lights aren't on the map | | at the table |
| Druidcraft | p. 138 | p. 126 | The words | | at the table |
| Eldritch Blast | p. 139: 120 ft, 1d10 force a beam | p. 127 | `ui/sheet.gd rail_attack`, a tap a beam | srd_fixes, turn_lock | right |
| Elementalism | — | p. 127 | The words | | at the table |
| Fire Bolt | p. 144: 120 ft, 1d10 fire | p. 132 | `ui/sheet.gd _cast`, `rail_attack` | srd_fixes | right |
| Guidance | p. 151: a d4 on one check, then it ends | p. 138: a skill picked; 1d4 on each of its checks | Who it's for is asked. 2014: offered on a check or initiative (`core/again.gd has`), and used it ends. 2024: the skill is asked, its checks have the d4 (`ui/sheet.gd _d20`, `ui/door_card.gd _again`) | cantrips | **fixed** |
| Light | p. 159: touch, an hour, 20 ft bright and 20 more; DEX when a foe holds it | p. 144: no save, not one somebody else carries | `ui/sheet.gd _cast` asks where it shines from: on what you hold (by the Light button too, for the action), on what somebody else has, or at a spot; it lasts an hour by the DM's clock and ends when cast again (`core/shine.gd`). 2014's cast no longer asks for an enemy (`ui/target_pick.gd spell_reach`). Lit from the Light button it is a casting too: not in a Silence, a Rage or armour you aren't trained with, and it ends Invisible and hiding (`ui/light_pick.gd`; 2027-01-02) | light_cast, gear_in_use, cantrips, duet02_spells | **partly**: in 2014 a hostile holder's DEX save is said, not sent. [S · rare · light on cast] |
| Mage Hand | p. 160 | p. 145 | The words | | at the table |
| Mending | p. 164: a minute | p. 148 | Takes no action in a turn. 2014's text said "no longer than 1 foot" | duet30_char | **fixed** (a word) |
| Message | p. 164: V, S, M | p. 148–149: S, M; druids too | The words | | at the table |
| Minor Illusion | p. 164–165 | p. 149 | The words | | at the table |
| Poison Spray | p. 169: 10 ft, CON or 1d12 poison | p. 153: 30 ft, a ranged attack | Each year its own | | right, no check |
| Prestidigitation | p. 170 | p. 154 | The words | | at the table |
| Produce Flame | p. 172: an action, a light for 10 minutes; hurled at the cast or later as an action, 30 ft, 1d8 fire; that ends it | p. 156: a bonus action; then a Magic action each time to hurl it, 60 ft | The cast lights it, on you and in the Light button; 2014 asks "hurl it now?". Hurled from Attacks with your action, 30 or 60 ft; 2014's goes out, 2024's burns on and can't be hurled before it's cast (`ui/sheet.gd _cast`, `core/srd_spells.gd hurl_ft`) | cantrips, druid_fighter_monk | **fixed** |
| Ray of Frost | p. 174: 60 ft, 1d8 cold, 10 ft slower until your next turn starts | p. 157 | A hit takes 10 ft off the creature's speed till then (`core/mastery.gd OF_SPELL`). It adds to the Slow mastery's 10 ft and Frost's Chill's (`core/fight.gd slows`) | cantrips, duet_options | **fixed**; on a player's character still words |
| Resistance | p. 175: a d4 on one save, then it ends | p. 158: a damage type; 1d4 less of it, once a turn | Who it's for is asked, no enemy any more. 2014: offered on a save (`core/again.gd has`), and used it ends. 2024: the type is asked; a hit of it, or one typed on the HP pad, is 1d4 less, once a turn in a fight (`core/play.gd resisted`) | cantrips | **fixed** |
| Sacred Flame | p. 176: 60 ft, DEX or 1d8 radiant, cover doesn't help | p. 159: half and three-quarters cover don't | `ui/sheet.gd _cast`, `core/cover.gd spell_ignores` | cover, play_test | right |
| Shillelagh | p. 179: a bonus action, a minute: your casting ability, d8, magical | p. 162: d8, d10 at 5, d12 at 11, 2d6 at 17; Force if you like | On the first club or quarterstaff in hand while it lasts (`core/engine.gd _spell_weapons`); 2024 asks force or the weapon's own type (`ui/sheet.gd _sacred_hit`). In the off hand too | cantrips, checks_combat, duet_options | **fixed** |
| Shocking Grasp | p. 179: 1d8 lightning; advantage on metal armor; no reactions until its next turn starts | p. 162: no opportunity attacks until then | The mark on a hit, each year its own; 2014's advantage by the armor in the creature's stat block (`ui/sheet.gd _target_fx`) | cantrips | **fixed**; a player's character, or a creature whose block names no armor: at the table |
| Sorcerous Burst | — | p. 163: 120 ft, 1d8 of a picked type; each 8 rolls another, at most your modifier | Rolled with the damage, from the cast and from Attacks (`ui/sheet.gd _burst`); with your own dice the pad asks for each 8 there may be | cantrips, sorcerer_warlock_wizard | **fixed** |
| Spare the Dying | p. 181: touch | p. 163: 15 ft, 30 at 5, 60 at 11, 120 at 17 | `ui/turn_ui.gd spare_the_dying`, players only; the card says the range of your level now (`core/engine.gd`) | table_net, cantrips | **partly**: Only players at 0 HP can be picked: a creature or NPC token at 0 HP that isn't dead can't be made Stable (the app has no dying creature, a token at 0 is just down). [M · rare] |
| Starry Wisp | — | p. 165: 60 ft, 1d8 radiant; Dim Light 10 ft and no good from Invisible until your next turn ends | A hit marks it: Invisible gives it nothing (`core/fight.gd lit`), and the chip says it sheds light | cantrips | **fixed**; its light isn't drawn on the map |
| Thaumaturgy | p. 187 | p. 169: Booming Voice, advantage on Intimidation for a minute | 2024 asks which wonder; Booming Voice gives the advantage while it lasts (`data/in_app.json`). The rest, and all of 2014's, is the words | cantrips | **fixed** |
| True Strike | p. 189: 30 ft, concentration, a round; advantage on your first attack on it next turn | p. 171: one attack with the weapon as part of the cast, by your casting ability, Radiant if you like, + 1d6 at 5, 2d6 at 11, 3d6 at 17 | 2014 remembers who it's at: advantage on your first attack on it in your next turn, then it's over (`ui/sheet.gd _target_fx`). 2024's cast makes the attack (`ui/sheet.gd _true_strike`, `core/engine.gd _spell_weapons`), with Innate Sorcery's advantage. 2014 asks who it is at, within 30 ft, and lasts into your next turn by the clock, over as that turn ends (`core/table_net.gd _grow_turns`; 2027-01-02). 2024's hit cleaves as any does, the second attack being the weapon's own (`_plain_swing`, 2027-01-02) | cantrips, materials, duet30_cast, duet02_spells, duet02_fight | **fixed** |
| Vicious Mockery | p. 189–190: 60 ft, WIS or 1d4 psychic and disadvantage on its next attack | p. 171–172: 1d6 | A failed save marks it till its own next turn ends; the DM's card rolls its next attack with disadvantage (`core/mastery.gd OF_SPELL`) | cantrips, srd_data, monster_cast, duet31_fight | **fixed**; a monster's marks a player too, on their phone's save or by the DM's own Failed |

## What's left, the ones a table meets most often first

1. Casting Light doesn't light your token by itself: that's still the Light button.
2. Spare the Dying on an NPC at 0 HP: the app has no dying NPC, only players make death saves.
3. What these cantrips leave behind when they hit a player's character (a DM's monster or mage casting them): the words, not a mark.
4. Starry Wisp's 10 ft of dim light on the map.
5. A roll made by the assistant (`core/agent_tools.gd`) leaves out Guidance's d4, as it does Bless's.
