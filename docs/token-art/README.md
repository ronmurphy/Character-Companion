# Token art for the SRD creatures

**All 12 sheets are done** (the user's, cut into `art/monsters/`: 1–11 on 2026-12-09, 12 on 2026-12-12): every
one of the app's 334 free-rules (SRD 5.1) creatures has its own picture, and so does every 2024 (SRD 5.2) one,
its own or its older name's. The sheets' text stays below, to make a picture again.

A creature without a picture (one from a pack, say) borrows a near one in the app (ui/map_view.gd STAND_IN): a
lycanthrope's animal form shows the animal, a swarm shows one of its creatures, a dragon another age of its colour.

`art/monsters/` has 357 pictures, each 160 x 200 px: 235 cut from the 12 sheets below, and 122 made before the
sheets. The app finds a creature's picture by its name's file in that folder, so a new sheet's cuts show without a
list to update; a new file needs an app restart.

Made by Claude from `data/srd_monsters.json` and `art/monsters/`, 2026-12-09.

## How to make a sheet

1. Start a chat with Gemini (or Antigravity) and attach [`sample-sheet.jpg`](sample-sheet.jpg). If it can paint onto
   a picture, attach the empty grid [`template-5x4.png`](template-5x4.png) too.
2. Paste **the style** (below) once.
3. Paste one sheet's text at a time, **Sheet 01** first.
4. Save each sheet it makes as `sheet-01.png` (or .jpg), `sheet-02.png`… and send them to the laptop **over
   Tailscale**. Claude cuts each one into the app's pictures, named as in the sheet's "Cut" line.

A cell that comes out wrong, or a sheet that stops early, is fine: say which cells, and they go on a later sheet.

## The sheet's size

- **One square picture, 1024 × 1024 px.** Bigger is fine, as long as it's square and the grid is even.
- **5 columns × 4 rows = 20 cells**, each about **205 × 256 px** (4 : 5, taller than wide), between thin black
  lines about 4 px wide.
- **Background:** a plain, very dark brown, `#252118`, in every cell.
- The app keeps each cell as a **160 × 200 px** picture. On the map a token shows the cell's middle square, a
  little toward the top, inside a circle. So the face goes in the **upper middle**; ears, horns and shoulders near
  the edges may be cut off.

![The sample sheet: 20 portraits in a 5 × 4 grid](sample-sheet.jpg)

## The style (paste once)

```
Make sheets of fantasy creature portraits for a tabletop role-playing game app, in the same style as
the attached sample sheet.

Each sheet is one square picture, 1024 x 1024 pixels, divided by thin black lines into an even grid of
5 columns and 4 rows: 20 cells, each a little taller than wide. Each cell holds one creature: a painted
head-and-shoulders portrait, facing the viewer or turned slightly, with the face in the upper middle of
the cell.

Style: detailed digital painting, like classic fantasy game portraits; realistic proportions; rich,
slightly muted colours; soft light from the front and above; a plain, very dark brown background
(#252118) filling every cell. Creatures without a face (oozes, objects, swarms, plants) show the whole
creature, centred, filling most of the cell.

No text, names, numbers, frames or borders inside the cells. Fill the cells left to right, top to
bottom, in the order I give; leave any cell I don't name empty (just the dark background).

I'll send one sheet's list at a time.
```

## The sheets

### Sheet 01 (done)

```
Sheet 01: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Commoner · Awakened Shrub: a small bush that walks on twig legs · Homunculus: a tiny grey-green winged imp-like servant · Lemure: a melting blob of fiendish flesh with a dull human face · Shrieker: a big pale cave mushroom
Row 2: Giant Fire Beetle: a beetle with glowing red glands · Quipper: a small piranha-like fish · Sea Horse · Weasel · Merfolk
Row 3: Noble · Tribal Warrior: a warrior in hides with a spear · Stirge: a mosquito-like bat creature · Acolyte · Drow: a dark elf with white hair
Row 4: Grimlock: a blind grey humanoid with no eyes · Blink Dog: a lean yellow-brown dog with a faint blue shimmer · Dretch: a small pot-bellied grey demon · Flying Sword: a longsword floating in the air by itself · Pseudodragon: a tiny red-brown dragon the size of a cat
```

Cut: `commoner awakened-shrub homunculus lemure shrieker giant-fire-beetle quipper sea-horse weasel merfolk noble tribal-warrior stirge acolyte drow grimlock blink-dog dretch flying-sword pseudodragon`

### Sheet 02 (done)

```
Sheet 02: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Sprite: a tiny fey with dragonfly wings · Steam Mephit: a small imp made of steam and boiling water · Violet Fungus: a purple mushroom with whip-like tendrils · Deep Gnome (Svirfneblin): a grey-skinned bald gnome · Scout
Row 2: Thug · Cockatrice: a rooster's head on a lizard body, bat wings · Darkmantle: a squid-like cave creature with a webbed cloak of tentacles · Dust Mephit: a small imp made of dust and grit · Gray Ooze: a puddle of grey slime that looks like wet stone
Row 3: Ice Mephit: a small imp made of ice · Magma Mephit: a small imp made of molten rock · Magmin: a small humanoid of cracked, glowing magma · Rust Monster: an insect-like creature with long feathery antennae and rust-red hide · Satyr: a goat-legged fey man with small horns
Row 4: Shadow: a living shadow with pale glowing eyes · Warhorse Skeleton: the skeleton of a warhorse in broken barding · Worg: a huge, evil black wolf with glowing eyes · Swarm of Beetles: a mass of beetles · Swarm of Insects: a cloud of insects
```

Cut: `sprite steam-mephit violet-fungus deep-gnome-svirfneblin scout thug cockatrice darkmantle dust-mephit gray-ooze ice-mephit magma-mephit magmin rust-monster satyr shadow warhorse-skeleton worg swarm-of-beetles swarm-of-insects`

### Sheet 03 (done)

```
Sheet 03: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Duergar: a grey-skinned grey dwarf · Spy · Animated Armor: an empty suit of plate armour that moves by itself · Death Dog: a lean two-headed black dog · Dryad: a tree spirit, a woman with bark skin and leaf hair
Row 2: Hippogriff: an eagle's head and wings on a horse · Specter: a pale, faceless, wispy ghost · Swarm of Quippers: a school of piranha-like fish · Bandit Captain · Berserker
Row 3: Cult Fanatic · Druid · Priest · Wererat, Human Form: a wiry, shifty person, a wererat in human form · Wererat, Hybrid Form: a rat-man
Row 4: Ankheg: a giant burrowing insect with big mandibles · Awakened Tree: a tree with a face in its bark · Azer: a dwarf-like being of bronze with flames for hair and beard · Centaur · Ettercap: a hunched spider-like humanoid with fangs
```

Cut: `duergar spy animated-armor death-dog dryad hippogriff specter swarm-of-quippers bandit-captain berserker cult-fanatic druid priest wererat-human wererat-hybrid ankheg awakened-tree azer centaur ettercap`

### Sheet 04 (done)

```
Sheet 04: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Gelatinous Cube: a clear cube of jelly with bones and coins inside · Ghast: a ghoul, more rotten and foul · Gibbering Mouther: a blob of flesh covered in mouths and eyes · Grick: a worm-like creature with a beak ringed by four tentacles · Griffon: an eagle's head and wings on a lion
Row 2: Merrow: an ogre-like sea brute with seaweed and webbed claws · Mimic: a treasure chest with teeth and a long tongue · Ochre Jelly: a yellow-orange ooze · Pegasus: a white winged horse · Rug of Smothering: an ornate rug rising like a living thing
Row 3: Sea Hag: a hideous hag with seaweed hair and fish-like skin · Will-o'-Wisp: a floating ball of pale light in swamp mist · Knight · Veteran · Werewolf, Human Form: a rugged, wild-haired person, a werewolf in human form
Row 4: Werewolf, Hybrid Form: a wolf-man · Bearded Devil: a devil with a beard of writhing tendrils · Doppelganger: a grey, featureless humanoid with blank white eyes · Manticore: a lion with a man's face, bat wings and a spiked tail · Nightmare: a black horse with a mane and hooves of fire
```

Cut: `gelatinous-cube ghast gibbering-mouther grick griffon merrow mimic ochre-jelly pegasus rug-of-smothering sea-hag will-o-wisp knight veteran werewolf-human werewolf-hybrid bearded-devil doppelganger manticore nightmare`

### Sheet 05 (done)

```
Sheet 05: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Phase Spider: a giant spider with a faint blue shimmer · Winter Wolf: a huge white wolf breathing frost · Wereboar, Human Form: a burly, bristly person, a wereboar in human form · Wereboar, Hybrid Form: a boar-man · Weretiger, Human Form: a lithe, striking person with amber eyes, a weretiger in human form
Row 2: Weretiger, Hybrid Form: a tiger-man · Black Pudding: a black, glistening ooze · Chuul: a lobster-like aberration with pincers and tentacles at its mouth · Couatl: a feathered serpent with rainbow wings · Lamia: a woman's upper body on a lion's body
Row 3: Succubus/Incubus: a beautiful fiend with bat wings · Gladiator · Half-Red Dragon Veteran: a soldier with red dragon scales · Werebear, Human Form: a big, bearded, kindly person, a werebear in human form · Werebear, Hybrid Form: a bear-man
Row 4: Barbed Devil: a devil covered in sharp barbs · Bulette: a huge armoured land shark with a fin on its back · Flesh Golem: a stitched-together giant of corpses · Gorgon: a bull made of iron plates, breathing green gas · Night Hag: a blue-black skinned hag with white hair and horns
```

Cut: `phase-spider winter-wolf wereboar-human wereboar-hybrid weretiger-human weretiger-hybrid black-pudding chuul couatl lamia succubus-incubus gladiator half-red-dragon-veteran werebear-human werebear-hybrid barbed-devil bulette flesh-golem gorgon night-hag`

### Sheet 06 (done)

```
Sheet 06: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Otyugh: a bloated three-legged garbage eater with a huge mouth and an eye stalk · Roper: a stalagmite-like creature with one eye, a mouth and long tendrils · Salamander: a fiery serpent-bodied humanoid with a spear · Shambling Mound: a heap of rotting plants shaped like a man · Unicorn
Row 2: Xorn: a barrel-shaped stone creature with three arms and a mouth on top · Young Brass Dragon: a dragon with brass scales · Young White Dragon: a dragon with white scales · Young Black Dragon: a dragon with black scales · Young Copper Dragon: a dragon with copper scales
Row 3: Young Bronze Dragon: a dragon with bronze scales · Young Blue Dragon: a dragon with blue scales · Young Silver Dragon: a dragon with silver scales · Young Gold Dragon: a dragon with gold scales · Mage
Row 4: Chimera: a lion with a goat's head and a dragon's head, and wings · Drider: a dark elf's upper body on a giant spider · Invisible Stalker: an invisible air spirit, a faint swirl in the shape of a body · Vrock: a vulture-headed demon · Oni: a blue-skinned ogre mage with horns
```

Cut: `otyugh roper salamander shambling-mound unicorn xorn young-brass-dragon young-white-dragon young-black-dragon young-copper-dragon young-bronze-dragon young-blue-dragon young-silver-dragon young-gold-dragon mage chimera drider invisible-stalker vrock oni`

### Sheet 07 (done)

```
Sheet 07: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Shield Guardian: a stone-and-iron construct with an amulet · Stone Giant: a giant with grey stone-like skin · Giant Ape · Assassin · Chain Devil: a devil wrapped in hooked chains
Row 2: Cloaker: a manta-like creature that looks like a black leather cloak · Frost Giant: a giant with ice-blue skin and white hair · Hezrou: a toad-like demon · Hydra: a serpent with many heads · Spirit Naga: a dark serpent with a human head
Row 3: Tyrannosaurus Rex · Bone Devil: a skeletal devil with a scorpion's tail · Clay Golem: a golem of clay · Cloud Giant: a pale-skinned giant in fine clothes · Fire Giant: a giant with coal-black skin and flaming red hair
Row 4: Glabrezu: a dog-headed demon with four arms, two with pincers · Treant: a giant tree with a face · Aboleth: a huge fish-like aberration with three eyes and tentacles · Deva: an angel with silver skin · Guardian Naga: a golden serpent with a human head
```

Cut: `shield-guardian stone-giant giant-ape assassin chain-devil cloaker frost-giant hezrou hydra spirit-naga tyrannosaurus-rex bone-devil clay-golem cloud-giant fire-giant glabrezu treant aboleth deva guardian-naga`

### Sheet 08 (done)

```
Sheet 08: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Stone Golem: a golem of stone · Behir: a long blue serpent with many legs, crackling with lightning · Djinni: a blue-skinned genie of the air · Efreeti: a red-skinned genie of fire · Gynosphinx: a lion with a woman's head and eagle wings
Row 2: Horned Devil: a winged devil with horns and a fork · Remorhaz: a huge centipede-like creature glowing with heat · Roc: a gigantic eagle · Archmage · Erinyes: a fallen-angel warrior woman with dark feathered wings
Row 3: Nalfeshnee: a boar-headed demon with small wings · Rakshasa: a tiger-headed fiend in noble clothes · Storm Giant: a giant with sea-green skin · Vampire, Mist Form: a vampire's face in a cloud of red mist · Vampire, Vampire Form: a pale vampire noble
Row 4: Ice Devil: an insect-like devil of ice · Mummy Lord: a crowned mummy king · Purple Worm: a huge purple worm with a gaping round mouth · Iron Golem: a golem of iron · Marilith: a six-armed snake-bodied demon woman with swords
```

Cut: `stone-golem behir djinni efreeti gynosphinx horned-devil remorhaz roc archmage erinyes nalfeshnee rakshasa storm-giant vampire-mist vampire-vampire ice-devil mummy-lord purple-worm iron-golem marilith`


### Sheet 09 (done)

```
Sheet 09: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Planetar: an angel with emerald skin · Androsphinx: a lion with a man's head and eagle wings · Dragon Turtle · Balor: a huge fire demon with a whip · Pit Fiend: a huge red-winged devil lord
Row 2: Lich · Solar: a golden angel · Kraken · Tarrasque: a colossal armoured reptile · Brass Dragon Wyrmling: a small, young dragon with brass scales
Row 3: Copper Dragon Wyrmling: a small, young dragon with copper scales · Black Dragon Wyrmling: a small, young dragon with black scales · Bronze Dragon Wyrmling: a small, young dragon with bronze scales · Green Dragon Wyrmling: a small, young dragon with green scales · Silver Dragon Wyrmling: a small, young dragon with silver scales
Row 4: White Dragon Wyrmling: a small, young dragon with white scales · Blue Dragon Wyrmling: a small, young dragon with blue scales · Gold Dragon Wyrmling: a small, young dragon with gold scales · Red Dragon Wyrmling: a small, young dragon with red scales · Adult Brass Dragon: a big, older dragon with brass scales
```

Cut: `planetar androsphinx dragon-turtle balor pit-fiend lich solar kraken tarrasque brass-dragon-wyrmling copper-dragon-wyrmling black-dragon-wyrmling bronze-dragon-wyrmling green-dragon-wyrmling silver-dragon-wyrmling white-dragon-wyrmling blue-dragon-wyrmling gold-dragon-wyrmling red-dragon-wyrmling adult-brass-dragon`

### Sheet 10 (done)

```
Sheet 10: 20 creatures from the free fantasy rules (SRD 5.1).
Row 1: Adult White Dragon: a big, older dragon with white scales · Adult Black Dragon: a big, older dragon with black scales · Adult Copper Dragon: a big, older dragon with copper scales · Adult Bronze Dragon: a big, older dragon with bronze scales · Adult Green Dragon: a big, older dragon with green scales
Row 2: Adult Blue Dragon: a big, older dragon with blue scales · Adult Silver Dragon: a big, older dragon with silver scales · Adult Gold Dragon: a big, older dragon with gold scales · Adult Red Dragon: a big, older dragon with red scales · Ancient Brass Dragon: a huge, ancient, battle-scarred dragon with brass scales
Row 3: Ancient White Dragon: a huge, ancient, battle-scarred dragon with white scales · Ancient Black Dragon: a huge, ancient, battle-scarred dragon with black scales · Ancient Copper Dragon: a huge, ancient, battle-scarred dragon with copper scales · Ancient Bronze Dragon: a huge, ancient, battle-scarred dragon with bronze scales · Ancient Green Dragon: a huge, ancient, battle-scarred dragon with green scales
Row 4: Ancient Blue Dragon: a huge, ancient, battle-scarred dragon with blue scales · Ancient Silver Dragon: a huge, ancient, battle-scarred dragon with silver scales · Ancient Gold Dragon: a huge, ancient, battle-scarred dragon with gold scales · Ancient Red Dragon: a huge, ancient, battle-scarred dragon with red scales · Giant Rat (Diseased)
```

Cut: `adult-white-dragon adult-black-dragon adult-copper-dragon adult-bronze-dragon adult-green-dragon adult-blue-dragon adult-silver-dragon adult-gold-dragon adult-red-dragon ancient-brass-dragon ancient-white-dragon ancient-black-dragon ancient-copper-dragon ancient-bronze-dragon ancient-green-dragon ancient-blue-dragon ancient-silver-dragon ancient-gold-dragon ancient-red-dragon giant-rat-diseased`

### Sheet 11 (done)

```
Sheet 11: 15 creatures from the free fantasy rules (SRD 5.1).
Row 1: Swarm of Bats · Swarm of Rats · Swarm of Ravens · Swarm of Centipedes · Swarm of Spiders
Row 2: Swarm of Wasps · Wererat, Rat Form · Minotaur Skeleton · Ogre Zombie · Swarm of Poisonous Snakes
Row 3: Werewolf, Wolf Form · Wereboar, Boar Form · Weretiger, Tiger Form · Werebear, Bear Form · Vampire, Bat Form
Leave the last 5 cells empty.
```

Cut: `swarm-of-bats swarm-of-rats swarm-of-ravens swarm-of-centipedes swarm-of-spiders swarm-of-wasps wererat-rat minotaur-skeleton ogre-zombie swarm-of-poisonous-snakes werewolf-wolf wereboar-boar weretiger-tiger werebear-bear vampire-bat`

### Sheet 12 (the 2024 rules, SRD 5.2)

The 2024 rules' 341 creatures (data/srd_monsters_2024.json, from 5e-bits): 316 have a picture under the
same name (19 of them from this sheet); the other 25 are the same creature under a new name and borrow its
picture (Goblin Warrior → goblin, Tough → thug: ui/map_view.gd STAND_IN). The 20 below are new, cut on
2026-12-12 from the user's sheet (Giant Fly is in Open5e's list, not 5e-bits', so the app doesn't use its
picture yet).

