# Spell effect shaders (`ui/fx/`)

`ui/fx/` holds 30 `.gdshader` files (GLES3, `gl_compatibility`):

- **27 spell looks**, organised into **9 D&D spell categories** with **3 distinct looks per category** (sections 1-9 below).
  Every one is texture-free, uses constant loop bounds, respects `octaves` (5 on desktop, 3 on phones/tablets), and
  recolours via three ramp uniforms (`col_dark`, `col_mid`, `col_hot`).
- **1 ring that stays on a token** while a spell lasts: `aura_ring.gdshader` (see the end of this file).
- **2 map shaders**, not spell effects: `fog.gdshader` and `light.gdshader` (see the end of this file).

Beside them: `spell_fx.gd` (which look a spell gets, its colours and length), `attack_fx.gd` (attacks drawn in code),
`map_shade.gd` (the fog and light over a map) and `fx_common.gdshaderinc` (shared by the 28 shaders above).

Which look a spell gets: `SpellFx.pick(spell, damage_type, shape)` looks the spell up by name in `BY_NAME`, else picks by
damage type and shape. `BY_NAME` has a few more spells than the tables below, among them the buff spells that put a look
on each target's token (Mage Armor, Longstrider, Fly, Darkvision, Death Ward...). `SpellFx.warm_up` draws every look once,
out of sight, when a map first opens, so a phone doesn't stutter on the first Fireball.

## Shared uniforms

`octaves`, the three colours, `shape`, `dir` and `span` come from `fx_common.gdshaderinc`; `age`, `life` and `seed` are
declared in each shader, and `arriving` in the three teleport shaders.

| Uniform | Type | Default | Purpose |
|---|---|---|---|
| `age` | `float` | `1.0` | Seconds since the effect started |
| `life` | `float` | `3.0` | Total effect duration in seconds (see per-effect notes for single-creature lengths) |
| `seed` | `float` | `1.0` | Per-cast random offset (`0.0–10.0`) |
| `octaves` | `int` | `5` | Noise detail layers (`5` desktop, `3` phone/tablet) |
| `col_dark` | `vec3` | `(0.85, 0.15, 0.02)` | Low/shadow end of the colour ramp (defaults match original Fireball) |
| `col_mid` | `vec3` | `(1.00, 0.55, 0.08)` | Mid-intensity colour of the ramp |
| `col_hot` | `vec3` | `(1.00, 0.95, 0.72)` | Bright peak/core colour of the ramp |
| `shape` | `int` | `0` | `0` sphere, `1` cone (5e width = distance, apex at rect centre), `2` line (starts at rect centre), `3` cube (`max(\|x\|, \|y\|) <= 1`) |
| `dir` | `vec2` | `(1.0, 0.0)` | Unit direction vector in UV space (`y` down) for cones and lines |
| `span` | `float` | `0.15` | Line width divided by line length (e.g. `5.0 / 60.0 = 0.0833`) |
| `arriving` | `bool` | `false` | Teleport shaders only (`mist_step`, `portal_rift`, `thunder_blink`): `false` vanishes from departure square, `true` materializes at landing square |

The single-creature looks (sections 7-9) have their own `age` and `life` defaults: the recommended lengths in their tables.
The app sets `age` as an effect plays.

### Colour ramps (`SpellFx.ramp(damage_type)`)

All ten 5e damage types plus four non-damage spell categories:

- **fire** — dark crimson → bright orange → white-hot yellow *(default; matches original Fireball)*
- **cold** — glacial blue → icy cyan → frost white
- **lightning** — electric violet-blue → bright sky-blue → blinding white
- **thunder** — storm slate-blue → steel blue-grey → silver-white
- **acid** — caustic dark green → vivid chartreuse → sizzling yellow-white
- **poison** — murky olive-green → sickly yellow-green → noxious pale lime
- **necrotic** — deep void purple → bruised plum-violet → ghostly lavender-white
- **radiant** — burnished gold → brilliant sun-amber → blinding cream-white
- **force** — arcane indigo → luminous periwinkle blue-violet → pale starlight white
- **psychic** — deep crimson-magenta → electric magenta-pink → bright rose-white
- **water** — deep ocean teal → sunlit turquoise → foamy sea-white
- **healing** — warm emerald-gold → spring gold-green → soft cream-white
- **teleport** — twilight indigo → silvery violet-blue → astral white
- **shapeshift** — forest emerald-amber → vibrant primal gold → luminous cream-white

---

