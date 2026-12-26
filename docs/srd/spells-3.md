# Spells: level 3

SRD 5.1 (2014) pages 115-192, SRD 5.2.1 (2024) pages 108-174. Read 2026-12-25: 42 spells in each year, the same 42 names.
Every text and header compared with the PDF by a script (word by word), the class lists too: 2014 pages 105-113 and each
2024 spell's own line. The lists are right in both years. "Run" = cast headless from a real sheet at a table, both years.
Aura of Vitality isn't in either SRD.

| Spell | 2014 | 2024 | In the app | Check | State |
|---|---|---|---|---|---|
| Animate Dead | p. 115. 1 minute, 10 ft; skeleton or zombie; bonus action commands within 60 ft; 24 hours; +2 a slot level | p. 108. The same; with no command it Dodges | Slot spent only: no creature made, no 24 hours kept | | missing |
| Beacon of Hope | p. 121. 30 ft, any number; advantage on WIS and death saves, most healing | p. 112. The same | `data/in_app.json` buff, `core/item_play.gd heal_max`, `core/save_edge.gd` for creatures; nobody to attack asked for after who it's for (`ui/sheet.gd _cast`) | spells_three | **fixed** |
| Bestow Curse | p. 121. Touch, WIS save, one of four curses; slot 4: 10 minutes; 5, 7, 9: 8 h, 24 h, dispelled, no concentration | p. 112. The same; curse 3 is a forced Dodge | `data/in_app.json fails`: which curse is asked, its WIS save goes to the DM's card with it. The extra 1d8 asks for no save (`ui/sheet.gd _spell_saves`). Longer times: `NO_CONC`, `core/play.gd longer_at` | spells_three, clock, srd_duet_1223 (times) | **fixed** |
| Blink | p. 122. d20 at each turn's end, 11+ | p. 113. d6, 4-6 | On the Status card; a roll as each of your turns ends (`core/table_net.gd _blink_turn`, `ui/sheet.gd blink_roll`), and you're back as the next starts, said to the table | spells_three | **fixed** |
| Call Lightning | p. 123. 5 ft round a point, DEX, 3d10, half; again with the action; +1d10 in a storm | p. 114. The same | `core/area.gd BY_NAME`, `AGAIN_COST`, `roll_later`; the cast asks if you're outdoors in a storm: 1d10 more with every bolt (`ui/sheet.gd _dice_at`) | spells_three, srd_damage | **fixed** |
| Clairvoyance | p. 124. 10 minutes, 1 mile, 100 gp focus | p. 115. 10 minutes; a bonus action switches | The data has the book's time in both years | spells_high | **fixed** |
| Conjure Animals | p. 127. 1, 2, 4 or 8 beasts, an hour; doubled at 5, x3 at 7, x4 at 9 | p. 117. A pack: 10 ft round it, DEX or 3d10 slashing, +1d10; advantage on STR saves; moves 30 ft | 2024: Damage on the concentration line, all or nothing on the save: right; no pack on the map, no STR advantage. 2014: concentration only | srd_data | partly |
| Counterspell | p. 131. Reaction, 60 ft; level 3 or lower fails, else a check of 10 + its level | p. 120. A CON save; the slot isn't lost | "Who's casting?", on anyone's turn. 2024: its CON save on the DM's card, "its spell is wasted". 2014: the spell's level is asked; up to the slot's it fails, above it your check against 10 + its level (`ui/sheet.gd _stops`, `_spell_level`) | spells_three | **fixed** |
| Create Food and Water | p. 131 | p. 120 | Words | | at the table |
| Daylight | p. 133. 60 ft bright, 60 dim, 1 hour | p. 122. It's sunlight | On a dim or dark map it asks: on something you hold (your token carries the light, `core/walls.gd LIGHTS`) or at a spot (the DM's). Its hour isn't counted, nor what darkness it ends | spells_three | **fixed** (held) |
| Dispel Magic | p. 136. 120 ft; level 3 or lower ends, else a check of 10 + its level; a higher slot ends its own level | p. 124. The same | Who or what it's on is asked. A player's or your own spells the app knows end up to the slot's level, a check each for the higher ones (`core/item_play.gd dispel`); on a creature, the conditions a player's spell holds, at the slot it was cast with while they concentrate on it (`core/table_net.gd _dispel_tok_in`, `_held_level`). The rest: the DM says the level, and it's a check above the slot's. A buff it ends on a player tells its caster's app, which stops concentrating unless the spell is still on another (`dispelled`, `_conc_empty`) | spells_three, duet_spells, everyday | **fixed** |
| Fear | p. 142. 30-ft cone, WIS, Frightened, drops things, Dashes; saves again out of sight | p. 130. The same | Placed; each saves; held by concentration; the rest in the DM's note | srd_area, srd_saves | right |
| Fireball | p. 144. 150 ft, 20 ft, DEX, 8d6, half, +1d6; round corners | p. 131. No corners | `ui/sheet.gd _send_area`, `core/area.gd goes_round` | spellcasting, sorcerer_warlock_wizard | right |
| Fly | p. 146. 60 ft, 10 minutes; +1 creature a slot level; falls at the end | p. 133. And hovers | buff; 2024's line says you can hover | spells_three | **fixed** |
| Gaseous Form | p. 148. Willing; fly 10 ft, resistance to nonmagical damage, advantage on STR, DEX, CON saves; no attacks or spells | p. 134. B/P/S resistance, no Prone, hovers; +1 creature a slot level | buff, no save: fly 10 ft, resistance to nonmagical damage (2024: bludgeoning, piercing, slashing, and no Prone), advantage on STR, DEX and CON saves; one more creature a slot level in 2024 | spells_three | **fixed** |
| Glyph of Warding | p. 149. 1 hour, 200 gp; 20 ft, DEX, 5d8 of five types, half, +1d8; or a stored spell | p. 136. Found with Perception | Type asked, kept until it goes off, Damage on the status row. Its list greys everyone over 5 ft from the caster | review5, srd_duet_1223 | right |
| Haste | p. 153. +2 AC, speed x2, DEX advantage, one more action; lethargy | p. 139. The extra attack is any one; Incapacitated after | buff, `core/item_play.gd`, `core/table_net.gd`; nobody to attack asked for after who it's for, and it's headed with nobody else's name | spells_three, srd_damage, item_play | **fixed** |
| Hypnotic Pattern | p. 155. 120 ft, 30-ft cube, WIS; Charmed, Incapacitated, speed 0; damage or a shake ends it | p. 141. The same | Placed, both conditions, held; damage ends it (`data/in_app.json wake`) | spells_three, srd_area, srd_saves | **fixed** |
| Lightning Bolt | p. 159. 100 x 5 ft, DEX, 8d6, half, +1d6 | p. 144. The same | `core/area.gd` reads the length from the words | sorcerer_warlock_wizard | right |
| Magic Circle | p. 160. 1 minute, 10 ft, 100 gp; +1 hour a slot level | p. 145. The same | Nobody to attack asked for; the circle is words | spells_three, srd_kinds (no save) | **fixed** (the question) |
| Major Image | p. 162. 20-ft cube; slot 6: no concentration | p. 147. Slot 4 | `NO_CONC` | | right, no check |
| Mass Healing Word | p. 163. Bonus action, 60 ft, six, 1d4 + mod, +1d4; not undead or constructs | p. 148. 2d4; any creature; bards too | `ui/heal_pick.gd most_of`, `core/heal_to.gd` | bonus | right |
| Meld into Stone | p. 163. 8 hours; 6d6 bludgeoning, 50 if destroyed | p. 148. Force; rangers too | Damage on the spell lists creatures on the map, not you | srd_data | at the table |
| Nondetection | p. 167. 8 hours, 25 gp used up | p. 151. The same | Words; the dust counted (`core/materials.gd`) | materials | at the table |
| Phantom Steed | p. 167. Ritual; riding horse, 100 ft, 1 hour; damage or an action ends it | p. 152. Damage ends it | Slot spent only; `core/steed.gd` is Find Steed's | | missing |
| Plant Growth | p. 169. 1 action or 8 hours; 100 ft, 4 ft for 1 | p. 153. Action or 8 hours | "1 action or 8 hours": the action, and your concentration stays. The 8-hour casting counts as an action too; the ground isn't on the map in either year | spells_three | **fixed** |
| Protection from Energy | p. 173. Touch, one of five, 1 hour | p. 157. The same | buff with a pick | item_play | right |
| Remove Curse | p. 174. All curses; attunement broken | p. 158. The same | `RESTORES` | srd_kinds | right |
| Revivify | p. 176. A minute dead, 1 hp, 300 gp | p. 159. Druids and rangers too | `core/play.gd REVIVE`, `ui/turn_ui.gd revive`: the DM's NPCs at 0 hit points too (`dead_players`, `_revive_npc`). When an NPC died isn't known: the DM says if it was within a minute | spells_three, revive, materials | **fixed** |
| Sending | p. 177. 25 words, 1 round | p. 161. Can be blocked for 8 hours | Words | | at the table |
| Sleet Storm | p. 180. 40-ft radius, 20 ft tall; DEX or Prone; a CON save for concentration | p. 163. 20-ft radius, 40 ft tall; a failure loses concentration | Each year's own radius, Prone. A creature saves as its turn starts there, turn after turn (`core/table_net.gd _zones`). So does one that came in later. 2024: a failure ends its concentration; 2014: a CON save of its own against the caster's DC (`core/table_net.gd take_hit`, `ui/hit_card.gd _conc`) | spells_three (the turn's start), srd_kinds, srd_area, lasting | **fixed**, partly |
| Slow | p. 181. 40-ft cube, six, WIS | p. 163. Bards too; 25% for a somatic spell | Placed; a failure puts Slowed on: half speed, −2 AC and DEX saves, no reactions, one attack, the save again as its turn ends (`core/lasting.gd`). "An action or a bonus action, not both" and the spell that may fail or wait are said, not blocked | srd_kinds, lasting | **fixed** |
| Speak with Dead | p. 181. 10 days, five questions | p. 164. Wizards too | Words | | at the table |
| Speak with Plants | p. 181. 10 minutes, 30 ft | p. 164. The same | Words | | at the table |
| Spirit Guardians | p. 182. 15 ft, WIS, 3d8 radiant or necrotic, half, +1d8; on entering or starting a turn; half speed | p. 164. On entering, being entered or ending a turn, once a turn | Ring, type by alignment, Damage ticks who's in it. A creature's speed is halved on the DM's map (`ui/map_view.gd slowed_ft`), and its caster is told when one starts (2014) or ends (2024) its turn there (`core/table_net.gd _spirit_turns`) | spells_three, srd_damage | **fixed** |
| Stinking Cloud | p. 182. 90 ft, 20 ft, CON at the start of its turn or its action is lost | p. 165. Poisoned, no action or bonus action | Placed. A creature saves as its turn starts there, turn after turn (`core/table_net.gd _zones`): 2014 its action lost, 2024 Poisoned | spells_three, srd_saves, srd_area | **fixed** |
| Tiny Hut | p. 187. 8 hours, nine creatures | p. 169. Stops spells of level 3 or lower | Words | | at the table |
| Tongues | p. 187. 1 hour | p. 169. Signs too | Words | | at the table |
| Vampiric Touch | p. 189. Melee spell attack, 3d6, heals half of it, +1d6; again with the action | p. 171. Sorcerers too | The attack is aimed in your reach, the first one too. Once the DM's screen says it hit, you gain half of what it took, after its resistances (`ui/sheet.gd _drain`); the DM takes the hit back or changes it, and the healing goes with it (`core/table_net.gd drained`) | spells_three, srd_damage, everyday | **fixed** |
| Water Breathing | p. 191. Ritual, ten creatures, 24 hours | p. 173. The same | Words | | at the table |
| Water Walk | p. 192. Ritual, ten, 1 hour | p. 174. A bonus action to go under | Words | spells_three (its piece of cork) | at the table |
| Wind Wall | p. 192. 50 ft long; STR, 3d8 bludgeoning, half; stops arrows | p. 174. 4d8 | The others in the wall are asked for after the first; one roll, a STR save each. No wall is drawn, and a player in it isn't on the list | spells_three | **fixed** (creatures) |

## What's left, the ones a table meets most often first

1. Conjure Animals (2014's beasts; 2024's pack on the map, and advantage on STR saves beside it), Animate Dead (the
   creature and its 24 hours), Phantom Steed (`core/steed.gd` knows Find Steed only): each needs a new screen.
2. Slow's d20 for a spell with an action (2014) and its 25% (2024): words. (Done 2026-12-26: the rest of Slow, Sleet Storm's
   lost concentration, both counted.)
3. Web, Stinking Cloud and Sleet Storm ask as a turn starts there; "enters it for the first time on a turn" is the DM's to ask.
   (Done 2026-12-26: placed with nobody in it, and the DM's app closed in between.)
4. Wind Wall's and Plant Growth's ground on the map; a player in the wall; Daylight at a spot, its hour, the darkness it ends.
5. Dispel Magic on a spell nobody's app knows: the DM ends it by hand.
   (Done 2026-12-26: a buff it ends on somebody tells its caster, who stops concentrating.)
6. (Done 2026-12-26: Vampiric Touch's healing goes when the DM takes the hit back.) Glyph of Warding's list greys by the caster's distance.
7. Clairvoyance's 2024 casting time: with the other casting times.
