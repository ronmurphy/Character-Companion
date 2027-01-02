# SRD rules that can be read two ways: what the owner chose

Look here before reporting or changing one of these. A choice stands until the owner changes it.

## Leave as they are (the owner, 2026-12-23: "don't change them later")

- **Two kinds of damage on a made save:** each kind is halved and rounded down on its own
  (`core/table_net.gd take_hit`, `ui/hit_card.gd player_attack`).
- **Magic Missile:** each dart rolls its own 1d4 + 1 (`ui/sheet.gd`).
- **2014 Feral Instinct:** a surprised barbarian who is already raging acts normally
  (`core/table_net.gd feral_instinct`).

- **2014, a short rest at 0 hit points is allowed** (the owner, 2026-12-24: "it allows the char to use hit
  dice to regain some hp"). SRD 5.1 asks for 1 hit point only for a long rest. 2024 asks for it for both
  (`core/play.gd rest_blocked`). The dead can't rest in either.
- **2024 dragons' Pounce, "moves up to half its Speed":** on foot, by the walking Speed (the owner, 2026-12-25: "I consider
  that on foot"). An adult red dragon goes 20 feet, not the 40 its flying would give (`ui/dm_card.gd`).

## Changed at the owner's word (2026-12-23)

- **Multiclassing's 13s** count only the character's own scores: no worn items, no Wild Shape beast.
- **Martial Arts goes by what's equipped:** it's off with an equipped one-handed melee weapon that isn't a
  monk weapon (a Kensei's own weapons are). When an import doesn't say what's equipped, it stays on.
  Two-Handed and ranged weapons count as carried.
- **2024 True Strike and Innate Sorcery** (2026-12-30): the advantage counts on True Strike's attack, which is the spell's. An evoker's
  Potent Cantrip gives no half damage on its miss.
- **2014 Find Steed, a Medium paladin on a pony or a mastiff** (2026-12-30): a word of warning, never a refusal.
- **Elemental Affinity and Empowered Evocation on a spell from a scroll or a wand** (2026-12-30), both years: they count. Empowered
  Evocation there needs a spell on the wizard's list. An item's own power (no spell) gets nothing.
- **A 2014 spell scroll inside a Silence** (2026-12-30) works: it needs none of the spell's components. 2024's needs its words, and is refused
  before its check, so it isn't lost.
- **Blindsight counts as seeing** (2027-01-01), both years, as far as it reaches: a Blinded creature with it still strikes at whoever leaves
  its reach, and still spoils a ranged attack beside it. Its own attacks keep Blinded's disadvantage.
- **2024's Call Lightning goes by its cloud** (2027-01-02: "yes to the two rules adjustments"): "above yourself" is straight overhead, 60 ft round,
  and the cloud stays where it was cast. Every bolt, the first and the later ones, lands within 60 ft of where the caster stood as they
  cast it. Past that the app says so and refuses nothing (`core/area.gd cloud_words`). 2014's stays "a point you can see within range" (120 ft).
- **2014's Lore bard, level 3** (2027-01-02, the same words): Expertise may go on one of the three skills the college gives at that level, so those
  are asked first (`core/maker.gd asks`). One let go takes its Expertise along. No other class has the two at one level, either year.

## Our own reading, not the owner's choice yet

- **Undead Fortitude:** a hit with any radiant damage in it counts as radiant.
- **2014, back from the dead of Exhaustion 6:** the creature comes back with 5 levels. SRD 5.1 says nothing about
  Exhaustion there, but level 6 is death and the spell "returns to life". 2024 says it: 1 level fewer. (The owner,
  2026-12-24: "my group does not use Exhaustion rules, so. I'll leave that at your choice".)
- **Beacon of Hope, both years:** "the maximum number of hit points possible from any healing" makes the *dice* of
  any healing their most: spells, potions, a class feature's. A fixed amount (Lay on Hands) or a part of damage
  already dealt (Vampiric Touch) has no dice, so it stays. It works on any creature, an NPC's token too. No
  official answer was found (looked up 2026-12-24); this is the usual reading on the forums.
- **2014 Sleep and Color Spray:** a creature the spell leaves alone (undead, one that magic can't put to sleep, one
  that can't see) takes nothing off the pool of hit points.
- **2024 Primal Knowledge:** while raging, the five skills are Strength checks when that's the better of the two
  (a Rage gives Strength checks advantage, counted as +3). Passive Perception stays as it was.
- **2024 Circle of the Land:** a druid made in the app has the temperate land, so Nature's Ward resists lightning.
- **A feat that needs a score, both years:** the score as it stands now counts, worn items too, for taking the feat
  and for using it. 2014 page 75 says it for losing it: with Strength brought under 13, "you can't benefit from the
  Grappler feat until your Strength is restored". (Multiclassing is the other way: a character's own scores only.)
- **2024 Savage Attacker:** "use either roll": the app keeps the better one. A swing that turns out to miss doesn't
  use up the turn's one.
- **2024 goliath's gifts on a critical hit:** Fire's Burn and Frost's Chill are part of the attack's damage dice, so
  they're doubled, as Sneak Attack and Divine Smite are.
- **2024 Blessed Strikes, on a sheet that doesn't say which:** a Thaumaturge has Potent Spellcasting, any other
  cleric Divine Strike. The app's own level-up asks, with the same pick lit.
- **2024 Divine Strike's type:** "Necrotic or Radiant damage (your choice)": asked once the DM's device says the
  swing hit, and sent as damage of its own, as Divine Smite is; the last pick lit
  (radiant the first time). A 2014 domain that names more than one type is asked the same way.
- **2024 Elemental Fury, on a sheet that doesn't say which:** a Magician has Potent Spellcasting, any other druid
  Primal Strike. The app's own level-up asks, with the same pick lit.
- **2024 Primal Strike's type:** "Cold, Fire, Lightning, or Thunder (choose when you hit)": asked as Divine Strike's
  is, the last pick lit (thunder the first time: the fewest monsters resist it). Closed unanswered, it's kept for a later hit.
- **Colossus Slayer's hurt creature:** "if it's below its Hit Point maximum" (2014), "if it's missing any of its Hit
  Points" (2024): only the DM knows. The 1d8 goes with the hit when History has a hit on the creature that did
  damage; else it's rolled and shown with "if it was hurt before this hit", and the DM adds it.
- **Steady Aim and moving:** it can't be used once you've moved this turn, and the app lets you move no more
  after it. The advantage is on the next attack only.
- **2024 Heroic Warrior:** "you can give yourself Heroic Inspiration": the app always does, at the start of the turn.
- **2024 Persistent Rage at initiative:** "you can regain all expended uses of Rage", once a long rest: the app does
  it when no Rage is left, so it isn't spent on getting one back.
- **2014 Song of Rest with two bards:** one extra die, the larger ("an extra 1d6").
- **Turn Undead and what the players know:** the cleric's list names only undead the players already know are there
  and undead (by name). "Each Undead within 30 ft" counts them all, so the DM's device adds the rest, in lines only
  the DM sees. What comes of it later is the DM's alone too: the players' turn order shows no chip for it, and
  History doesn't say it ended or that the creature was destroyed. "By name" is the creature's whole name (Shadow)
  or a word for an undead (skeleton, zombie); an Ogre Zombie the DM calls "Ogre" isn't listed.
- **2024 Staggering Blow:** its two halves end apart. The next save of any kind (Topple's, a Grapple's, Hellish
  Rebuke's) uses up the disadvantage; "it can't make Opportunity Attacks" goes on until the barbarian's next turn.
- **2024 Forceful Blow:** only the free feet (half your Speed) go without opportunity attacks. A longer drag is
  asked about the rest.
- **2024 Brutal Strike on a roll with disadvantage:** "the chosen attack roll mustn't have Disadvantage": the app rolls
  it as an ordinary attack and keeps the Brutal Strike for the next one.
- **Preserve Life at a distance:** the cleric's screen says Bloodied, not hit points. The healed one's own device
  stops at half, whatever happened since it was sent.
- **A warlock's pact weapon, both years:** the sheet doesn't say which weapon is bound, so it's the first melee weapon
  equipped. To change it, unequip the others. (A weapon made with Pact of the Blade is a weapon added to Gear.)
- **2024 Sorcerous Restoration:** used by itself on a short rest, once at least half the sorcerer's level in points is
  spent; with less spent it's kept for a later rest, since it comes back only with a long one.
- **Elemental Affinity and Empowered Evocation, "one damage roll of that spell":** with Scorching Ray it goes on the ray
  with the best roll to hit; with Magic Missile, on one dart. A spell that deals damage again later has it only once.
- **Dark One's Blessing, both years:** a monster of the DM's that falls counts as hostile, a friendly NPC doesn't. When the DM takes the hit back,
  the temporary hit points stay: the player lowers them.
- **2024 Heroic Inspiration with two d20s:** "you can reroll only one die, not both", the player's choice: the app rerolls
  the lower one, which is never the worse pick. Bless's d4 and a bard's die stay in the total as they fell.
- **Skill and tool both, for one check:** advantage in 2024 only (SRD 5.2, page 9); SRD 5.1 has no such rule. Whether a
  skill they know fits is the player's to say, on the tool's card (2026-12-28).
- **2024 Heroic Inspiration, when it's asked about:** on a roll known to have failed, and on every save or check the DM calls
  with a hidden DC; on any other roll it's the Status chip, so it doesn't ask after each one. A damage die: the lowest of the
  last damage the app rolled. The DM has that damage already, so the new total is said in History and the DM changes it.
- **A skill with another ability** has what adds to that ability's checks and to the skill, each once.
- **2024's known forms:** a druid who hasn't picked theirs sees every beast allowed. "After a long rest you can change one" is
  said, not counted: a wrong tap can be put right.
- **Blindsight and truesight on the map:** they show the dark as darkvision does, to their own range, and don't see
  through walls (a creature behind total cover can't be seen or targeted all the same).
- **A monster's hit of two damage types:** each type meets the player's resistances by itself, and "half on a save"
  halves and rounds down each type by itself. The DM's screen shows the same number.
- **2014's "from nonmagical weapons":** the app goes by the item: a magic item, a pact weapon, a weapon with your own Magic Weapon
  on it and a level 6 monk's fists are magic; "silvered" or "adamantine" in a weapon's name makes it so. What it can't know (a
  friend's Magic Weapon, +1 arrows) is a button on the DM's card. A club or staff of a druid with Shillelagh
  counts in full until the DM says otherwise. A 2014 paladin's weapon is magic while the app has Sacred Weapon on it.
- **2024 Sacred Weapon, "its normal damage type or Radiant damage":** asked after the to-hit roll, on each swing, before anyone
  knows whether it hit; closing the question is the weapon's own type.
- **The same condition from two effects:** each has its own duration, and the longest is shown. The DM's or the player's own tap takes it
  off altogether, whatever holds it.
- **Areas and walls, both years:** what gives total cover stops an area too: a wall or a shut door, not a window or a
  grate. 2014's spells that say "spreads around corners" (Fireball, the fogs) go round a wall's end; 2024's text hasn't
  got the words, so they go straight. A point put on a wall is on the caster's side of it.
- **The same spell from two castings:** the more potent is the one that gives more hit points (Aid) or temporary ones
  (Heroism); else they're equal, and the latest counts. The other waits, and counts again if it outlasts the first.
- **2014 rituals:** a Fighter's or Rogue's subclass spells can't be cast as rituals: only a feature that says so allows it.
- **2014's thrown flasks and Net:** a flask is "as an action", and a Net is one attack whatever Extra Attack gives, so
  either is the whole action. In 2024 each takes the place of one attack.
- **Holy Water on a creature that's neither fiend nor undead:** it does nothing. The DM's card says why, the players read
  only "no effect". A creature the DM gave no type takes the damage.
- **Equipment packs:** a pack comes as its container and its things, and weighs in all what the book gives the pack.
- **A readied spell, both years:** "you cast it as normal but hold its energy", so it counts as cast on the turn you readied it: the
  one-spell rules look at that turn, not at the one it goes off in.
- **An area placed near a wall the player can't see:** the shape is drawn as if the wall weren't there, so it doesn't give a hidden room
  away. Who's in it still goes by the real walls.
- **Attuned to one copy only:** "the same item" is the same full name, "+1" included: a +1 and a +2 of a kind are two items.
- **An item's effect of 24 hours:** a long rest doesn't end it, the second one does.
- **Lifting an item's curse** ends the attunement too. Taking the item off doesn't lift it.
- **"When you roll a 20"** (a Vorpal Sword, a Sword of Sharpness) means the d20 shows 20, not any critical hit.
- **A Helm of Brilliance's gems and a Luck Blade's Wishes** are rolled once by the app, the same on every device.
- **Hiding, both years** (`core/hide.gd`): a passive Perception equal to the Stealth total notices you. One finder ends it for everyone. In
  2024 a monster that notices you attacks without disadvantage, and you keep your advantage until it finds you. A spell with spoken words
  ends it before its own attack roll; a Subtle one and an item's don't, a scroll's does.
- **A creature that hides, both years** (`core/hide.gd creature`): its total is the DM's alone. A player whose passive Perception reaches it
  notices it, so it has no advantage on them. Its attack ends it for everyone, and so does a spell with spoken words, before the
  spell's own attack roll (not one it casts "requiring no components"). The players' own attacks on it are as usual while its token
  shows; the DM's eye takes it off their maps.
- **The striped squares while you're hidden, 2014:** on a player's screen they stay round every monster the player sees, so they don't tell which
  ones haven't noticed. The opportunity attack itself goes by who has, and the DM's screen shows it.
- **Walking off in the dark, both years:** a player's walk stops for every monster whose reach it leaves, and the DM's device answers for those
  that can't see them. The stripes never show which. A monster leaving asks no player who can't see it.
- **Before the damage or after:** Hellish Rebuke, Storm's Thunder and Retaliation answer damage already taken, so not when that hit knocked you
  out. Every other reaction to a hit comes before the damage, so it still may.
- **An NPC beside the target, for Sneak Attack:** it counts once the DM has aimed it at that target. A player's phone never learns its mood.
- **2024's Abjure Foes and Intimidating Presence (both years)** may be used on any NPC the player sees, ticked by itself only when it's going for the party.
- **Moving Hunter's Mark or Hex:** only once the marked one is at 0, for the bonus action. The app doesn't keep which turn it dropped, so
  "on a subsequent turn" (2014's both, 2024's Hex) is the player's to mind. One gone from the map, or with no hit points counted, may be moved from.
- **Your own AC in a beast's shape:** the gear counts as merged, so Unarmored Defense and Draconic Resilience work, the best of them or the beast's.
- **The rest of your gear in a beast's shape** is merged as well: a Cloak of Protection's +1 to saves is off, and armor is neither loud nor
  untrained. What sets a score or your hit point maximum (an Amulet of Health) stays: those are your own numbers. A curse stays.
- **A bonus to one damage roll, on Prismatic Spray:** on the first ray rolled that it can go on.
- **A summoned weapon beside a Prone or Paralyzed creature:** "within 5 feet" is measured from the caster, not from the weapon.
- **Hiding from the Skills tab:** on your own turn in a fight it costs the action (or the bonus action a feature gives); on another's it's a roll only.
- **A readied spell** takes the lowest slot that fits, spent even when it's never let go.
- **Frightened and moving closer:** said, never stopped. The app can't know what they can see.
- **Knocking out** is offered for an attack roll from within 10 ft; a longer reach or a spell attack is the DM's eye.
- **A door** opened or shut on your turn is the free object, a second object takes the action.
- **Poison on a weapon:** one kind a weapon. 2024's Basic Poison is damage of the hit, so a critical hit doubles it.
- **Torches, candles and lamps** burn down by the DM's clock only.
- **2014's Haste** doubles the walking speed; a flying speed stays as it is. The text reads either way.
- **2014's Color Spray, "1 round":** till the caster's next turn ends, as Guiding Bolt's.
- **A smite cast after the hit** has its dice doubled when that hit was critical.
- **Shillelagh** goes on the first club or quarterstaff in hand. Studded leather isn't metal (Shocking Grasp).
- **2024's Resistance** comes off before resistance halves.
- **Reduce's 1d4 less** isn't doubled on a critical hit. A friend's Magic Weapon goes on their first nonmagical weapon.
- **2024's Prayer of Healing** gives a Short Rest's good without its hour, so what's in play stays.
- **Death Ward** comes before Relentless Rage and Relentless Endurance. Anyone's damage from the party's side ends Charm Monster.
- **2024's Harm** can bring it to 0 hit points; its maximum never goes under 1. Power Word Kill ignores resistances and Undead Fortitude.
- **Enhance Ability on several:** 2014 is one effect for all of them; 2024 asks for each one's ability.
- **Vampiric Touch's healing is part of its hit:** the hit undone, missed or changed, the healing follows, in its place among the hits
  taken since. It could leave them at 0; and one who went down after it stays down unless the numbers now say otherwise.
- **2024's Countercharm** after a save made with disadvantage: advantage and disadvantage cancel, so the new roll is one d20.
- **"At the end of each of its turns", put on just after its turn ended:** the next turn's end is the first. Put on during its own
  turn, that end counts, except where the words say "its next turn" (2024's Sleep).
- **The same creature's same fear on it twice** (Intimidating Presence used again): one save ends both. The longer one's rounds are shown.
- **A save that comes too late:** the spell ended, or damage woke them, while its card was open. The card closes and does nothing.
- **Speed is halved once,** whatever halves it: Slow, Exhaustion (2014), Spirit Guardians.
- **An aura on "any creature"** asks monsters too. One on enemies, or on those it chooses, asks only the party and the DM's friendly NPCs.
- **2014's "succeeds on its saving throw or the effect ends for it":** one who failed is immune for the 24 hours too, once it's over.
- **Hurl Through Hell's damage** isn't doubled on a critical hit. Repelling Blast always pushes, in 2014 whatever the size.
- **2014's Divine Intervention, "7 days":** seven long rests.
- **2014's Oil of Sharpness** adds to a magic weapon's own bonus.
- **A monster's concentration** is what the DM says it's on; a hit rolls its CON save, and what it held ends with it. Sunlight is the DM's switch.
- **A rest on the DM's clock** out of a fight rests the monsters on the map being shown too, their uses a day with them.
- **What comes "at the start of each of its turns"** doesn't come on the turn it was put on: a goblin swallowed on the toad's turn is hurt from the toad's next one. Burning the DM puts on by hand counts at once.
- **The same thing twice** (two fires, two of the same poison) hurts once, the hotter fire's dice; one of them undone leaves the other.
- **2014's infernal wound** grows with each hit of that devil on the one it wounded, with no second save. 2024's: one wound, whoever makes it, and a second doesn't start its minute again.
- **Hit points "lost"** (an infernal wound, a 2014 stirge) aren't damage: nothing resists or halves them.
- **A troll** that drops to 0 during its own turn isn't dead: its next turn says. Fire or acid on its own turn stops the next turn's Regeneration, not this one's. Chill Touch stops it too.
- **A staff's charges on a hit** are spent once the hit is known, and their dice are doubled on a critical hit, as a smite's. Called a miss within a minute, they come back; the damage they did is the DM's to undo.
- **Withered** lasts an hour, so it stays on for the whole fight; the DM's tap takes it off. The player's own second hit with it doesn't add to it.
- **Magic ammunition** is gone once it's shot, hit or miss, as plain arrows are; the rules only say it's no longer magical once it hits. Gear's + puts one back that missed and was found.
- **A slaying arrow's 6d10** hang on a save, so a critical hit doesn't double them. Both years' Thunder lasts until the end of the attacker's next turn.
- **An item's last charge:** the d20 isn't a choice, so a card tapped away is rolled by the app.
- **"On your later turns"** (Heat Metal, Arcane Hand; 2024's Arcane Sword and Conjure Fey): not on the turn it was cast, though the bonus action is free. 2014's Arcane Sword says "on each of your turns", so it may. The Arcane Hand's crush may too, in both years (the user's ruling, 2026-12-27): "while the hand is grappling the target, you can use a bonus action to have the hand crush it" names no later turn. Its fist, push and grapple still wait.
- **A player in a Web or another area that asks as a turn starts** is asked at each turn begun in it. Once Restrained by it, no more: getting free is the check on their own turn.
- **A hit a Mirror Image's duplicate took** puts nothing on you either (2024's wolf: Prone).
- **Dispel Magic on a spell cast higher:** the level is the slot's. The app knows it while the caster concentrates on it; else the DM says.
- **Superior Hunter's Defense (2024)** is resistance, which counts once: on a hit of two types only the one not halved yet.
- **An Oathbow's next enemy** waits for the dawn after the last one died, or was let go; switched off within a minute, it was a mistake, and another can be sworn at once.
- **A monster's grapple** holds as far as the attack that made it reaches (a kraken's, 30 ft), never less than where the two stood.
- **On Find Steed's steed** the speeds are its own, not its rider's (plate, load, tiredness, a friend's Haste). 2014: your own spells on
  you (Haste, Longstrider, Fly) reach it too, whenever you cast them; 2024 says nothing of the kind, so none do.
- **Riding** (Mounted Combat, 2026-12-29; `core/steed.gd`): getting on or off takes half the rider's own walking speed, on their
  turn in a fight; the steed's feet and its one action (Dash, Disengage, Dodge) are counted apart from theirs. 2014: "once during
  your move", so on or off once a turn; 2024 doesn't say once. "On, no feet: the DM's word" is for a ride everyone forgot.
- **A ridden steed's own attack** (2024's Otherworldly Slam): not while you ride it in a fight, since "it functions as a
  controlled mount while you ride it", which has only the Dash, Disengage and Dodge. 2014 lets a rider control a mount or
  leave it to act by itself, so there its attack stays, and it's the rider's word which of the two it is.
- **Knocked Prone while riding**, the DC 10 DEX save made: they keep their seat, so they aren't Prone. The books say what a
  failure does, not this. Stunned, Paralyzed or Unconscious the save fails by itself.
- **An opportunity attack on a ridden steed's move:** 2014 says the attacker "can target you or the mount". 2024 has no such line,
  and nobody draws one when "moved without using your movement", so it's the steed only. Its Disengage stops it, the rider's doesn't.
  An invisible rider's steed is still seen.
- **The size that counts** for grapples, pushes, carrying and squeezing past is the one now: Enlarge, Reduce, their potions, Wild Shape and Large Form in it.
- **Slowed by two different things (2024):** the Slow mastery's 10 ft at most is said of weapons, so Ray of Frost and a goliath's Frost's Chill come on top, once each.
- **2024's Weakened, "subtracts 1d8 from all its damage rolls":** each Magic Missile dart and each Scorching Ray is a roll of its own, so each loses a die. Empowered Spell's new dice keep the one that was taken off.
- **2024's Sleep** does nothing to an elf ("You don't need to sleep"), nor to one immune to Exhaustion.
- **Hidden, 2024:** a monster whose passive Perception reaches the Stealth total has found them, so it sees them and may make its opportunity attack. Really invisible, nobody may.
- **A spell's attack in a 2024 stat block** only says "Ranged Attack Roll". The app takes it for a spell's when none of its damage is bludgeoning, piercing or slashing: Deflect Missiles (2014) and the Gloves of Missile Snaring aren't offered then.
- **Two potions or oils of one name** work side by side when they do different things: resistance to another damage type, oil on another weapon, another giant's Strength (the higher score counts). The same again starts over.
- **What a shapechanger's text says of its size** counts over its stat block's one line (2014's werebears, the weretiger's tiger, a vampire's bat); a wererat's rat is Small, as the giant rat is.
- **2024's half-dragon:** the type of its claw's second 2d6 is the DM's to say (the Draconic Origin it chose), so no resistance is counted for that part.
- **"Immune for 24 hours":** from that one creature. Only 2014's mummies say "of all mummies", and a mummy lord's "of all mummies and mummy lords", so there a save against one counts for the others.
- **A Swallow with a save (2024)** asks the one it's grappling. When the app doesn't know whom it holds: the one it's going for.
- **"If the target is a Medium or smaller creature, it has the Prone condition"** (a gladiator's Shield Bash): a bigger one still saves for the damage, and stays up.
- **A Crystal Ball's second spell** is offered only while the Scrying is held, and ends with it.
- **Two clubs on one row with Shillelagh:** it's on one of them, so the other hand's die is the plain one.
- **A Land druid's free circle spell (2024)** is asked for, never used by itself: it's one a long rest for all of them.
- **Remarkable Athlete's move after an opportunity attack (2024),** "immediately after": until the turn moves on.
- **"Until the end of its next turn"** from a hit that landed on the target's own turn: through the turn after this one.
- **Which NPC is an enemy** for a player's shot at close range: one the DM has aimed at somebody of the party, since an NPC's mood never goes to the phones. Holy Nimbus burns only the hostile ones; an indifferent one isn't an enemy.
- **A quasit's or tarrasque's "within line of sight":** no wall between, and it's up. Darkness and being invisible don't count.
- **A failed roll with advantage or disadvantage, rolled again** (Indomitable, a monk 14's point, Seeking Spell, Heroic
  Inspiration): one d20, never both, in both years. The app takes the lower one and the other stays, so with disadvantage
  a 2014 save that can't be made that way isn't asked about. 2024's Countercharm is a new roll with advantage, by its own words.
- **A Pact of the Tome given up (2024)** while Agonizing Blast, Eldritch Spear or Repelling Blast is for one of its cantrips:
  it stays, and says why, as for an invocation that another one needs. By the letter only a named prerequisite counts, but
  the other one would be left doing nothing. Put that one on another cantrip first, at an earlier level.
- **What was just given up for another** isn't the app's own pick for the same level's choices; the player may still ask for it.
- **A reaction that takes some of a hit off** (Cutting Words, Uncanny Dodge, Stone's Endurance, Deflect) comes before the
  damage: the hit points are those from before the hit less what's left of it, and what the full hit set off (down, a
  failed death save, Relentless Endurance) is undone if what's left wouldn't have. Off the roll or the damage first,
  a resistance last, in both years.
- **Cutting Words** is asked after the hit, only while the die could change something. 2014's bard should choose before
  knowing whether it hits; the app doesn't make them guess. Only for a creature's attack, not a trap's.
- **Alert's swap (2024)** is "immediately after" the roll, but players roll at different times: it stays open until the
  first turn starts, with another player only. The other agrees out loud.
- **Coins instead of starting gear** are 2024's only: 5.1 has no such choice.
- **Dim light and Perception:** the app knows how lit the square is where the player stands, not what they look at, so it
  asks "by sight?" and never puts the disadvantage on by itself.
- **A hit changed or undone** works out every later hit again from where it leaves them; healing, temporary hit points
  and death saves in between stay. What a drop ended (Rage, a beast's shape) comes back if they never dropped, but not
  after a rest.
- **A save made again as each turn ends** (Hold Person, a rogue's Poison, a medusa's gaze): each effect has its own,
  though their DCs are the same; one effect has one, whatever it puts on, and the same caster's same effect on it twice
  too. A creature's is a button on the DM's screen, never rolled by itself: the DM may use a Legendary Resistance.
- **A monster that lost its concentration by being Incapacitated** doesn't get it back by saving on the same turn, only
  when what Incapacitated it is undone.
- **Three made or three failed** (Flesh to Stone, Contagion): the first save, or 2014 Contagion's hit, isn't one of the
  three; a Legendary Resistance counts as one made. Each casting has its own count, by the same caster too.
- **A save each time it takes damage** (Hideous Laughter, the Dominate spells): one for each hit, whatever its dice, and
  none for a hit that turns out a miss. Damage the DM types is one until it's rolled. 2024's Dominate spells: with
  advantage when a player's hit or reaction did the damage ("Advantage on the save if you or your allies are fighting
  it", SRD 5.2.1, pages 125–126), plain when a monster did it or the DM typed it. 2014's: always plain.
- **A monster's spell on a player** (Call a save, `core/monster_saves.gd spell`): their phone asks its own later saves as
  their turns end. The save damage gives is never sent by itself: the DM gets a line for each hit, and a button. 2024's
  Dominate spells there: with advantage when a hostile monster's hit did the damage, plain otherwise. Their first save
  has advantage in a fight, both years.
- **Fear on a player** is asked again by itself only when the map has a wall between them and the caster as their turn
  ends. With no map, or one of them not on it, the DM has a line and a button after the turn; with the wall there and
  the phone away, too.
- **"Not this time"** on a save a player's phone missed is the DM's word: the phone that wakes later doesn't ask for
  that one. A player who's dead isn't asked; one at 0 hit points is.
- **A monster's spell cast again** on a later turn is a new casting: whoever the last one held is free. On the same turn
  it's the same casting, asked of somebody more. (The DM's app started again in between doesn't know which turn it was
  cast on, and takes it for the same one.) Two casters' same spell are two: each one's own hold, over with its own.
- **A player's spell that lies on the map** (Web, Cloudkill, Moonbeam …; `core/lying.gd`, 2026-12-30), my reading:
  - Cloudkill moves its 10 feet by itself as its caster's turn starts, straight away from them: the spell moves it, nobody chooses.
  - Moonbeam moves by its caster's hand ("Move Moonbeam here"), and in a fight that is their action (the user, 2026-12-30: "then it's
    counted as such"): on their turn, not the one it's cast on, 60 feet at most. Out of a fight nobody counts.
  - A Flaming Sphere fills one square ("5-foot-diameter") and moves the same way, for a bonus action, 30 feet. Rolling it there and
    ramming somebody with it are one bonus action. What it can roll over or jump is the DM's.
- **The light of a spell on the map** (`core/spell_light.gd`), the user, 2026-12-30: "should it light up its surroundings area, even
  a bit for fog of war, but not for the magical darkness?", and "yes to building the light levels of the spells please":
  - A Daylight at a spot lasts its hour by the DM's clock while they use it, else an hour of real time, or till its caster rests.
  - By the books, both years: Moonbeam dim, in the beam only; Flaming Sphere 20 ft bright and 20 more dim; Daylight 60 and 60;
    Prismatic Wall 100 and 100. The books give Wall of Fire none: 20 and 20, on both its sides, as our campfire.
  - It counts as any light does: what's seen, Explore's fog (only where a token has a clear line), an attack in the dark. A real wall
    stops it. A map in daylight doesn't change.
  - A Darkness stays black, whatever shines on it. Where it meets the light, dim too, of a spell cast at level 2 or lower
    (Moonbeam, Flaming Sphere), that spell ends; where a Daylight's 60 feet meet a Darkness cast at level 3 or lower, the
    Darkness does. The DM is asked, and nothing ends by itself.
- **Light and Continual Flame light up as they're cast** (`core/shine.gd`), the user, 2026-12-30: they "should take effect when the
  caster starts it, within rules (again, magical darkness, etc) and the caster should be able to cancel it by choice or by the time
  system we have". Where the caster sees and ends it: "your picks" (a sun under the hit points, and the map's Light button).
  - The caster says where: on something they hold, on something somebody else has (by touch, 5 ft; it goes with that token), or at a
    spot. In daylight Light asks nothing and is on what they hold.
  - Light lasts an hour by the DM's clock and ends when it's cast again, both years; 2014's may be ended as an action (End it, not
    counted in the turn). Without the clock a rest ends it, as other spells of an hour. 2024's can't go on what somebody else wears or
    carries, so there it's "something a friend then carries". 2014's DEX save of a hostile holder is said, and rolled by the DM.
  - Continual Flame lasts till it's dispelled, through rests and new maps; the Light button covers it. End it is its caster's word.
  - A Darkness meets them as it does other spells' light: Light, and a Flame cast at level 2, end when the DM says so; a Flame cast
    with a slot of level 3 or higher stays.
  - The DM's Light tool puts either out, and the caster's sheet hears of it. A slip of the DM's: "Put it back" on the note, or
    Undo, and it shines again with the time it had (its hour goes on meanwhile; a torch has what was left of it), unless its
    caster has cast Light again since. Any other Undo of the DM's leaves the players' own lights alone.
- **A wall spell on the map** (Fire, Thorns, Ice, Stone, Force, Wind, Blade Barrier, Prismatic; `core/spell_walls.gd`), the user,
  2026-12-30: "we just kind of use the no go type blocks (but they can go in to unless the wall actually stops movement)", and
  whoever moves in is warned; "we have to stop seeing and shooting through walls". My readings:
  - Its caster draws it: a row of whole squares, not the line between two of them, up to the spell's length, or its ring.
  - Force and Ice are "a flat surface made up of ten 10-foot-square panels", or a dome or sphere: drawn straight, or as the
    ring, never round a corner (2026-12-31; the user: "let's do as you think is right"). Stone's panels need only touch, and
    Wind Wall is "one continuous path along the ground", so those two turn corners.
  - Stone, Ice and Force stop a walk, but not whoever flies; the DM can move a token through all the same.
  - Fire, Thorns, Prismatic ("opaque", "blocks line of sight") and Stone stop a look and a shot, as the DM's own walls do. Force
    (invisible) and Ice (no book says it hides you) stop a shot only. An area is stopped by the solid ones: fire is no cover
    from a Fireball, on the save too. Blade Barrier's three-quarters cover is the DM's.
  - A step along inside a Wall of Fire, or 2014's Thorns, isn't "enters the wall"; ending the turn there still counts.
    2024's Thorns say "enters a space in the wall", so there a step inside counts, once a turn.
  - Whoever stands in its squares is in the wall, not on one side of it: seen, hit and healed from both sides, and they see out
    of both. Past them it stops a look and a shot as before (`core/walls.gd` clear_of; the review, 2026-12-30).
  - Thorns cost 4 feet for each foot, Blade Barrier double.
  - Fire burns within 10 feet of one side: away from its caster, till they say the other. Beside the wall, not past its ends; a
    real wall keeps the heat out.
  - Whoever goes in, or starts or ends a turn where it hurts, rolls its damage (the user: "the player or dm rolling the dice is
    the right call"): a player their own, the DM the creatures', by the app or on the dice pad. Once a turn. Fire asks no save then.
  - One the DM puts up by hand asks for DC 15, and stays till they take it off. A monster's goes with its concentration, or with
    "It's over" on its card.
  - Prismatic's seven layers and the arrows Wind Wall turns aside are the DM's, settled (the user, 2026-12-30: "prismatic wall and
    wind wall are DM. choices").
- **A monster's spell that lasts** (Spirit Guardians, Cloudkill, Insect Plague, Moonbeam, Blade Barrier, Wall of Fire, Guardian
  of Faith; `core/monster_zones.gd`), the user's answers of 2026-12-29:
  - The DM gets a line with one button as a creature starts (2014) or ends (2024) its turn in it, or comes into it. Whether
    walking in counted is theirs: "Not this time".
  - 2014: a priest that walks its Spirit Guardians onto you hurts you only when your own turn starts there. 2024: at once.
  - Once a turn for each creature, both years: into a Wall of Fire and ending the turn there hurts once. 2014's Insect Plague too.
  - 2024's Spirit Guardians asks nothing of who already stands there as it's cast (my reading: "whenever the Emanation enters a
    creature's space" isn't the cast): their first line comes as their turn ends.
  - One put on the map asks whoever it lands on, a line each with its own dice. A wall drawn on the map asks
    exactly who stood in it (since 2026-12-30); with no map, the line says "if", at each turn of the players' side.
  - 2024's moved over somebody on its way and stopping past them: only where it stops makes a line; "Came into it" on the
    caster's card has the rest.
  - An enemy's spirits halve the speed of the players' side, on the players' own sheets too; a friendly NPC's, the monsters'.
- **Web, Zone of Truth, Control Water and Ice Knife's burst**, cast by a monster (the user, 2026-12-30: "we should track the spells (web,
  etc)"; `core/monster_zones.gd`): the same lines, with what a failure leaves in place of damage.
  - Web: a 20-foot square where the DM puts it. A failure is Restrained, over with its caster's concentration. One Restrained already
    isn't asked, nor is a creature with Web Walker (a drider). Getting free is an action and a check, said on the phone. Its rough
    ground, its dim light and a web that burns are the DM's.
  - Zone of Truth asks the players' side only: whether the DM's own creatures lie is the DM's to know. No concentration.
  - Control Water asks nothing till the DM taps "Make a whirlpool": the flood, the trench and the turned flow are told, not counted.
    The whirlpool is 25 ft round, its widest ("up to 50 feet wide at the top"). Who isn't in the water: "Not this time".
  - Ice Knife (2024): hit or miss, a line for the target and each one within 5 ft of it, on that turn alone.
  - They ask in a fight. Out of one, the card asks whoever the DM ticks for a Web or a Zone of Truth.
- **In place of an attack** ("It can replace one attack with a use of (A) Repulsion Breath or (B) Spellcasting to cast Shatter";
  the user, 2026-12-30: "the dragon actions and shatter needs to be updated"; `core/monsters.gd trades`): the breath or the spell counts
  as one of its attacks that turn, a young brass dragon's breath as two. One attack too many, or a second swap where one is allowed,
  is held and said; the same tap again does it. Only for monsters that may swap one: the rest keep the amber count alone.
- **A spell written as an entry of its own** (2024: a drider's Magic of the Spider Queen, a priest's Divine Aid, a dragon's Fiery
  Rays; `core/monster_cast.gd entry`): it's cast like the rest, from the spells' box, or from the legendary actions when it's one.
  - Its uses are the entry's, one count for all the spells it names; a d6 that brings it back brings them all.
  - It counts as the action the entry is under, not the spell's own casting time: Divine Aid is a bonus action.
  - "It can replace one attack with a use of Spellcasting to cast Shatter": that spell is one of its attacks this turn
    ("In place of an attack", below).
  - 2014's imp that "magically turns invisible" casts no spell: History says so, no words give it away, and it ends as its
    entry says. It still concentrates, "as if concentrating on a spell".
  - A save that comes after the cast (a Dream's) is said on its row and asked by hand.
- **What a monster's spell leaves on a player** (`core/monster_cast.gd LEAVES`): Ray of Frost, Shocking Grasp and Vicious Mockery
  are marks of their own on the sheet (Chilled, Shocked, Mocked), over as the spell says; Mocked goes with the next attack
  roll, whoever it's at. Faerie Fire's Outlined and Guiding Bolt count for the monsters' own attack rolls.
  Still the DM's, in the spell's words: a zombie by Finger of Death, a frozen statue, being pushed.
- **A druid's beast** (`core/beast_hit.gd`): its bite does what the same beast's does for the DM, by its printed DC, both years. A
  charge asks "after a 20 ft run?", since the app counts the feet and not whether they went straight. 2014's giant spider,
  centipede, wasp and wolf spider leave a creature their poison brings to 0 alive (the user, 2026-12-29): stable, Poisoned and
  Paralyzed for an hour, also for a 2024 druid in a 2014 shape. The DM is told, and may say it dies.
- **Not on Call a save's list**, since the app can't go on with them there: 2014's Contagion and Ray of Enfeeblement
  (attack rolls), 2014's Sleep and Power Word Stun (by hit points), Phantasmal Killer and Weird (each failed save hurts
  again).
- **Confusion** goes by the spell's year, not the sheet's or the creature's: 2014's takes reactions, 2024's bonus
  actions too. What the d10 says is told, not enforced.
- **Fighting in the dark** (`core/sight.gd`): only on a map the DM made dark, by the light on the square of the one
  looked at. Dim light takes nothing off an attack. Darkvision counts to the sheet's or the stat block's full range,
  also when the DM's map shows only 10 ft of it. Night eyes (the grey 5 ft round a human) show where a creature is, but
  aren't seeing it. A creature with no stat block is taken to see, so no advantage is given away. A monster that walks
  up first is looked at from where it ends up.
- **Darkness and Fog Cloud on the map** (`core/veils.gd`), by day too: nobody sees into one, and nobody sees out of it or
  past it either ("can't see through this darkness"; "blocks vision entirely"). A line that only clips a corner of it
  doesn't count. Truesight and Devil's Sight see through Darkness, only blindsight through fog, as far as they reach. A
  monster in one is off the players' maps, but within 5 ft of your token it still shows, as in the dark, so you can fight
  it. Players' tokens always show. Attack rolls count it while the table's "Light from the map" is on.
- **Darkness on something you hold** is 2014's alone: 2024's object "isn't being worn or carried".
- **Inside a Silence** means every square a token stands on.
- **Blind past its blindsight** (a grimlock, an ooze): from farther off it doesn't see you in daylight either.
- **A turn that ends in another's space** (2024: Prone): not for a smaller creature on a bigger one of its own side or on
  an animal of the rules' table of mounts (a rider), one flying over them (the map has no heights), one swallowed or
  engulfed, or a body. In a hidden creature's space the player is told nothing: the DM reads it and decides. So too when
  the app can't tell: a player on an older app may be flying, and a player's device that hosts doesn't know the DM's NPCs.
- **Still in the air**: who ended their turn flying is up there on the next one until they move, tap Walk, fall, or can't
  stay up.
- **A flier that goes Prone or can't move**: the app can't know how high it was, or that it was up at all, so the DM is
  asked once, in the turn order, and may leave it. A player is asked about only after picking Fly. What hovers doesn't
  fall, nor does one held up by the Fly spell (2014: "held aloft by magic"; 2024's says it can hover).
- **Invisible against Blindsight or Truesight**: no edge either way within that sense's range. The player's own roll says
  "It sees you", never which sense or how far: the one d20 would show it anyway (as with hiding).
- **A potion that gives a spell's effect, with that spell on too** (Speed and Haste, Growth and Enlarge): the numbers count once, both
  years. The books say it of the same spell cast twice; "you gain the effect of the haste spell" is read as that.
- **An off-hand attack with a shield on**, 2014: a word on its line and under the roll, never a refusal.
- **A Cloak of Displacement hurt out of a fight**, or by a fight's last blow, works again as the next fight starts: there are no turns to wait for.
- **Keen senses** (Keen Smell and its kin) count on every Perception check of that creature, with the trait's name; Keen
  Sight not while Blinded. Which sense a check goes by is the DM's to say.
- **Worn, or taken out as you cast**: a ring, circlet, cape, cloak, helm, boots and the like cast only while worn. A wand,
  staff, rod or orb isn't asked about: taking it out is your turn's one free object.
- **A spell copied from a scroll**: the Arcana check comes first. The scroll is used up either way (both books say so);
  the gold and hours are paid only when it works, which the books leave open.
- **A warlock's Mystic Arcanum and scrolls**, both years: its levels count as ones they can normally cast, so a scroll of a
  warlock spell up to that level needs no check (the user, 2026-12-29: "No check needed").
- **An item's time in all** (Boots of Speed, 2014's Winged Boots) is counted by a fight's rounds and the DM's clock, never by
  the real time at the table. Without either, nothing is counted.
- **2014's Winged Boots, "2 hours for every 12 they aren't in use"**: a long rest brings 2 hours back.
- **Wings of Flying's 1d12 hours** without the DM's clock: a short rest is 1 of them, a long rest 8.
- **Magic can't paralyze, restrain or slow you** (Freedom of Movement, the Oil of Slipperiness, a Ring of Free Action): the app
  stops what comes as a spell's or a magic effect's save, the Slow spell's and a foe's Spirit Guardians' halved speed, and a Ray of Frost's 10 feet. A condition the DM puts on by
  hand comes, with a word to say so if it was magic.
- **2024's Empowered Strikes**: force unless the player taps it back, since hardly anything resists force.
- **2014's Elemental Affinity**: the resistance is a switch that takes the point; the app doesn't check that a spell of that
  type was just cast.
- **2014's Favored Enemy**: asked after the roll, since only the player knows what a check is about. With disadvantage the two
  cancel, and the first d20 counts.
- **A free hand to grapple**: only a shield, one weapon and whom you hold already count as full hands, since a sheet may
  have more weapons Equipped than are in hand. It asks; it never stops you.
- **A ritual in a fight** is asked about (100 rounds), not refused: the DM may let it go on as the fight ends.
- **2024's magic item values** are only said on the item's card. Selling one is the DM's; the player adds the coins by hand.
- **2024's Potion of Animal Friendship** says no time to cast it in: until it's cast or you rest.
- **A Carpet of Flying's size** is the DM's word, kept on the carpet: 60 ft until someone says.
- **The free rules' traps** follow the table's year. 2014's damage by how bad a trap is starts at the party's average level;
  the DC filled in is 10, 13 or 18, from the table's 10-11, 12-15 and 16-20.
- **Who may attune** is told, never refused: the DM may have ruled otherwise, so a second tap attunes all the same. With no
  alignment on the sheet, an item for good or evil creatures says nothing.
- **2014's Charge, Pounce and Trampling Charge**: the bonus attack at a Prone target is the DM's to take, the save's result
  decides whether it's offered.
- **2024's Chromatic Orb** asks where it leaps as soon as two dice match, before the DM has said whether it hit: closing the
  question means it missed. With the player's own dice only the sum is known, so it asks whether two matched.
- **Dust of Disappearance**: the user ticks who's within 10 ft; monsters and things in it are the DM's. "Not used after all" takes it off the friends too.
- **2014 monsters' spell slots**: the DM taps the level it cast with; the app doesn't spend one by itself when a save is
  called. The spells an archmage "casts on itself before combat" aren't taken off: its slots start full.
- **A 2014 priest's Divine Eminence** is offered on its own turn, before it attacks, in a fight only.
- **2014's Ring of Elemental Command**, "elementals from the linked plane": those that speak its tongue (Auran, Terran, Ignan,
  Aquan). 2024's counts against every Elemental, as it says (`core/item_rules.gd elemental_ring`).
- **Demons** are known by eight names (balor to vrock, `core/save_edge.gd DEMONS`): the free rules' stat blocks here say only
  "fiend". A demon the DM made counts when its type says "demon".
- **Demon Armor's curse** counts while the armor is worn, attuned or not, until it's lifted.
- **2014's Avatar of Death** has "half the hit point maximum of its summoner": 20 until the DM sets it.
- **2024's Thunderous Greatclub**: its Earthquake can catch its wielder too, since they stand in the middle of it.
- **2014's Armor of Invulnerability**, its 10 minutes: damage nobody called magical or not (a number typed by hand) is halved,
  not 0, and the sheet says it would be none at all if it isn't magical.
- **What you wear in a beast's shape** is merged: a switch that was on goes off (a flame tongue's fire, a cloak's hood), and a use of it
  is spent. An Oathbow's oath waits for the shape's end. 2024's Gnomish Cunning is off too: the shape keeps "class features; languages; and feats".
- **A spell cast before** (a readied one let go, Produce Flame's fire hurled) needs no words in a Silence.
- **A Book of Shadows cantrip** that another invocation is for (Agonizing Blast) can't be changed as a rest ends.
- **A steed nobody rides** (Find Steed, both years) has a reaction of its own, so its player is asked about its opportunity attack. A
  ridden one isn't asked. A paladin's auras reach the steed, ridden or not.
- **A subclass not picked at its level** is offered at each later level-up and brings what was missed. Nobody is forced to pick.
- **A PDF's spell from a species or a feat**, with nothing said about how often: at will, with a warning at the import.
- **A spell written in the wizard's book with "Free"** is a gift: it isn't one of the level-up's two picks.
- **What lasts until the next turn of someone dead or gone** ends when that turn would have come round in the order.
- **A monster's own Invisibility** ends as it attacks or casts, before that roll, as a player's does. One somebody else cast on it is the DM's.
- **2014's Phantasmal Killer and both years' Weird**: one save as the turn ends, for the fear and the damage both.
- **Charms that end when "you or your companions" harm the target** end on any damage: the app can't tell whose side did it (the user, 2026-12-30: "any damage need to end charm").
- **Harm's lowered maximum**, on a player as on a creature: 2014's goes down by what it really took, so a hit stopped at 1 hit point counts
  only as far as it went; 2024's by all of the damage, also what went past 0. Never under 1, both years.
- **A ghost's 1d10 force** is asked only on no-go ground or in a Wall of Stone, and the DM says whether that's solid.
- **A 2014 manual read before Primal Champion** (Gainful Exercise, Bodily Health): the score still stops at 24 when level 20 adds its 4, "your maximum
  for those scores is now 24". Read after it, the manual raises the maximum to 26 (the user, 2026-12-30: "let's keep them").
- **A misty cloud (Gaseous Form)**, both years: its 10 ft doesn't grow with Haste or Longstrider ("only method of movement is"), but a Dash doubles
  it and what halves a speed halves it. It can still Dash, Dodge, Help and Hide. Using an object isn't stopped: that's the player's word.
- **A teleport to "a space you can see"** (Misty Step), both years: the square's middle is seen from the token's, past no wall or shut door, by the light
  there and the looker's darkvision, through no Darkness, Fog Cloud or unrevealed room (the user, 2027-01-01: "misty step needs to evaluate line of
  sight"). A player's token goes nowhere else; the DM's monster does, and the DM is told. Dimension Door needs no sight.
- **Expertise whose skill has gone** (a species or an invocation given up), both years: it moves to another skill they're trained in, the app's pick,
  and is said. Without that it would double a skill they don't have: "choose two of your skill proficiencies".
- **A second Mystic Arcanum at one level** is said, never refused: the DM may have given it.
- **A reaction spell with the reaction spent** (Counterspell, Shield, Feather Fall) is asked about, never refused: the mark may be a slip, or the DM's
  word. "Not now" spends nothing.
- **"A different light weapon"** for the off-hand attack, both years: said, never refused. Two daggers in one row are two weapons.
- **2024's Rage kept by "force an enemy to make a saving throw"**: a save that was sent to someone. Turn Undead with nobody in it doesn't keep it.
- **2014's Countercharm and silence**: a Silence ends it ("incapacitated or silenced"). 2024's text names no silence, so it goes on.
- **An immunity that comes after the condition** (Heroism on one already Frightened), both years: the condition stays on the sheet and does nothing
  while the immunity lasts, as 2024 says of a paladin's aura.
- **Readying a spell** ends hiding and an Invisibility, as casting it does: the spell is cast as it's readied, and let go later.
- **2024's Polymorph on a friend** asks no save, though its text doesn't say "unwilling": anyone may choose to fail one.