## 1. Fire & Combustion

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `fire_ball.gdshader` | Roiling turbulent fireball that swells to fill the area, then dies into dark smoke *(default uniforms match original Fireball)* | *Fireball*, *Delayed Blast Fireball*, *Meteor Swarm*; recolours cleanly for explosive blasts of any damage type | Sphere, Cone, Line, Cube | `3.0 s` |
| `fire_wave.gdshader` | Bright shockwave front racing outward/along with licking flames behind it and a scorched trail | *Burning Hands*, *Flame Strike*, *Fire Storm*, *Aganazzar's Scorcher*; any sweeping elemental blast | Sphere, Cone, Line, Cube | `3.0 s` |
| `fire_embers.gdshader` | Quick flash followed by a swirling or streaming storm of bright embers over a soft glow | *Flaming Sphere*, *Wall of Fire*, *Incendiary Cloud*; lingering burning or glowing zones | Sphere, Cone, Line, Cube | `3.0 s` |

## 2. Lightning & Thunder (Electric / Storm)

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `arc_bolts.gdshader` | Stuttered jagged branching lightning bolts snapping along a cone/line or radiating across a sphere/cube with ozone glow | *Lightning Bolt*, *Chain Lightning*, *Witch Bolt*, *Lightning Lure* (lightning, force) | Sphere, Cone, Line, Cube | `3.0 s` |
| `shock_ripple.gdshader` | Concentric booming sonic pressure rings racing outward/along with crisp bright crests and vibrating air shimmer | *Thunderwave*, *Shatter*, *Destructive Wave*, *Booming Blade* (thunder, force) | Sphere, Cone, Line, Cube | `3.0 s` |
| `storm_spark.gdshader` | Dark roiling storm vapour lit from within by flickering sheet-lightning pockets and snapping static sparks | *Call Lightning*, *Storm Sphere*, *Shocking Grasp*, *Storm of Vengeance* (lightning, thunder) | Sphere, Cone, Line, Cube | `3.0 s` |

## 3. Cold & Water (Ice / Hydro)

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `frost_crystals.gdshader` | Spreading icy rime with sharp Voronoi-faceted crystal shards, freezing front, and cold specular glints | *Cone of Cold*, *Ice Storm*, *Ray of Frost*, *Armor of Agathys*, *Frostbite* (cold) | Sphere, Cone, Line, Cube | `3.0 s` |
| `water_surge.gdshader` | Cresting, foaming tidal wave surge with rolling whitecap bands and shimmering aquatic caustic networks | *Tidal Wave*, *Control Water*, *Tsunami*, *Wall of Water*, *Watery Sphere* (water, cold, bludgeoning) | Sphere, Cone, Line, Cube | `3.0 s` |
| `blizzard_swirl.gdshader` | Whirling snow/sleet gale ribbons and elongated pelting ice needles driven through freezing mist | *Sleet Storm*, *Freezing Sphere*, *Ice Knife*, *Snilloc's Snowball Swarm* (cold, water) | Sphere, Cone, Line, Cube | `3.0 s` |

## 4. Acid, Poison & Necrotic (Venom / Decay)

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `drifting_cloud.gdshader` | Thick domain-warped volumetric vapour billowing and churning slowly in layered toxic eddies | *Stinking Cloud*, *Cloudkill*, *Fog Cloud*, *Poison Spray*, *Gaseous Form* (poison, acid, necrotic) | Sphere, Cone, Line, Cube | `3.0 s` |
| `acid_boil.gdshader` | Bubbling caustic pool with expanding popping blister rings and a bright sizzling corrosion rim | *Acid Splash*, *Vitriolic Sphere*, *Melf's Acid Arrow*, *Tasha's Caustic Brew* (acid, poison) | Sphere, Cone, Line, Cube | `3.0 s` |
| `shadow_tendrils.gdshader` | Writhing inky dark smoke tendrils coiling across the area with eerie glowing veins and a pulsing drain core | *Circle of Death*, *Blight*, *Chill Touch*, *Arms of Hadar*, *Hunger of Hadar*, *Toll the Dead* (necrotic) | Sphere, Cone, Line, Cube | `3.0 s` |

