# 3. Barbarian, Bard, Cleric

SRD 5.1 (2014) pages 8–18; SRD 5.2.1 (2024) pages 28–40. Read 2026-12-24, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes. The class spell lists go with the spells (by level); the feature tables (levels,
proficiency bonus, slots, cantrips, spells known or prepared, Rages, dice) are in `data/srd_classes.json`,
made from the books by `tools/srd_classes.py`.

## All three

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The class tables, levels 1–20 | p. 8, 11, 15 | p. 28, 30, 36 | `data/srd_classes.json` | maker, level_up | right |
| Hit Die, saves, armor, weapons, skills | p. 8, 11, 15 | p. 28, 30, 36 | `data/srd_origins.json`, `core/maker.gd` | maker | right |
| Starting gear | p. 8, 11, 15 | p. 28, 30, 36 | `data/srd_origins.json` kits. 2014's cleric picks scale mail, leather, or chain mail (a Life cleric's trained: `core/maker.gd kit_ok`) | maker, duet30_char | **fixed** (scale mail only) |
| Coins instead of the gear | (no such choice) | p. 28, 30, 36 | `core/maker.gd COINS`, `ui/make_quick.gd _kit_win` | table_rules | **fixed** |
| What a second class trains you in | (p. 57) | p. 28, 30, 36 | `core/multiclass.gd` | multiclass, srd_duet_1223 | right |

## Barbarian

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Rage: resistance, advantage on Strength checks and saves, more damage, no spells, no heavy armor | p. 8 | p. 28 | `core/effects.gd TOGGLES`, `core/engine.gd` | srd_fixes | right |
| Rage damage: 2014 melee only, 2024 a thrown weapon and an Unarmed Strike too | p. 8 | p. 29 | `core/engine.gd` attacks, `thrownDamage` | srd_fixes | right |
| How long a Rage lasts and what keeps it going | p. 8 | p. 29 | `core/effects.gd` `rage_turn_end`, `rage_kept`. 2024: a foe made to save keeps it going too, by Intimidating Presence, Turn Undead, Divine Spark or Abjure Foes (`ui/turn_ui.gd _rage_saves`, 2027-01-02) | srd_fixes2, class_play, duet02_fight | **fixed** |
| One Rage back on a short rest | | p. 29 | `core/play.gd short_rest` | class_play | right |
| Unlimited Rages at 20 | p. 8 | (6, p. 28) | `core/effects.gd endless_rage`; the maker, the level-up and the sheet say "unlimited" | class_play, duet30_char | **fixed** |
| Unarmored Defense: 10 + DEX + CON, shield allowed | p. 8 | p. 29 | `core/engine.gd` AC | maker | right |
| Weapon Mastery: 2 kinds, 3 at 4, 4 at 10 | | p. 28–29 | `core/mastery.gd COUNT` | mastery | right |
| Reckless Attack: advantage both ways; 2014 melee, 2024 any Strength attack | p. 8 | p. 29 | `core/effects.gd TOGGLES`, `ui/sheet.gd _reckless_ab`: 2014's only on your own turn, 2024's until your next one | srd_fixes, duet30_cast | **fixed** |
| Danger Sense: advantage on DEX saves (2014: against what you can see) | p. 8–9 | p. 29 | 2024's counted (`core/play.gd _always_adv`), 2014's a reminder on the save card (`core/maker.gd class_mods`) | class_play, duet30_cast | **fixed** |
| Primal Knowledge: a skill, and five skills by Strength while raging | | p. 29 | `core/maker.gd asks`, `core/engine.gd` | srd_duet_1224 | right |
| Extra Attack, Fast Movement | p. 9 | p. 29 | `core/table_net.gd per_action`, `core/engine.gd` | turn_lock, maker | right |
| Feral Instinct: advantage on initiative; 2014 acts when surprised by raging | p. 9 | p. 29 | `core/maker.gd class_mods`, `core/table_net.gd feral_instinct` | surprise | right |
| Instinctive Pounce: half your Speed with the Rage's bonus action | | p. 29 | The feet added to the turn's, opportunity attacks and all (`ui/turn_ui.gd _bonus_do`) | everyday | **fixed** |
| Brutal Critical: 1, 2, 3 more dice at 9, 13, 17 | p. 9 | (gone) | `core/play.gd crit_more` | srd_fixes | right |
| Brutal Strike: no advantage, +1d10 and an effect; 2d10 and two effects at 17 | | p. 29–30 | Built 2026-12-24: a button on the turn's bar, the effect asked after the hit (core/class_play.gd brutal; ui/sheet.gd _brutal_ask). Sundering Blow's +5 is used by the next attack roll of someone else, a natural 1 too (`ui/hit_card.gd sundered`, 2027-01-02) | channel, duet02_fight | **fixed** |
| Relentless Rage: a CON save at 0 HP, DC 10 and 5 more each time | p. 9 | p. 30 | `core/play.gd zero_hp`; the app rolls it | class_play | **fixed** |
| Persistent Rage: doesn't end early | p. 9 | p. 30 | `core/effects.gd persistent` | class_play | **fixed** |
| Persistent Rage: all Rages back at initiative, once a long rest | | p. 30 | `core/play.gd at_initiative`, when none is left | class_play | **fixed** |
| Indomitable Might: a Strength check (2024: a save too) is never under the score | p. 9 | p. 30 | `core/class_play.gd might` | class_play | **fixed** |
| Primal Champion: STR and CON +4, to 24 (2024: 25) | p. 9 | p. 30 | `core/maker.gd class_mods` | srd_review2 | right |
| Berserker, Frenzy: a melee attack as a bonus action; Exhaustion after | p. 9 | (another rule) | `ui/turn_ui.gd _bonus_mark`; the Exhaustion by hand | srd_fixes | right, the Exhaustion at the table |
| Berserker, Frenzy: d6s equal to the Rage bonus, once a turn, with Reckless Attack | | p. 30 | `core/class_play.gd frenzy`, `ui/sheet.gd _turn_rider` | class_play | **fixed** |
| Berserker, Mindless Rage: no Charmed or Frightened while raging | p. 10 | p. 30 | `core/play.gd rage_mind`, `immune_to` | class_play | **fixed** |
| Berserker, Retaliation: a melee attack as a reaction to damage from within 5 ft | p. 10 | p. 30 | The hit card says it; the swing is made by hand. Not after a hit that knocked you out (`core/reactions.gd AFTER`) | srd_1228_table | **partly**: The hit card offers it and spends the reaction, but doesn't check the 5 ft nor open a melee attack on that creature as the opportunity attack's card does. [M · rare · reaction attack] |
| Berserker, Intimidating Presence: a WIS save or Frightened | p. 10: an action, one creature | p. 30: a bonus action, 30 ft around | `ui/turn_ui.gd dread`, in Channel Divinity's window; the DM's screen rolls (`core/class_play.gd DREAD`). 2014: over as the barbarian's next turn ends, an action then keeps it up with no save, one that saved is greyed out; that it ends out of sight or past 60 ft is a word on the DM's card. 2024: the save again as each of its turns ends, a button for the DM (`core/turn_due.gd _again`); a Rage once its own use is gone. An NPC may be chosen too (`core/oath.gd foes`) | everyday, srd_1228_table | **fixed** |

