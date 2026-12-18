# Item pictures

Sheets 1–9 are done, the user's from Gemini, cut into `art/items/` (sheets 1–8 on 2026-12-12, sheet 9 on
2026-12-16) with `~/.config/plasmallm/tools/item-sheet-cut.py` (the background taken out, 256 px, transparent). The
script and the sheets' pictures (`art-source/`) are on the owner's computer, not in this copy. `art/items/` now has
167 pictures: 38 from sheets 1 and 2, and 129 from sheets 3–9.

- Sheets 1 and 2 (`art-source/weapons_1.jpeg`, `weapons_2.jpeg`): the weapons, a shield and a treasure chest. They
  have no "Cut" line here: their pictures are named as their files in `art/items/`.
- Sheets 3–7 (`art-source/items_3.jpeg`…`items_7.jpeg`), for the loot claim: the armour and gear monsters carry, and
  the random drops in `data/loot_drops.json` (free rules only, SRD 5.1 and 5.2).
- Sheet 8: the rest of what monsters carry, and 14 everyday things from the starting packs.
- Sheet 9: the gems and spell materials.

Each sheet's "Cut" line names its pictures. `tests/srd_data_check.gd` checks every drop has its picture,
`tests/loot_check.gd` everything a monster carries (2014 and 2024).

To cut a sheet again: `item-sheet-cut.py art-source/items_N.jpeg 5 4 OUT 256 <its Cut line>`.
For more pictures later, add a sheet below in the same way.

The Gear tab uses these pictures too (`core/item_look.gd`): it finds an item's picture by its name (the longest
picture whose words are in the name: Flame Tongue Longsword shows `longsword`, Potion of Healing (Superior) shows
`potion-of-healing`), else its weapon's, its armour type's or its kind's; an item with none shows a letter tile.

## How to make a sheet

1. In the Gemini chat that made the weapons, attach `weapons_1.jpeg` (in `art-source/`) as the sample.
2. Paste **the style** (below) once.
3. Paste one sheet's text at a time (only the text inside the box, not the Cut line).
4. Save each sheet as `items_3.jpeg`, `items_4.jpeg`… in `art-source/`. Claude cuts them.

A cell that comes out wrong is fine: say which, and it goes on a later sheet.

## The style (paste once)

```
Make sheets of fantasy item pictures for a tabletop role-playing game app, in the same style as the
attached weapons sheet.

Each sheet is one square picture, 2048 x 2048 pixels, with 20 items laid out evenly in 5 columns and
4 rows. No grid lines: every item sits on one plain, very dark brown background (#252118) that fills
the whole sheet, centred in its own area, with clear space around it so no two items touch.

Style: detailed digital painting, like classic fantasy game inventory icons; realistic materials
(worn leather, steel, glass, wood, cloth); soft light from the front and above; each item shown whole,
at a slight angle, filling most of its area. Magic items have a faint glow or a gem, but the item
itself stays clear.

No text, labels, numbers, frames or borders. Fill the areas left to right, top to bottom, in the order
I give; leave any area I don't name empty (just the dark background).

I'll send one sheet's list at a time.
```

## The sheets

### Sheet 3: armour and ammunition

```
Sheet 3: armour and ammunition.
Row 1: Padded Armour: a quilted cloth jerkin · Leather Armour: a brown leather breastplate and shoulder pieces · Studded Leather Armour: leather armour set with small steel rivets · Hide Armour: a rough fur and hide tunic · Chain Shirt: a short shirt of steel rings
Row 2: Scale Mail: a coat of overlapping steel scales · Breastplate: a polished steel chest plate · Half Plate: steel plates over the chest and shoulders, with a skirt of rings · Ring Mail: a leather coat with heavy iron rings sewn on · Chain Mail: a full-length coat of steel rings with a hood
Row 3: Splint Armour: a suit of vertical steel strips over leather · Plate Armour: a full suit of shining plate armour · Arrows: a bundle of twenty arrows tied with cord · Crossbow Bolts: a bundle of short crossbow bolts · Sling Bullets: a small pile of lead sling bullets
Row 4: Blowgun Needles: a little case of thin needles · Quiver: a leather quiver full of arrows · Backpack: a leather adventurer's backpack · Bedroll: a rolled blanket tied with straps · Coin Pouch: a leather pouch spilling a few gold coins
```

Cut: `padded-armor leather-armor studded-leather-armor hide-armor chain-shirt scale-mail breastplate half-plate-armor ring-mail chain-mail splint-armor plate-armor arrows crossbow-bolts sling-bullets blowgun-needles quiver backpack bedroll coin-pouch`

### Sheet 4: common drops