## 5. Radiant & Arcane Force

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `radiant_rays.gdshader` | Rotating sunbeam shafts (or fanning light beams in cones/lines) with a bright solar halo flare | *Sacred Flame*, *Moonbeam*, *Sunbeam*, *Sunburst*, *Daylight*, *Guiding Bolt*, *Sickening Radiance* (radiant) | Sphere, Cone, Line, Cube | `3.0 s` |
| `force_pulse.gdshader` | Crisp hex-faceted arcane energy lattice lit by sweeping energy waves and a sharp glowing boundary rim | *Magic Missile*, *Eldritch Blast*, *Shield*, *Wall of Force*, *Forcecage*, *Disintegrate* (force, radiant) | Sphere, Cone, Line, Cube | `3.0 s` |
| `starlight_vortex.gdshader` | Spiraling astral nebula ribbons packed with twinkling four-pointed starlight motes | *Faerie Fire*, *Crown of Stars*, *Gravity Sinkhole*, *Maddening Darkness*, *Starry Wisp* (force, radiant, psychic) | Sphere, Cone, Line, Cube | `3.0 s` |

## 6. Psychic & Mind (Enchantment / Illusion)

| File | Look | Suited spells & damage types | Shapes | Duration |
|---|---|---|---|---|
| `psychic_waves.gdshader` | Dual-source interfering brainwave ripples pulsing and shimmering across the area | *Dissonant Whispers*, *Mind Whip*, *Psychic Scream*, *Mind Sliver* (psychic) | Sphere, Cone, Line, Cube | `3.0 s` |
| `mind_shatter.gdshader` | Jagged Voronoi glass/synapse fracture cracks and strobing kaleidoscopic shard glints | *Synaptic Static*, *Phantasmal Killer*, *Psychic Lance*, *Feeblemind* (psychic, force) | Sphere, Cone, Line, Cube | `3.0 s` |
| `hypnotic_swirl.gdshader` | Mesmerizing counter-rotating ribbon spirals weaving across the shape | *Hypnotic Pattern*, *Confusion*, *Enemies Abound*, *Color Spray*, *Prismatic Spray* (psychic, radiant) | Sphere, Cone, Line, Cube | `3.0 s` |

## 7. Healing & Blessing (Single-Creature & Area)

For single-creature casts, centre the `ColorRect` on the token (3 × token size wide; token rim sits at `length(p) = 0.4`). All three also adapt to full area shapes for party heals and auras.

| File | Look | Suited spells & ramps | Shapes | Recommended `life` |
|---|---|---|---|---|
| `healing_bloom.gdshader` | Warm rising blossom rings, petal-like rim aura hugging `r = 0.4`, and gently ascending sparkles | *Cure Wounds*, *Healing Word*, *Mass Cure Wounds*, *Prayer of Healing*, *Heal*, *Revivify* (healing, radiant) | Single token, Sphere, Cone, Line, Cube | `2.0 s` (`3.0 s` area) |
| `divine_sigil.gdshader` | Crisp rotating concentric sacred ward circles, rune ticks, and inscribed hexagram hugging `r = 0.4` (chevrons & rails in cones/lines) | *Spirit Guardians*, *Bless*, *Shield of Faith*, *Beacon of Hope*, *Hallow*, *Sanctuary* (radiant, healing, force) | Single token, Sphere, Cone, Line, Cube | `2.4 s` (`3.0 s` area) |
| `life_stream.gdshader` | Three luminous ascending ribbons weaving gracefully around the token rim with floating light dust | *Aura of Vitality*, *Lay on Hands*, *Aid*, *Heroism*, *Regenerate*, *Lesser/Greater Restoration* (healing, radiant) | Single token, Sphere, Cone, Line, Cube | `2.2 s` (`3.0 s` area) |

## 8. Teleportation (Single-Creature, two-stage via `arriving`)

Centre the `ColorRect` on the departing token (`arriving = false`) and then on the destination token (`arriving = true`), 3 × token size wide (`length(p) = 0.4` = token rim).

| File | Look | Suited spells & ramps | Uniforms | Recommended `life` |
|---|---|---|---|---|
| `mist_step.gdshader` | Ethereal swirling mist puffs and sharp blink flash: scatters outward on vanish (`arriving = false`), condenses inward and flashes on arrival (`arriving = true`) | *Misty Step*, *Far Step*, *Blink*, *Fey Step* (teleport, cold, necrotic) | `arriving` (`false` / `true`) | `1.6 s` per end |
| `portal_rift.gdshader` | Swirling circular dimensional rift with a dark planar void core and crackling glowing rim: pulls inward and snaps shut on vanish, tears open on arrival | *Dimension Door*, *Teleport*, *Arcane Gate*, *Banishment*, *Plane Shift*, *Scatter* (teleport, force, necrotic) | `arriving` (`false` / `true`) | `2.0 s` per end |
| `thunder_blink.gdshader` | High-energy warp ring + vertical phase-shift streaks and snap sparks: implodes into a flash on vanish, explodes outward on arrival | *Thunder Step*, *Vortex Warp*, *Steel Wind Strike*, *Benign Transposition* (teleport, lightning, thunder) | `arriving` (`false` / `true`) | `1.5 s` per end |