## Bard

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Spellcasting: known (2014) or prepared (2024), ritual, focus | p. 12 | p. 32 | `core/spell_list.gd` | spell_add | right |
| Bardic Inspiration: d6, d8, d10, d12; one die each; 10 minutes or an hour; before or after the roll | p. 12 | p. 31 | `core/bonus.gd`, `core/play.gd inspired` | srd_inspire, bonus | right |
| Its uses: CHA, at least 1; back on a long rest, from 5 on a short one | p. 12 | p. 31 | `core/maker.gd class_uses` | maker | right |
| Font of Inspiration: a spell slot for one use, no action | | p. 32 | `core/class_play.gd font`: a button on its row and on the sheet | class_play | **fixed** |
| Jack of All Trades: half the bonus on other checks; 2014 on initiative too | p. 12 | p. 32 | `core/engine.gd` | srd_fixes | right |
| Song of Rest: a d6 (d8, d10, d12) more for each who spends Hit Dice | p. 12 | (gone) | `core/class_play.gd song`, `core/table_net.gd song_here`, `ui/sheet.gd _song_roll` | class_play | **fixed** |
| Expertise at 3 and 10 (2024: 2 and 9) | p. 13 | p. 32 | `core/maker.gd expertise_at`; one whose skill has gone moves to another they're trained in, `keep_expertise`; 2014's at 3 may go on a skill Lore brings then | build_plan, duet02_maker, duet02_rules | **fixed** |
| Countercharm: 2014 an action, advantage within 30 ft; 2024 a reaction, the failed save again | p. 13 | p. 33 | 2014: an action in the turn's list; friends' phones give the advantage while it lasts (`core/table_net.gd my_charm`, `charmer`). 2024: on the failed save's card, the bard's player saying yes at the table (`core/again.gd`). Players' saves only: a creature on the party's side rolls on the DM's device, which doesn't ask. 2014's ends in a Silence too, 2024's doesn't name it (2027-01-02) | everyday, duet02_fight | **fixed** |
| Magical Secrets: any class's (2014), Cleric, Druid and Wizard lists (2024) | p. 13 | p. 33 | `core/spell_list.gd` | spell_add, srd_review2 | right; 2014's count of two at 10, 14 and 18 isn't watched |
| Superior Inspiration: at initiative, one (2024: two) ready | p. 13 | p. 33 | `core/play.gd at_initiative` | class_play | **fixed** |
| Words of Creation: Power Word Heal and Kill prepared, a second target |  | p. 33 | `data/srd_origins.json` class_spells; the second target by hand |  | **partly**: Always prepared, yes; the cast doesn't ask for a second creature within 10 ft of the first. [S · rare] |
| Lore, three skills | p. 13 | p. 35 | `core/maker.gd asks`; 2014: asked before the Expertise of the same level, which may go on one of them | build_plan, duet02_rules | **fixed** |
| Lore, Cutting Words: a reaction, the die off an attack, check or damage roll | p. 13 | p. 36 | On a hit on you or another player: the bard's phone asks, off the attack or off the damage (`core/reactions.gd cutting`, `core/table_net.gd _cut_in`), when that can change something; a creature's hit, not a trap's. The hit is worked out again from its roll: the cut, then resistance, then a half (`_fix_part`). 2014 tells the DM when it's immune. Not off a check, nor off damage with no attack roll. 2014: not from inside a Silence, nor on a creature in one | table_rules, duet30_fight | **partly**: Not offered on a creature's ability check, nor on damage with no attack roll (line 185 needs roll > 0). [M · sometimes] |
| Lore, Additional Magical Secrets / Magical Discoveries at 6 | p. 13 | p. 35 | `core/spell_list.gd`; a spell of theirs that a species or feat made always ready isn't one of the two | spell_add, duet31_fight | **fixed** |
| Lore, Peerless Skill: the die on your own check (2024: an attack too, kept on a failure) | p. 14 | p. 35 | `core/again.gd`, on the roll's card; 2024's missed attack once the DM's device says it missed | again | **fixed** |

