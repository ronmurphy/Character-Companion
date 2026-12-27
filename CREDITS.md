# Credits and licences

Character Companion uses free fonts, free icons, the free D&D rules and Adobe's standard PDF font widths. Their
licences travel with the app: the text files below are packed into every build.

## Fonts (SIL Open Font License 1.1)

Each font is used as it comes, unchanged. Its licence, with its copyright line, is beside it in `fonts/`.

| Font | Copyright | Licence |
| --- | --- | --- |
| Alegreya | 2011 The Alegreya Project Authors | `fonts/Alegreya-OFL.txt` |
| Fraunces | 2018 The Fraunces Project Authors | `fonts/Fraunces-OFL.txt` |
| IBM Plex Sans | 2017 IBM Corp., Reserved Font Name "Plex" | `fonts/IBMPlexSans-OFL.txt` |
| Lora | 2011 The Lora Project Authors | `fonts/Lora-OFL.txt` |
| Merriweather | 2020 The Merriweather Project Authors | `fonts/Merriweather-OFL.txt` |
| Source Sans 3 | 2010-2020 Adobe, Reserved Font Name "Source" | `fonts/SourceSans3-OFL.txt` |
| Noto Sans Runic | 2022 The Noto Project Authors | `fonts/NotoSansRunic-Regular-OFL.txt` |

## Icons (Apache License 2.0)

`fonts/AppIcons.ttf`: icons from the Material Design Icons by Pictogrammers, as included in Nerd Fonts.
Licence: `fonts/AppIcons-LICENSE.txt`.

## The free rules (Creative Commons Attribution 4.0)

This work includes material taken from the System Reference Document 5.1 ("SRD 5.1") and the System
Reference Document 5.2 ("SRD 5.2") by Wizards of the Coast LLC, available at
https://dnd.wizards.com/resources/systems-reference-document. The SRD 5.1 and SRD 5.2 are licensed under
the Creative Commons Attribution 4.0 International License,
https://creativecommons.org/licenses/by/4.0/legalcode.

- `data/srd_monsters.json` and `data/srd_monsters_2024.json`: the SRD 5.1 and SRD 5.2 stat blocks, shaped from the 5e-bits/5e-database project (MIT).
- `data/srd_classes.json`: the SRD 5.1 and SRD 5.2 classes by level (features, spell slots, the class tables' numbers, the SRD subclasses and feats), for levelling up; shaped from the 5e-bits/5e-database project (MIT), the 2014 Warlock's invocations corrected to the SRD 5.1 table.
- `data/srd_spells.json`: the SRD 5.1 and 5.2 spells, from Open5e (https://open5e.com); the 2014 class spell lists from the 5e SRD API (https://www.dnd5eapi.co).
- `core/srd_items.gd`: SRD 5.1 and 5.2 equipment.
- `data/srd_magic_items.json`: the SRD 5.1 and 5.2 magic items, from Open5e (https://open5e.com).
- `data/loot_drops.json`: our own table of random drops; every item in it is an SRD 5.1 or 5.2 item.

Only the free rules are in the app. A character imported from D&D Beyond brings its own text, which
stays on the player's device.

## Art

The monster token pictures (`art/monsters`), the familiars (`art/familiars`), the weapon, armour, gear, gem and
magic item pictures (`art/items`) and the wizard's picture (`art/wizard.png`) were made for this app. The sheets
they were cut from are described in `docs/token-art/` and `docs/item-art/`. The furniture for the maps
(`art/things`: models and pictures) was made for this app and its sister app Panel Maker (`tools/bake_things.gd`).

## PDF font widths (Adobe)

`core/pdf_metrics.gd` holds the character widths of the standard PDF fonts (Helvetica and Helvetica-Bold, Zapf
Dingbats), for reading a D&D Beyond sheet PDF inside the app. `tools/gen_pdf_metrics.py` makes it from two
sources:

- Adobe's Core 14 AFM font metrics. Copyright (c) 1985, 1987, 1989, 1990, 1997 Adobe Systems Incorporated. All
  Rights Reserved. The terms in the readme that comes with them (matplotlib's copy): the files may be used,
  copied and distributed for any purpose and without charge, with or without modification, provided that all
  copyright notices are retained.
- The Adobe Glyph List (glyph names to Unicode), Copyright 2002-2019 Adobe, under the BSD 3-Clause licence, as
  fontTools ships it.

## Sounds

The sounds in `sounds/` were made for this app with earshot (https://github.com/Leonxlnx/earshot, MIT
License), which renders sound effects in code; what it renders is ours, free for any use.