```
Sheet 4: adventuring gear and common potions.
Row 1: Potion of Healing: a round bottle of glowing red liquid with a cork · Potion of Climbing: a bottle of liquid in brown, silver and grey layers · Spell Scroll: a rolled parchment scroll with a wax seal and faint glowing runes · Healer's Kit: a leather satchel with bandages and herbs · Antitoxin: a small glass vial of pale green liquid
Row 2: Alchemist's Fire: a clay flask with a burning wick and orange glow · Acid: a glass vial of bubbling yellow-green liquid · Holy Water: a silver flask with a holy symbol, glowing softly · Oil: a stoppered clay flask of lamp oil · Caltrops: a little pile of four-spiked iron caltrops beside a cloth bag
Row 3: Ball Bearings: a cloth bag spilling tiny steel balls · Rope: a coil of silk rope · Hooded Lantern: a brass lantern with a hinged hood, lit · Crowbar: an iron crowbar · Grappling Hook: a three-pronged iron hook with rope tied on
Row 4: Manacles: a pair of iron manacles with a chain · Thieves' Tools: a small leather roll of lock picks · Climber's Kit: pitons, a hammer and a harness · Hunting Trap: a steel-jawed trap, open · Torch: a burning wooden torch
```

Cut: `potion-of-healing potion-of-climbing spell-scroll healers-kit antitoxin alchemists-fire acid holy-water oil caltrops ball-bearings rope hooded-lantern crowbar grappling-hook manacles thieves-tools climbers-kit hunting-trap torch`

### Sheet 5: uncommon drops (1 of 3)

```
Sheet 5: magic items.
Row 1: Potion of Greater Healing: a tall bottle of bright red liquid, glowing · Bag of Holding: a plain cloth sack with a faint purple shimmer at its mouth · Cloak of Protection: a deep blue cloak with a silver clasp · Boots of Elvenkind: soft green leather boots with leaf patterns · Cloak of Elvenkind: a grey-green hooded cloak that blends into shadow
Row 2: Goggles of Night: dark-lensed goggles on a leather strap · Pearl of Power: a large white pearl glowing softly · Wand of Magic Missiles: a slim wand with a violet crystal tip · Wand of Web: a pale wand with silky threads wound round it · Wand of Secrets: a dark wand with a small keyhole-shaped gem
Row 3: Wand of Magic Detection: a wand with a clear crystal tip, glowing blue · Immovable Rod: an iron rod with a button at one end · Ring of Jumping: a gold ring with a small green gem · Ring of Mind Shielding: a silver ring with a purple gem · Ring of Swimming: a ring shaped like a curling wave, with a blue gem
Row 4: Ring of Water Walking: a silver ring with a pale aqua gem · Rope of Climbing: a coil of rope that rises like a snake · Decanter of Endless Water: a stoppered glass decanter of swirling water · Hat of Disguise: a wide-brimmed traveller's hat with a feather · Bracers of Archery: leather bracers with arrow designs
```

Cut: `potion-of-greater-healing bag-of-holding cloak-of-protection boots-of-elvenkind cloak-of-elvenkind goggles-of-night pearl-of-power wand-of-magic-missiles wand-of-web wand-of-secrets wand-of-magic-detection immovable-rod ring-of-jumping ring-of-mind-shielding ring-of-swimming ring-of-water-walking rope-of-climbing decanter-of-endless-water hat-of-disguise bracers-of-archery`

### Sheet 6: uncommon drops (2 of 3)

```
Sheet 6: magic items.
Row 1: Brooch of Shielding: a round silver brooch with a shield design · Circlet of Blasting: a thin gold circlet with a red gem · Gauntlets of Ogre Power: heavy iron gauntlets · Headband of Intellect: a silver headband with a blue gem · Javelin of Lightning: a javelin with crackling lightning along its shaft
Row 2: Potion of Water Breathing: a bottle of clear green liquid with a bubble inside · Potion of Animal Friendship: a bottle of muddy brown liquid with a leaf on the cork · Potion of Growth: a bottle of red liquid with a tiny crystal floating in it · Potion of Resistance: a bottle of liquid shimmering in several colours · Bag of Tricks: a small grey furry bag
Row 3: Boots of Striding and Springing: sturdy leather boots with springy soles · Gloves of Swimming and Climbing: green webbed leather gloves · Medallion of Thoughts: a bronze medallion with an eye design on a chain · Necklace of Adaptation: a silver chain with a glass bubble pendant · Periapt of Health: a gold amulet with a red gem
Row 4: Periapt of Wound Closure: a silver amulet with a white gem · Slippers of Spider Climbing: soft black slippers with a spider-web pattern · Luckstone: a smooth polished agate stone · Wind Fan: a folding paper fan with swirling wind designs · Winged Boots: leather boots with small feathered wings at the heels
```

Cut: `brooch-of-shielding circlet-of-blasting gauntlets-of-ogre-power headband-of-intellect javelin-of-lightning potion-of-water-breathing potion-of-animal-friendship potion-of-growth potion-of-resistance bag-of-tricks boots-of-striding-and-springing gloves-of-swimming-and-climbing medallion-of-thoughts necklace-of-adaptation periapt-of-health periapt-of-wound-closure slippers-of-spider-climbing luckstone wind-fan winged-boots`

