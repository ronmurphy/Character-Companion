# Help me pick, for our own character creator (ui/make_quick.gd): what a player would like to do, in
# their own words or by a tap, to the classes and species that fit. The user, 2026-12-21: "if the player
# knows what they want to do but not familar with the classes or races 'i want to be a friend to the
# animals' then we can steer them in the right direction, so we can ask questions if needs be".
# No wizard and no internet: a list of wishes, each with the words people use for it, who fits (how well,
# and why, in our own words) and what the character should start with. When the best two are close and
# there's a question that tells them apart, it's asked (ASK).
extends RefCounted

const U := preload("res://core/util.gd")

# button: the line on the screen (no D&D words); pic: a picture in art/items.
# fits: {class: [how well, why]} · species: {year: [names, best first]} · give: choices for
# core/maker.gd (spells, skills, a background by year).
const WISHES := {
	"close": {"button": "Hit things up close", "pic": "greataxe",
		"words": ["hit", "smash", "axe", "sword", "melee", "strong", "strength", "muscle", "rage", "angry", "anger", "barbarian", "warrior", "fight", "fighter", "fighting", "brawl", "hammer", "crush", "kill", "slash", "stab", "viking", "damage", "gladiator"],
		"fits": {"Barbarian": [3.0, "Gets angry and hits the hardest."], "Fighter": [2.6, "Good with any weapon, and easy to learn."], "Paladin": [2.0, "A heavy sword, and holy power behind it."], "Monk": [1.0, "Many quick hits with fists and feet."]},
		"species": {"2014": ["Half-Orc", "Dwarf"], "2024": ["Orc", "Goliath"]}},
	"far": {"button": "Shoot from far away", "pic": "longbow",
		"words": ["bow", "bows", "archer", "archery", "arrow", "arrows", "shoot", "shooting", "sniper", "far", "distance", "ranged", "crossbow", "hunter", "hunt", "hunting", "aim", "ranger", "legolas", "hawkeye"],
		"fits": {"Ranger": [3.0, "The best with a bow, and at home outdoors."], "Fighter": [2.2, "Trained with every bow there is."], "Rogue": [1.8, "One careful shot from the shadows."], "Warlock": [1.2, "Blasts of magic from a long way off."]},
		"species": {"2014": ["Elf", "Human"], "2024": ["Elf", "Human"]}, "give": {"kit_style": "Archery"}},
	"magic": {"button": "Cast big spells", "pic": "wand-of-magic-missiles",
		"words": ["magic", "magical", "spell", "spells", "cast", "wizard", "sorcerer", "mage", "fireball", "fire", "explode", "explosion", "explosions", "boom", "blast", "lightning", "ice", "elements", "power", "powers", "powerful", "superpowers", "sorcery", "burn", "gandalf", "potter", "hogwarts"],
		"fits": {"Sorcerer": [3.0, "Magic is in your blood: big spells, no books."], "Wizard": [2.8, "Learns every kind of spell from books."], "Warlock": [2.0, "Borrowed magic: few spells, but strong ones."], "Druid": [1.0, "Storms, plants and fire."]},
		"species": {"2014": ["Tiefling", "Elf"], "2024": ["Tiefling", "Gnome"]}},
	"sneak": {"button": "Sneak around and trick people", "pic": "cloak-of-elvenkind",
		"words": ["sneak", "sneaky", "steal", "stealing", "thief", "thieves", "rob", "robber", "hide", "hidden", "shadow", "shadows", "stealth", "stealthy", "lock", "locks", "pickpocket", "assassin", "spy", "ninja", "trick", "tricks", "trickster", "backstab", "rogue", "pirate", "invisible", "dagger", "daggers", "knife", "knives", "criminal", "treasure"],
		"fits": {"Rogue": [3.0, "Hides, picks locks, and strikes where it hurts."], "Monk": [1.6, "Fast and quiet, like a ninja."], "Bard": [1.5, "Talks and tricks a way past anyone."], "Ranger": [1.4, "Never heard, never seen, outdoors."]},
		"species": {"2014": ["Halfling", "Elf"], "2024": ["Halfling", "Elf"]}, "give": {"skills": ["stealth", "sleight-of-hand", "deception"]}},
	"heal": {"button": "Keep my friends alive", "pic": "healers-kit",
		"words": ["heal", "healer", "healing", "cure", "medic", "doctor", "nurse", "help", "helper", "helpful", "support", "save", "friends", "care", "kind", "nice", "cleric", "priest", "buff", "party", "team"],
		"fits": {"Cleric": [3.0, "The best healer, and tough enough to stand in front."], "Druid": [2.0, "Heals with the wild's own magic."], "Bard": [1.9, "Heals, cheers people on, and makes them better."], "Paladin": [1.6, "Heals with a touch, between sword swings."]},
		"species": {"2014": ["Dwarf", "Human"], "2024": ["Dwarf", "Human"]}, "give": {"spells": ["Healing Word", "Cure Wounds"], "skills": ["medicine", "insight"]}},
	"tank": {"button": "Stand in front and take the hits", "pic": "shield",
		"words": ["tank", "protect", "protector", "defend", "defender", "shield", "armor", "armour", "knight", "guard", "guardian", "tough", "front", "wall", "hero", "heroic", "honor", "brave", "paladin", "bodyguard", "survive", "unkillable"],
		"fits": {"Paladin": [3.0, "Heavy armor, a shield, and a promise to protect."], "Fighter": [2.8, "The best armor and lots of ways to use it."], "Barbarian": [2.4, "The most hit points of all."], "Cleric": [1.6, "Armor, a shield, and healing too."]},
		"species": {"2014": ["Dwarf", "Dragonborn"], "2024": ["Dwarf", "Goliath"]}, "give": {"kit_style": "Defense"}},
	"animals": {"button": "Be a friend to the animals", "pic": "sprig-of-mistletoe",
		"words": ["animal", "animals", "pet", "pets", "beast", "beasts", "creature", "creatures", "wolf", "wolves", "bear", "bears", "cat", "cats", "kitten", "kittens", "dog", "dogs", "horse", "horses", "bird", "birds", "squirrel", "squirrels", "snake", "nature", "forest", "forests", "woods", "tree", "trees", "plant", "plants", "flower", "flowers", "wild", "druid", "shapeshift", "shapeshifter", "shapeshifting", "transform", "werewolf", "outdoors", "garden", "earth"],
		"fits": {"Druid": [3.0, "Talks with animals, and turns into one."], "Ranger": [2.6, "Knows the woods and everything that lives there."], "Barbarian": [0.8, "Grew up in the wild."], "Bard": [0.5, "Can charm a beast with a song."]},
		"species": {"2014": ["Elf", "Gnome"], "2024": ["Gnome", "Elf"]},
		"give": {"spells": ["Speak with Animals", "Animal Friendship"], "skills": ["animal-handling", "nature", "survival"], "background": {"2014": "Wanderer"}}},
	"talk": {"button": "Talk, sing and charm my way", "pic": "hat-of-disguise",
		"words": ["talk", "talking", "charm", "charming", "sing", "singer", "singing", "song", "songs", "music", "musician", "guitar", "dance", "dancer", "funny", "joke", "jokes", "laugh", "clown", "persuade", "convince", "lie", "lies", "liar", "social", "leader", "lead", "famous", "bard", "perform", "performer", "flirt", "seduce", "party", "actor", "story", "stories", "diplomat"],
		"fits": {"Bard": [3.0, "Songs that charm, heal and hurt."], "Warlock": [1.6, "Very convincing, and a little scary."], "Sorcerer": [1.4, "Charm comes with the magic."], "Paladin": [1.3, "People follow you."], "Rogue": [1.2, "A smooth liar."]},
		"species": {"2014": ["Half-Elf", "Tiefling"], "2024": ["Human", "Tiefling"]}, "give": {"skills": ["persuasion", "performance", "deception"], "spells": ["Charm Person"]}},
	# --- in their own words only ---
	"fists": {"words": ["punch", "punches", "kick", "kicks", "martial", "karate", "kung", "fist", "fists", "unarmed", "monk", "ninja", "fast", "quick", "speed", "acrobat", "jump", "flip", "boxer", "wrestle", "calm", "zen", "airbender"],
		"fits": {"Monk": [3.2, "Fights with fists and feet, faster than anyone."], "Rogue": [1.2, "Quick and hard to pin down."]}, "species": {"2014": ["Elf", "Halfling"], "2024": ["Elf", "Halfling"]}},
	"dark": {"words": ["dark", "darkness", "evil", "demon", "demons", "devil", "devils", "curse", "curses", "cursed", "witch", "pact", "deal", "creepy", "spooky", "scary", "goth", "edgy", "warlock", "vampire", "ghost", "ghosts", "death", "necromancer", "blood", "eldritch", "cthulhu", "mysterious", "secret", "secrets"],
		"fits": {"Warlock": [3.2, "Made a deal with something strange."], "Sorcerer": [1.4, "Something odd runs in the family."], "Wizard": [1.3, "Reads the books others won't."], "Rogue": [1.0, "Works in the shadows."]}, "species": {"2014": ["Tiefling"], "2024": ["Tiefling"]}},
	"holy": {"words": ["god", "gods", "goddess", "holy", "angel", "angels", "divine", "light", "faith", "pray", "church", "temple", "good", "justice", "religion", "religious", "smite", "crusader"],
		"fits": {"Paladin": [2.9, "A holy warrior with a promise to keep."], "Cleric": [3.0, "A god's own helper."]}, "species": {"2014": ["Human", "Dwarf"], "2024": ["Human", "Dwarf"]}},
	"smart": {"words": ["smart", "book", "books", "clever", "learn", "study", "library", "genius", "brain", "knowledge", "know", "read", "reading", "scientist", "puzzle", "puzzles", "intelligent", "nerd", "scholar", "school", "detective", "investigate"],
		"fits": {"Wizard": [3.2, "The smartest one there, with the book to prove it."], "Bard": [1.2, "Knows a bit of everything."], "Rogue": [1.2, "Notices what others miss."]}, "species": {"2014": ["Gnome", "Elf"], "2024": ["Gnome", "Elf"]}},
	"easy": {"words": ["easy", "easiest", "simple", "beginner", "new", "first", "basic", "learn", "newbie", "noob", "idea", "whatever", "anything", "dunno", "unsure"],
		"fits": {"Fighter": [2.0, "The easiest to learn: pick a target and swing."], "Rogue": [1.7, "Few rules, and always something to do."], "Barbarian": [1.5, "Get angry, hit things."]}, "species": {}},
	"dragon": {"words": ["dragon", "dragons", "scales", "lizard", "dinosaur", "breathe"], "fits": {"Sorcerer": [2.2, "Dragon magic in the blood."], "Paladin": [1.4, "A proud dragon knight."], "Fighter": [1.2, "Scales and steel."]},
		"species": {"2014": ["Dragonborn"], "2024": ["Dragonborn"]}, "sure": true},
	"small": {"words": ["small", "tiny", "little", "short", "cute", "hobbit", "frodo", "bilbo", "lucky", "luck", "halfling"], "fits": {"Rogue": [0.9, "Small and quick."], "Bard": [0.6, "Small, with a big voice."]}, "species": {"2014": ["Halfling", "Gnome"], "2024": ["Halfling", "Gnome"]}, "sure": true},
	"big": {"words": ["big", "huge", "giant", "giants", "tall", "massive", "hulk", "ogre", "orc"], "fits": {"Barbarian": [1.4, "Big, loud and hard to stop."], "Fighter": [0.8, "Big, with a big weapon."]}, "species": {"2014": ["Half-Orc", "Dragonborn"], "2024": ["Goliath", "Orc"]}, "sure": true},
	"horns": {"words": ["horns", "horn", "tail", "tiefling", "imp"], "fits": {"Warlock": [1.0, "Horns suit the job."]}, "species": {"2014": ["Tiefling"], "2024": ["Tiefling"]}, "sure": true},
	"elf": {"words": ["elf", "elves", "elven", "ears", "pointy", "graceful", "drow"], "fits": {"Ranger": [0.9, "An elf with a bow."], "Wizard": [0.7, "Elves have time to read."]}, "species": {"2014": ["Elf", "Half-Elf"], "2024": ["Elf"]}, "sure": true},
	"dwarf": {"words": ["dwarf", "dwarves", "beard", "beer", "ale", "mine", "miner", "gimli", "mountain", "mountains"], "fits": {"Cleric": [0.8, "Dwarves make sturdy clerics."], "Fighter": [0.9, "An axe and a shield."]}, "species": {"2014": ["Dwarf"], "2024": ["Dwarf"]}, "sure": true},
	"gnome": {"words": ["gnome", "gnomes", "inventor", "invent", "tinker", "gadgets", "machines", "robot"], "fits": {"Wizard": [1.6, "The nearest thing to an inventor."]}, "species": {"2014": ["Gnome"], "2024": ["Gnome"]}, "sure": true},
}

