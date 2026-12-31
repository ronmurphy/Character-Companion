# 2. Species, backgrounds and feats

SRD 5.1 (2014) pages 3–7, 60–61 and 75; SRD 5.2.1 (2024) pages 83–88. Read 2026-12-24, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes. Spells a species gives are read with the spells; grappling itself with combat (section 8).

## Every species

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Each one's size, speed, darkvision, languages (2014) and scores (2014) | p. 3–7 | p. 84–86 | `data/srd_origins.json`, `core/maker.gd _species` | maker | right |
| 2024's species raise no score and give no language | | p. 83 | the same | maker | right |
| The same skill or tool from two sources: pick another of the same kind | p. 60 | (no such rule) | `core/maker.gd twice`, `tools_twice`; `ui/make_quick.gd` asks | srd_origins, tool_picks | **fixed** |
| Traits, spells and uses that come at a later character level | p. 5, 7 | p. 84–86 | `core/maker.gd _species_grown` | maker | right |
| A species' or a feat's own spell, once a long rest without a slot | p. 7 | p. 85–88 | `core/maker.gd _own_spell`; from a PDF, whose rows don't say how often: `core/import_pdf.gd spell_uses`, on a sheet read before too | maker, duet30_char | **fixed** (a PDF's had no end) |
| Age, height, weight | p. 3–7 | (life spans p. 83) | The sheet keeps what an import has | | at the table |

## Their traits

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Resistances (dragonborn, dwarf, tiefling) | p. 3, 5, 7 | p. 84, 86 | `data/srd_origins.json` mods, `core/engine.gd` defenses | maker | right |
| Advantage on some saves: poison, charmed, frightened, magic (Gnome Cunning) | p. 3–6 | p. 84–86 | `core/save_edge.gd`, by the trait's words; a player's 2024 Gnomish Cunning `core/play.gd _always_adv`, 2014's a reminder | srd_kinds, duet30_cast | **fixed** |
| An elf can't be put to sleep by magic | p. 4 | p. 84 | `core/hp_pool.gd _sleepless` | srd_duet_1224 | right |
| Dwarven Toughness: 1 more hit point a level | p. 4 | p. 84 | `data/srd_origins.json` mods | maker | right |
| A dwarf isn't slowed by heavy armor | p. 3 | (gone) | `core/engine.gd` speeds, `sturdy` | srd_fixes | right |
| Lucky / Luck: a 1 on the d20 is rolled again | p. 5 | p. 85 | `core/play.gd lucky`, `luck_dice` | srd_fixes | right |
| Relentless Endurance: 1 HP instead of 0, once a long rest | p. 7 | p. 86 | `core/effects.gd PASSIVES` | hp_rest | right |
| Savage Attacks: one more weapon die on a critical hit | p. 7 | (gone) | `core/play.gd crit_more` | srd_fixes | right |
| Powerful Build: carries as one size larger | (not in the SRD) | p. 85 | `core/engine.gd powerful_build` | srd_origins | **fixed** |
| Powerful Build: advantage to end Grappled | | p. 85 | `core/grapple.gd escape_adv`, on "Escape the grapple" | turn_ways | **fixed** |
| Resourceful: Heroic Inspiration on a long rest | | p. 86 | `core/play.gd long_rest` | srd_origins | **fixed** |
| Adrenaline Rush: Dash as a bonus action, temporary HP = proficiency bonus | | p. 86 | `core/bonus.gd _known`; it only spent a use | bonus_ui | **fixed** |
| Large Form: Large, advantage on Strength checks, 10 ft more, 10 minutes |  | p. 85 | `core/effects.gd TOGGLES`, `core/engine.gd`; the token keeps its size on the map | gifts | **partly**: The token stays Medium on the map: a player's token takes its size from its art, not from core/grapple.gd size_now, so its space and reach don't grow (Enlarge and Reduce the same). [M · sometimes · token size] |
| Draconic Flight: a fly speed for 10 minutes | | p. 84 | `core/effects.gd TOGGLES`, `core/engine.gd` | gifts | **fixed** |
| Stone's Endurance: a reaction, 1d12 + CON off the damage | (not in the SRD) | p. 85 | `core/reactions.gd KNOWN` | hit | right |
| Fire's Burn, Frost's Chill, Hill's Tumble: more on a hit | | p. 85 | `core/gifts.gd ON_HIT`, asked once the DM's device says it hit | gifts | **fixed** |
| Storm's Thunder: a reaction, 1d8 thunder back, no save | | p. 85 | `core/reactions.gd KNOWN`: at one within 60 ft, not after a hit that knocked you out | gifts, srd_1228_table | **fixed** |
| Cloud's Jaunt: teleport 30 ft | | p. 85 | A row in the bonus actions that spends its use; the player moves the token | | right, no check |
| Breath Weapon: an area, a save, dice by level | p. 5: an action, 2d6 to 5d6, once a rest | p. 84: in place of one attack, 1d10 to 4d10 | `core/breath.gd`, `ui/sheet.gd breathe`: from its counter or the turn's Action list, placed and saved against as an area spell is, but no spell. The damage ends 2024's Invisibility and Sanctuary. Another book's dragonborn: its words | class_leftovers, duet31_sheet | **fixed** |
| Stonecunning / Artificer's Lore: twice the proficiency bonus on some History checks | p. 4, 6 | (another trait) | Offered on each History check's row, the sheet's and the DM's, over the proficiency that's in it already: the player says whether it's about that (`core/again.gd lore`) | everyday | **fixed** |
| Stonecunning: tremorsense 60 ft for 10 minutes |  | p. 84 | A row in the bonus actions that spends its use |  | **partly**: Using it spends the use and gives nothing: no 10-minute effect on the sheet and the map shows no creatures within 60 ft (map_shade knows darkvision, blindsight and truesight only). [M · sometimes] |
| Trance: a long rest in 4 hours | p. 4 | p. 84 | The words; the DM's clock adds 8 hours | | at the table |
| High Elf: another cantrip after a long rest | (never changes) | p. 85 | Spells can be changed on the sheet at any time | | at the table |
| Halfling Nimbleness, Naturally Stealthy, Mask of the Wild, Speak with Small Beasts, Tinker | p. 4–6 | p. 85 | The words | | at the table |

