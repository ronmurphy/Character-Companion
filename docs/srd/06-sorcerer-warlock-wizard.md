# 6. Sorcerer, Warlock, Wizard

SRD 5.1 (2014) pages 42–55; SRD 5.2.1 (2024) pages 64–82. Read 2026-12-25, both years side by side.
How a section is read, and what the states mean: [srd-reading.md](../srd-reading.md). Checks are the names
`tests/all.sh` takes; `sorcerer_warlock_wizard` is this section's own. The class spell lists go with the spells (by
level); the feature tables (slots, Sorcery Points, invocations known) are in `data/srd_classes.json`.

## All three

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| The class tables, levels 1–20 | p. 42, 46, 52 | p. 65, 71, 77 | `data/srd_classes.json` | maker, level_up | right |
| Hit Die, saves, armor, weapons, skills, starting gear | p. 42, 46, 52 | p. 64, 70, 77 | `data/srd_origins.json`, `core/maker.gd` | maker | right |
| Spellcasting: known, prepared or from the book; the ability; the focus | p. 43, 46, 53 | p. 65, 71, 77 | `core/spell_list.gd`, `core/materials.gd` | spell_add, materials | right |

## Sorcerer

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Innate Sorcery: a minute of advantage and + 1 to the DC, twice a long rest | | p. 66 | `core/effects.gd`, `core/engine.gd` | sneak_innate | right |
| Sorcery Incarnate: again for 2 points; two Metamagic options at once | | p. 66 | The points; two options while Innate Sorcery is on (`core/metamagic.gd most`) | sneak_innate, metamagic | **fixed** |
| Font of Magic: the points | p. 43 | p. 66 | `core/maker.gd class_uses` | maker | right |
| Font of Magic: slots into points, points into slots | p. 43 | p. 66 | `core/slots_back.gd magic`: 2024 asks a sorcerer level for each slot, and a slot into points is free; under the points on the sheet, and in the bonus actions | slots_back | **fixed** |
| Metamagic: which options, how many | p. 44 | p. 66–67 | `core/maker.gd asks` | maker | right |
| Metamagic: one given up for another at a Sorcerer level | not in it | p. 66 | `core/swap_option.gd`, the level-up window's "Swap one you know" (`ui/level_up.gd _swap_part`) | swap_option | **fixed** |
| Metamagic, Quickened Spell | p. 44 | p. 67 | `core/bonus.gd`, `ui/sheet.gd _cast` | srd_fixes | right |
| Metamagic, Subtle Spell | p. 44 | p. 67 | `core/materials.gd`: past what stops a casting | materials | right |
| Metamagic, the other options, asked as the spell is cast | p. 44 | p. 66–67 | `core/metamagic.gd` (which spell takes which, the points, what each does), the buttons in the opened spell (`ui/sheet.gd _meta_box`), `ui/empower.gd` after the damage, Seeking after a miss (`core/again.gd`) | metamagic, duet30_cast | **fixed** |
| Metamagic on Eldritch Blast's beams, and on 2024's True Strike beyond Quickened | p. 44 | p. 66–67 | The words only |  | **missing**: Both are refused with a message: let Distant, Empowered, Quickened and Seeking go on the beams, and the others that fit on 2024's True Strike. [M · sometimes] |
| Heightened on damage that comes later (Moonbeam); any on a ritual or a readied spell; Empowered on Prismatic Spray's rays | p. 44 | p. 66–67 | The first says "Tell the DM who"; the others aren't asked | | at the table |
| Sorcerous Restoration: 2014 4 points a short rest (20); 2024 half the level, once a long rest (5) | p. 44 | p. 66 | `core/class_play.gd restoration` | sorcerer_warlock_wizard | **fixed** |
| Arcane Apotheosis |  | p. 66 | The words only |  | **missing**: 2024: while Innate Sorcery is on, one Metamagic option a turn costs no points. [S · rare] |
| Draconic, Dragon Ancestor: a dragon picked, Draconic spoken | p. 44 | | `core/maker.gd asks`: it was never asked. One made before is asked when the sheet opens | sorcerer_warlock_wizard | **fixed** |
| Draconic, twice the proficiency on Charisma checks with dragons | p. 44 | | The words only | | at the table |
| Draconic Resilience: hit points, AC | p. 45 | p. 69 | `core/maker.gd class_mods` | maker | right |
| Draconic Spells | | p. 70 | `data/srd_origins.json` sub_spells | spell_add | right |
| Elemental Affinity: CHA on one damage roll | p. 45 | p. 70 | `core/class_play.gd spell_more`, `ui/sheet.gd`: Ice Knife's burst and one of Prismatic Spray's rays too; a scroll's or a wand's spell as well | sorcerer_warlock_wizard, srd_1228_sheet, duet30_cast | **fixed** |
| Elemental Affinity: 2024 resistance; 2014 for a point, an hour | p. 45 | p. 70 | 2024's, always; 2014's is a switch for a sorcery point, an hour, in Status and beside the spell's Metamagic (`core/effects.gd` TOGGLES) | srd_duet_1224, small_rules | **fixed** |
| Dragon Wings: 2014 as fast as you walk; 2024 60 ft, an hour, 3 points for another | p. 45 | p. 70 | `core/effects.gd`, `core/bonus.gd`, `core/engine.gd` | sorcerer_warlock_wizard | **fixed** |
| Draconic Presence | p. 45 |  | The words only |  | **missing**: 2014, level 18: 5 points for a 60 ft aura of awe or fear, WIS saves, concentration a minute. [M · rare] |
| Dragon Companion: Summon Dragon without its material, once free |  | p. 70 | The material, yes (`core/materials.gd`) | materials | **partly**: No free cast a long rest (core/maker.gd sub_uses hasn't it), and no choice to cast it without concentration for 1 minute. [S · rare] |

## Warlock

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Pact Magic: its slots, back on a short rest | p. 46 | p. 71–72 | `core/play.gd short_rest` | hp_rest | right |
| Eldritch Invocations: which, their prerequisites, what they do | p. 48–50 | p. 71–74 | `core/invocations.gd`; 2024's Fiendish Vigor gives the most its dice can (`ui/sheet.gd _buff_cast`) | invocations, duet30_cast | **fixed** |
| Eldritch Invocations: one given up for another at a Warlock level (2024: not one that another needs) | p. 48 | p. 71 | `core/swap_option.gd`, the same button | swap_option | **fixed** |
| Repelling Blast: 10 ft away | p. 49 | p. 74 | `core/class_play.gd repels`: the DM's device moves it, as the Push mastery, beside what the cantrip itself leaves (Chill Touch); 2014 any size | class_leftovers, duet30_cast | **fixed** |
| Lifedrinker: 2014 CHA necrotic on each hit; 2024 1d6 once a turn, a type picked | p. 49 | p. 73 | `core/class_play.gd lifedrinker`; 2024 also asks for a Hit Die to heal (`ui/sheet.gd _drink_heals`), when that hit drops it too | sorcerer_warlock_wizard, duet30_cast | **fixed** |
| Eldritch Smite: a pact slot, 1d8 and 1d8 a slot level, Prone | | p. 72 | `core/class_play.gd eldritch_smite`; Prone is said on the DM's card and set by the DM | sorcerer_warlock_wizard | **fixed** |
| Pact of the Blade: proficient with the pact weapon; 2024 CHA to attack with it | p. 47 | p. 73 | `core/class_play.gd pact_item` | sorcerer_warlock_wizard | **fixed** |
| Pact of the Blade: 2014 a magic weapon; 2024 a damage type of your choice | p. 47 | p. 73 | 2014's counts as magic (`core/engine.gd`); 2024's asks as Sacred Weapon does (`ui/sheet.gd _pact_hit`) | class_leftovers | **fixed** |
| Pact of the Chain, Pact of the Tome | p. 47–48 | p. 73–74 | `core/invocations.gd`, `core/maker.gd`; 2024's book has other spells after a rest if you like (`core/swap_option.gd book_swaps`), 2014's Book of Ancient Secrets lets you cast your own rituals (`core/play.gd can_ritual`) | invocations, duet30_cast | **fixed** |
| Magical Cunning: half the pact slots back, a minute | | p. 72 | `core/class_play.gd cunning`, under its circle on the sheet | sorcerer_warlock_wizard | **fixed** |
| Contact Patron | | p. 72 | `data/srd_origins.json` class_spells; its free casting makes the save by itself (`ui/sheet.gd _cast`) | maker, duet30_cast | **fixed** |
| Mystic Arcanum | p. 48 | p. 72 | `core/maker.gd`, `core/spell_list.gd`; one at each level is counted, and said when one waits or there are two | maker, spell_add, duet02_maker | **fixed** |
| Eldritch Master: all the pact slots | p. 48 | p. 72 | `core/class_play.gd cunning` | sorcerer_warlock_wizard | **fixed** |
| Fiend, Expanded Spell List | p. 50 | | `core/spell_list.gd FIEND_2014` | sorcerer_warlock_wizard | **fixed** |
| Fiend Spells, always prepared | | p. 76 | `data/srd_origins.json` sub_spells | spell_add | right |
| Fiend, Dark One's Blessing: temporary hit points when a creature falls; 2024 within 10 ft of you too | p. 50 | p. 76 | `core/table_net.gd _blessed_by`, by the map's scale | sorcerer_warlock_wizard, duet_spells | **fixed** |
| Fiend, Dark One's Own Luck: a d10 on a check or save | p. 50 | p. 76 | `core/again.gd`, on the roll's card; initiative too | sorcerer_warlock_wizard, again | **fixed** |
| Fiend, Fiendish Resilience: a resistance picked after a rest | p. 51 | p. 76 | `core/effects.gd resilience`, asked as a rest ends | sorcerer_warlock_wizard | **fixed** |
| Fiend, Hurl Through Hell | p. 51 | p. 76 | `core/class_play.gd hurl`: asked once it hit; 2024's save is the DM's device's. The creature stays on the map while it's gone | sorcerer_warlock_wizard, class_leftovers | **fixed** |

## Wizard

| Rule | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Rituals from the book, not prepared | p. 53 | p. 78 | `core/play.gd can_ritual` | run_tests | right |
| The spellbook: six spells and two a level; copying one, 50 gp and 2 hours a level | p. 53–54 | p. 77–78 | `core/spell_list.gd`. One the DM gives ("Free") takes none of the two | spell_add, duet30_char | **fixed** |
| Arcane Recovery: slots back, half the level in all | p. 53 | p. 78 | `core/slots_back.gd recovery`: asked as a short rest ends, or from its counter | slots_back | **fixed** |
| Scholar: an Expertise | | p. 78 | `core/maker.gd expertise_at` | maker | right |
| Memorize Spell: one prepared spell changed on a short rest | | p. 79 | The Book's diamonds, by hand | | at the table |
| Spell Mastery | p. 53 | p. 79 | The words only |  | **missing**: Pick a level 1 and a level 2 spell of the book, castable at that level without a slot. [M · rare · high wizard] |
| Signature Spells | p. 54 | p. 79 | The words only |  | **missing**: Pick two level 3 spells: always prepared, each once without a slot until a short or long rest. [M · rare · high wizard] |
| Evocation Savant: 2014 copying for half | p. 54 | | `core/spell_list.gd copy_half` | sorcerer_warlock_wizard | **fixed** |
| Evocation Savant: 2024 two evocation spells free, one more at each new slot level | | p. 82 | `core/spell_list.gd casters` | sorcerer_warlock_wizard | **fixed** |
| Sculpt Spells | p. 54 | p. 82 | `core/area.gd sculpt_max`, `ui/area_place.gd`: any creature you see in it, a friend the DM runs too | run_tests, duet30_cast | **fixed** |
| Potent Cantrip: half on a save made; 2024 on a miss too | p. 54 | p. 82 | `core/class_play.gd potent_cantrip` | sorcerer_warlock_wizard | **fixed** |
| Empowered Evocation: INT on one damage roll | p. 54 | p. 82 | `core/class_play.gd spell_more`, once a casting: not again when the Arcane Sword or Hand attacks later; from a scroll or a wand too | sorcerer_warlock_wizard, srd_1228_sheet, duet30_cast | **fixed** |
| Overchannel | p. 54 | p. 82 | The words only |  | **missing**: Offer the most damage on a wizard spell of level 1 to 5, and the growing necrotic damage from its second use on. [M · rare · high wizard] |

## What's left, the ones a table meets most often first

1. Metamagic on Eldritch Blast's beams (Distant, Empowered, Quickened, Seeking), and on 2024's True Strike.
2. High levels: Overchannel, Spell Mastery, Signature Spells, Draconic Presence, Dragon Companion, Arcane Apotheosis.
3. (Done 2026-12-26: giving an invocation, a Metamagic option or a 2024 Fighter's style up for another, `core/swap_option.gd`.)