# Words that turn the next wish round: "no magic", "I don't want to fight", "I hate reading".
const NOT := ["no", "not", "dont", "never", "without", "hate", "avoid", "isnt", "wont", "cant", "less"]
const STOP_NOT := ["but", "just", "only", "instead", "rather", "and"]

# Two that are close, told apart by a question: [the two, the question, each one's answer].
const ASK := [
	["Druid", "Ranger", "With the animals, you'd rather…", "turn into one", "track them, bow in hand"],
	["Sorcerer", "Wizard", "Your magic comes from…", "my blood: I was born with it", "books: I studied for it"],
	["Sorcerer", "Warlock", "Your magic comes from…", "my blood: I was born with it", "a deal with something strange"],
	["Wizard", "Warlock", "Your magic comes from…", "books: I studied for it", "a deal with something strange"],
	["Cleric", "Paladin", "In a fight, you're mostly…", "healing and helping", "swinging a big sword"],
	["Barbarian", "Fighter", "In a fight, you'd rather…", "lose your temper", "keep your head"],
	["Paladin", "Fighter", "You fight for…", "a promise I made", "my friends, or the pay"],
	["Paladin", "Barbarian", "You'd rather…", "wear shining armor", "wear furs and shout"],
	["Rogue", "Monk", "You'd rather…", "strike from the shadows", "dodge, punch and kick"],
	["Bard", "Rogue", "You get past the guard by…", "talking", "never being seen"],
	["Cleric", "Druid", "Your power comes from…", "a god", "the wild"],
	["Cleric", "Bard", "You keep your friends going with…", "prayers and armor", "songs and jokes"],
	["Ranger", "Fighter", "You feel at home…", "in the woods", "on a battlefield"],
	["Ranger", "Rogue", "You feel at home…", "in the woods", "in a dark alley"],
	["Fighter", "Rogue", "You'd rather…", "stand and fight", "sneak and strike"],
]