## Cleric

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Spellcasting: prepared, WIS + level (2024: the table) | p. 15 | p. 36 | `core/spell_list.gd` | spell_add | right |
| Divine Order: Protector or Thaumaturge | | p. 37 | `core/maker.gd ORDERS`, `core/spell_list.gd _extra_cantrip` | build_plan | right |
| Channel Divinity: uses, and what brings them back | p. 16 | p. 37 | `core/maker.gd class_uses`, `core/play.gd short_rest` | srd_fixes, class_play | right |
| Turn Undead: a WIS save, turned a minute (2024: Frightened and Incapacitated) | p. 16 | p. 37 | Built 2026-12-24: one window; the DM's device rolls, and adds the undead the players don't know about (core/channel.gd, ui/channel.gd) | channel | **fixed** |
| Destroy Undead: CR 1/2, 1, 2, 3, 4 at 5, 8, 11, 14, 17 | p. 17 | (gone) | Built 2026-12-24, by the stat block's CR (core/channel.gd records) | channel | **fixed** |
| Sear Undead: WIS d8s radiant to those who fail | | p. 37 | Built 2026-12-24: one roll, for each that fails; it doesn't end the turning | channel | **fixed** |
| Divine Spark: 1d8 + WIS (2, 3, 4 dice at 7, 13, 18), heal or a CON save | | p. 37 | Built 2026-12-24: an ally or a foe, half on a made save | channel | **fixed** |
| Blessed Strikes: Divine Strike or Potent Spellcasting | | p. 38 | `core/maker.gd BLESSED`, asked at 7 | class_play | **fixed** |
| Divine Strike: 1d8 once a turn, 2d8 at 14; 2024 radiant or necrotic, asked | p. 17 (Life, 8) | p. 38 | `core/class_play.gd divine_strike`, `ui/sheet.gd _turn_rider` | class_play | **fixed** |
| Potent Spellcasting: WIS on a cleric cantrip's damage | | p. 38 | `core/class_play.gd potent`, `core/engine.gd` | class_play | **fixed** |
| Improved: temporary HP, twice WIS, to someone within 60 ft | | p. 38 | `ui/sheet.gd _vital_ask`, once the DM's device says the cantrip did damage | class_leftovers | **fixed** |
| Divine Intervention: d100 under the level (2024: a spell of level 5 or lower, free) | p. 17 | p. 38 | `ui/sheet.gd intervene`, from its counter or the turn's Action list: the d100 and its 7 days, or the spell; Wish at 20 | class_leftovers | **fixed** |
| Life, domain spells | p. 17 | p. 40 | `data/srd_origins.json` sub_spells | class_play | right |
| Life, heavy armor | p. 17 | (Protector) | `core/maker.gd class_mods` | class_play | right |
| Life, Disciple of Life, Blessed Healer, Supreme Healing | p. 17 | p. 40 | `core/heal_to.gd life`, `ui/sheet.gd _cast`, `core/ally.gd heal` | class_play | **fixed** |
| Life, Preserve Life: 5 × level among the hurt within 30 ft, none above half | p. 17 | p. 40 | Built 2026-12-24: shared out, the worst hurt first; it stops at half on the healed one's own device | channel | **fixed** |

## What's left, the ones a table meets most often first

1. Cutting Words off an ability check, and off damage with no attack roll (a breath): each creature hurt is a line of
   its own, so the bard's phone doesn't know they were one roll.