## Backgrounds

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Two skills, a tool or languages, gear and coins | p. 60–61 | p. 83 | `core/maker.gd`, `data/srd_origins.json` | maker | right |
| Three scores to raise, and an origin feat | | p. 83 | `core/maker.gd up_ways`, `_origin_feat` | maker | right |
| 50 GP instead of the gear | (no such choice) | p. 83 | `core/maker.gd COINS`, `ui/make_quick.gd _kit_win` | table_rules | **fixed** |
| A background of your own: any two skills, any two tools or languages | p. 60 | (the DM's, p. 83) | A player's own book's background only (`own_background`) |  | **missing**: 2014: let the creator build a background from any two skills and any two tools or languages. [M · sometimes · character details] |
| Traits, ideals, bonds, flaws, with the Acolyte's tables | p. 60–61 |  | Fields on the sheet; no tables to roll on |  | **missing**: The Notes pages are there; no tables to roll or pick traits, ideals, bonds and flaws from (the Acolyte's are the only ones in the free rules). [S · rare · character details] |

## Feats

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Which feats when: level, a score, a feature; once unless it says so | p. 75 | p. 87 | `core/level_up.gd feats`, `lacks` | srd_duet_1223 | right |
| A score that drops under the need takes the feat's benefit away | p. 75 | (no such words) | `core/gifts.gd grappler`; needs go by the score as it stands ([srd-rulings.md](../srd-rulings.md)) | gifts | **fixed** |
| Alert: the proficiency bonus on initiative | | p. 87 | `core/maker.gd _origin_feat` | maker | right |
| Alert: swap initiative with an ally | | p. 87 | A card once you've rolled (`ui/turn_ui.gd _swap_card`, `core/fight.gd swap_with`): the players who have rolled too, until the first turn; not an NPC. One the host refuses is said, and the card comes back | table_rules | **fixed** |
| Magic Initiate: two cantrips and a level 1 spell, free once a long rest | | p. 87 | `core/maker.gd _origin_feat` | maker | right |
| Savage Attacker: a weapon's dice twice, once a turn | | p. 87 | `ui/sheet.gd _damage_roll`, the better roll kept; not a beast's bite in Wild Shape | gifts, duet31_fight | **fixed** |
| Skilled: any three skills or tools | | p. 87 | `core/maker.gd` | tool_picks | right |
| Ability Score Increase: +2 or +1 and +1, 20 at most | p. 60, 75 | p. 87 | `core/level_up.gd` | level_up | right |
| Grappler: advantage against the one you hold | p. 75 | p. 87 | `ui/sheet.gd _target_fx`; a mimic's in `ui/dm_card.gd` | gifts | **fixed** |
| Grappler: pin, both Restrained | p. 75 | (gone) |  |  | **missing**: 2014: an action on a creature you hold, another grapple check, that puts Restrained on both. [M · rare · Grappler] |
| Grappler: Punch and Grab, a hit and a grapple in one |  | p. 87 |  |  | **missing**: 2024: once a turn, when an Unarmed Strike of the Attack action hits, offer the grapple as well as the damage. [M · sometimes · Grappler] |
| Grappler: Fast Wrestler, no extra feet to drag | | p. 87 | `core/reminders.gd holds` | gifts | **fixed** |
| Fighting styles: Archery, Defense, Great Weapon, Two-Weapon | (class pages) | p. 87–88 | `core/maker.gd`, `core/play.gd gwf_die`, `core/engine.gd` | maker, srd_fixes | right |
| Epic boons: a score +1, to 30, only the ones each allows | | p. 88 | `data/srd_classes.json` | srd_origins | **fixed** |
| Boon of Truesight: 60 ft | | p. 88 | `core/engine.gd` senses | srd_origins | **fixed** |
| The other boons' powers (Peerless Aim, Blink Steps, Improve Fate, Overcome Defenses, Free Casting, Merge with Shadows) |  | p. 88 | The words only; level 19 and up |  | **missing**: None of the six powers does anything; each needs its own hook (level 19+). [L · rare · boons] |

## What's left, the ones a table meets most often first

1. 2024's Punch and Grab: a hit and a grapple in one. 2014's pin, both Restrained.
2. 2024's Stonecunning: its tremorsense on the map.
3. Alert's swap with a friendly NPC: the players' phones don't know its mood; the DM can move them.
4. A background of your own; traits, ideals, bonds and flaws with the Acolyte's tables.
5. The boons' powers, level 19 and up.