## 9. Shapeshift & Transmutation (Single-Creature)

Centre the `ColorRect` on the token, 3 × token size wide (`length(p) = 0.4` = token rim).

| File | Look | Suited spells & ramps | Shapes | Recommended `life` |
|---|---|---|---|---|
| `morph_swirl.gdshader` | Counter-rotating double-helix ribbons tightening around `r = 0.4`, peaking in a bright mid-shift cocoon flare, then shedding primal motes | *Wild Shape*, *Polymorph*, *Alter Self*, *Meld into Stone* (shapeshift, healing, force) | Single token | `2.0 s` |
| `arcane_veil.gdshader` | Luminous glamer shimmer curtain gliding top-to-bottom across the token with trailing mirage waves, sparkles, and a rim halo | *Disguise Self*, *Seeming*, *Invisibility*, *Greater Invisibility*, *Blur*, *Mirror Image* (teleport, psychic, force) | Single token | `1.8 s` |
| `primal_burst.gdshader` | Three surging octagonal transmutation rings, radial growth rays, and a pulsing rim flash expanding outward from `r = 0.4` | *Enlarge/Reduce*, *True Polymorph*, *Shapechange*, *Barkskin*, *Stoneskin*, *Haste* (shapeshift, radiant, force) | Single token | `1.8 s` |

## Single-target spells and smites (drawn in code, `attack_fx.gd`)

Not shaders: a spell attack or a single-target save spell between two tokens (the user's pick D,
2026-12-13, `mockups/shots/app/spell-bolt-options.jpg`). Its look on the way by name (`BEAMS`): a
crackling beam (*Eldritch Blast*, *Witch Bolt*), a straight ray with glints (*Ray of Frost*,
*Scorching Ray*, *Disintegrate*), else a bolt with sparks (*Fire Bolt*, *Guiding Bolt*). On a hit, a
burst by damage type (`_burst`): fire flares, force hexagons, ice shards, forked sparks, thunder or
psychic rings, a radiant star, necrotic wisps, an acid or poison splash. A miss flies past with none.
Picture: `mockups/shots/app/spell-bolts-built.jpg` (`tests/render_attack.gd`, its "spells" set).
A smite (Divine Smite, Searing Smite...) comes through the weapon already swung: no bolt from the caster, only a small
radiant burst on the target (`SMITE_T`, 1 s).

## The ring that stays on a token (`aura_ring.gdshader`)

Not one of the 27: it doesn't end. `t` (seconds) moves it, and `ui/map_view.gd` and `ui/map_still.gd` set it while the
spell lasts. `SpellFx.aura_material` builds it, `SpellFx.aura_place` sizes it. It uses the shared ramp uniforms
(default: the radiant ramp) and `octaves` (4 on desktop, 3 on phones/tablets). It moves 20 times a second on a computer
and 12 on a phone or tablet, for the battery (`aura_step_s`). Two modes (`mode`):

| `mode` | Look | Spell |
|---|---|---|
| `0` spirits | Six spirits circling at the spell's edge (`ring`), over a faint glow of its area, so everyone sees who is inside | *Spirit Guardians* |
| `1` flames | Flames closing round the token, warm (fire's colours) or chill (cold's) | *Fire Shield* |

## Map shaders (`fog.gdshader`, `light.gdshader`, set up by `map_shade.gd`)

Not spell effects. They draw the dark over a map's picture, under the tokens, on the map sideways and on the phone held
upright. Both read masks made by `core/walls.gd`, so they use textures; the DM's screen sees through them (`see = 1`).

- `fog.gdshader`: fog of war, dark and softly clouded over the rooms the players haven't been in, drifting slowly.
  The clouds' noise is read from a 256 x 256 tile of random values (`map_shade.gd` `noise_tex`, also given to the
  3D view's fog), not made with `sin()`, and none is made where the fog is clear: on a slow tablet's graphics chip
  the clouds had taken more than a frame (Christmas, 2026-12-19: the 2D map at 30 fps with them, 60 without).
- `light.gdshader`: light and darkvision. Light levels in the mask: dark, dim, bright. Where a player's darkvision
  reaches, the dark shows the picture in grey; without it, black. Past the walls from their token, black, except
  where the party has been with Explore's fog on (the map in a dim grey).