static func buttons() -> Array:
	return WISHES.keys().filter(func(k): return WISHES[k].has("button"))

static func _words(s: String) -> PackedStringArray:
	var x := s.to_lower().replace("’", "").replace("'", "")
	return RegEx.create_from_string("[^a-z]+").sub(x, " ", true).strip_edges().split(" ", false)

static func _means(word: String, list: Array) -> bool:
	if word in list:
		return true
	# "sneaking", "healers", "swordfighter": a longer word that starts with one of five letters or more.
	if word.length() >= 5:
		for w in list:
			if str(w).length() >= 4 and word.begins_with(str(w)) and word.length() - str(w).length() <= 4:
				return true
	return false

# The wishes in someone's own words: {wish: 1 or -1}.
static func read(text: String) -> Dictionary:
	var out := {}
	var turned := 0  # words left that a "no" still turns round
	for w in _words(text):
		if w in NOT:
			turned = 5
			continue
		if w in STOP_NOT:
			turned = 0
			continue
		for k in WISHES:
			if _means(w, WISHES[k].words):
				if turned > 0:
					out[k] = -1
				elif not out.has(k):
					out[k] = 1
		turned = maxi(0, turned - 1)
	return out

# Who fits: {fits: [{class, why, score, species}] best first (three at most), species, ask: {…} or {},
# give: choices}. wishes: {wish: 1 | -1}, the taps and the words together. Empty fits: nothing said.
static func fit(wishes: Dictionary, year: String) -> Dictionary:
	var score := {}
	var why := {}
	var strong := {}
	var kin := {}
	var give := {"spells": [], "skills": []}
	for k in wishes:
		var w: Dictionary = WISHES[k]
		var sign := float(wishes[k])
		for c in w.fits:
			var v: float = w.fits[c][0]
			score[c] = float(score.get(c, 0.0)) + (v if sign > 0 else -v * 1.5)
			if sign > 0 and v > float(strong.get(c, 0.0)):
				strong[c] = v
				why[c] = str(w.fits[c][1])
		var sp: Array = w.species.get(year, []) if w.get("species") is Dictionary else []
		for i in sp.size():
			kin[sp[i]] = float(kin.get(sp[i], 0.0)) + sign * ((10.0 if w.get("sure", false) else 1.0) - 0.4 * i)
		if sign > 0:
			var g: Dictionary = w.get("give", {})
			for a in ["spells", "skills"]:
				for x in g.get(a, []):
					if not x in give[a]:
						give[a].append(x)
			if g.has("kit_style"):
				give["kit_style"] = g.kit_style
			if g.has("background") and str(g.background.get(year, "")) != "":
				give["background"] = str(g.background[year])
	var names := score.keys().filter(func(c): return score[c] > 0.0 and why.has(c))
	names.sort_custom(func(a, b): return score[a] > score[b] or (score[a] == score[b] and a < b))
	names = names.slice(0, 3)
	var kins := kin.keys().filter(func(x): return kin[x] > 0.0)
	kins.sort_custom(func(a, b): return kin[a] > kin[b] or (kin[a] == kin[b] and a < b))
	# sure: they asked for that kind of person (a dragon, a dwarf), whatever the class.
	var out := {"fits": [], "species": kins, "sure": kins.size() > 0 and kin[kins[0]] >= 5.0, "ask": {}, "give": give}
	for c in names:
		out.fits.append({"class": c, "why": why[c], "score": score[c]})
	if names.size() >= 2 and score[names[0]] - score[names[1]] <= 0.7:
		for q in ASK:
			if (q[0] == names[0] and q[1] == names[1]) or (q[0] == names[1] and q[1] == names[0]):
				out.ask = {"q": q[2], "a": [[q[0], q[3]], [q[1], q[4]]]}
				break
	return out

# The species that go well with a fit's class, best first: the kind they asked for; else those that suit
# both the wish and the class; else the class's own.
static func species_for(f: Dictionary, cls: String, year: String) -> Array:
	var own: Array = load("res://core/maker.gd").classes(year)[cls].species
	if f.get("sure", false):
		return f.species.slice(0, 1)
	var both: Array = U.ag(f, "species").filter(func(s): return s in own)
	return both + own.filter(func(s): return not s in both)

# The choices for core/maker.gd from a fit's class: its species, and the spells, skills, gear and
# background the wishes bring.
static func choices(f: Dictionary, cls: String, year: String) -> Dictionary:
	var Maker = load("res://core/maker.gd")
	var cl: Dictionary = Maker.classes(year)[cls]
	var c := {"year": year, "class": cls, "species": species_for(f, cls, year)[0]}
	c["spells"] = f.give.spells.duplicate()
	c["skills"] = f.give.skills.filter(func(s): return s in cl.skills.from)
	if f.give.has("background"):
		c["background"] = f.give.background
	if f.give.has("kit_style"):
		for i in cl.kits.size():
			if str(cl.kits[i].get("style", "")) == f.give.kit_style:
				c["kit"] = i
				c["style"] = f.give.kit_style
				break
	return c