### Sheet 7: uncommon drops (3 of 3)

```
Sheet 7: magic items.
Row 1: Lantern of Revealing: an ornate lantern with a pale blue flame · Dust of Disappearance: a small pouch spilling sparkling dust · Eyes of Minute Seeing: a pair of crystal lenses · Eyes of the Eagle: a pair of golden-tinted crystal lenses · Helm of Comprehending Languages: an open steel helmet with script engraved around it
Row 2: Mithral Chain Shirt: a light, silvery shirt of fine rings, gleaming · Wand of the War Mage: a sturdy wand with a red crystal tip · Magic Arrows: three arrows with glowing blue heads · Magic Shield: a round steel shield with a faint blue glow
Leave the last 11 areas empty.
```

Cut: `lantern-of-revealing dust-of-disappearance eyes-of-minute-seeing eyes-of-the-eagle helm-of-comprehending-languages mithral-chain-shirt wand-of-the-war-mage ammunition-plus-1 shield-plus-1`

### Sheet 8: the rest of what monsters carry, and everyday gear (done: `art-source/items_8.jpeg`)

Row 1 and the wand: the rest of what monsters carry (`tests/loot_check.gd` checks every monster's
gear has its picture). The other 14: the most-carried gear from the starting packs, for the Gear tab later.

```
Sheet 8: weapons and everyday gear.
Row 1: Light Hammer: a small one-handed hammer with a short handle · War Pick: a long-handled pick with a heavy spike · Net: a weighted fishing net, bundled · Holy Symbol: a silver sun amulet on a chain · Component Pouch: a small leather belt pouch with many little pockets
Row 2: Wand: a plain polished wooden wand · Rations: a day's travel food wrapped in cloth (dried meat, hard bread, cheese) · Waterskin: a full leather water bag with a stopper · Tinderbox: a small tin box with flint and steel · Mess Kit: a tin cup, plate and spoon nested together
Row 3: Piton: three iron climbing spikes with rings · Candle: a lit wax candle on a small iron holder · Blanket: a folded wool blanket · Lamp: a brass oil lamp with a small flame · Book: a closed leather-bound book
Row 4: Ink: a small corked bottle of black ink with a quill pen · Spellbook: a thick spellbook with a clasp and arcane symbols on the cover · Crystal: a clear pointed crystal on a little stand, softly glowing · Orb: a polished glass orb with swirling mist inside · Sprig of Mistletoe: a sprig of mistletoe with white berries, tied with twine
```

Cut: `light-hammer war-pick net holy-symbol component-pouch wand rations waterskin tinderbox mess-kit piton candle blanket lamp book ink spellbook crystal orb sprig-of-mistletoe`

A magic weapon (Longsword, +1 and the like) has no picture of its own: it shows its weapon's, with no glow.

### Sheet 9: gems and spell materials (done: `art-source/items_9.jpeg`, cut 2026-12-16)

The gems and costly materials the free rules' spells name (SRD 5.1 and 5.2): Revivify's diamond,
Identify's pearl, Continual Flame's ruby dust and the rest, for the loot and, later, the DM's
"Enforce spell materials" switch (not built yet). Each item's worth goes with the item in the app, not in the
picture. The Component Pouch and the focuses are already drawn (sheet 8).

```
Sheet 9: gems and spell materials.
Row 1: Diamond: one clear, brilliant-cut diamond, sparkling · Diamonds: a small heap of four clear cut diamonds · Diamond Dust: a tiny corked glass vial of glittering white powder · Ruby: one deep red cut ruby · Ruby Dust: a tiny corked glass vial of glittering red powder
Row 2: Pearl: one lustrous white pearl · Black Pearl: one glossy black pearl with a faint green sheen · Jade: a polished green jade stone · Jade Dust: a tiny corked glass vial of pale green powder · Agate: a polished agate showing its coloured bands
Row 3: Sapphire: one deep blue cut sapphire · Emerald: one green cut emerald · Opal: a milky white opal with rainbow flecks · Jacinth: one orange-red cut gem · Black Onyx: a polished black oval stone
Row 4: Gold Dust: a tiny corked glass vial of gold powder · Platinum Rings: a matching pair of plain platinum rings · Incense: three sticks of incense in a small brass dish, with a thin curl of smoke · Augury Sticks: a bundle of carved bone sticks marked with runes, tied with a cord · Gemstones: a small handful of mixed cut gems (red, blue, green, clear)
```

Cut: `diamond diamonds diamond-dust ruby ruby-dust pearl black-pearl jade jade-dust agate sapphire emerald opal jacinth black-onyx gold-dust platinum-rings incense augury-sticks gemstones`