```
Sheet 12: 20 creatures from the free fantasy rules (SRD 5.2).
Row 1: Goblin Boss: a goblin chief in mismatched armour with a scimitar · Goblin Minion: a scrawny young goblin with a dagger · Hobgoblin Captain: a hobgoblin officer in polished armour with a plumed helmet · Bugbear Stalker: a hulking bugbear in dark leathers and a hood, with javelins · Guard Captain: a city guard officer in a breastplate and tabard
Row 2: Warrior Infantry: a common foot soldier with spear, shield and leather cap · Tough Boss: a scarred, heavy-set gang leader with a club · Pirate: a weathered sailor with a bandana and a cutlass · Pirate Captain: a pirate captain in a tricorn hat and long coat · Vampire Familiar: a pale, hollow-eyed human servant of a vampire, with a dagger
Row 3: Minotaur of Baphomet: a towering bull-headed brute with demonic markings and a great axe · Sphinx of Lore: a lion's body with a woman's head, wise eyes, feathered wings · Sphinx of Valor: a lion's body with a man's head in a royal headdress, eagle wings · Sphinx of Wonder: a cat-sized sphinx with a lion body, a cheerful face and small wings · Archelon: a huge prehistoric sea turtle
Row 4: Giant Fly: a horse-sized fly with a green-black body and big red eyes · Giant Seahorse: a seahorse big enough to ride · Hippopotamus · Swarm of Crawling Claws: a mass of severed undead hands crawling together · Troll Limb: a severed green troll arm, still clawing by itself
```

Cut: `goblin-boss goblin-minion hobgoblin-captain bugbear-stalker guard-captain warrior-infantry tough-boss pirate pirate-captain vampire-familiar minotaur-of-baphomet sphinx-of-lore sphinx-of-valor sphinx-of-wonder archelon giant-fly giant-seahorse hippopotamus swarm-of-crawling-claws troll-limb`
