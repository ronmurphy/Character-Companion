# A name for each monster the DM places or copies, "Kenny (Bandit)" instead of "Bandit 5" (the
# user, 2026-12-11: "the players got confused at who was who due to the init number and the monster
# number"; their pick B in mockups/shots/app/name-tag-options.jpg, 2026-12-12). The map shows
# "Kenny" under the token; the card, the turn list and History say "Kenny (Bandit)". No name is used
# twice on a map while the one who has it is there, and the first letters differ when they can, so
# "Kenny!" and "Moll!" sound apart across the table. Our own names, plain and fantasy, none taken from
# books, films or games (the user: "no Boromir, but Bearugard is ok"), and none a player's at the table.
#   MonsterNames.pick(names_on_the_map, "Bandit")   # "Kenny (Bandit)", or "" when all are taken
#   MonsterNames.short("Kenny (Bandit)")             # "Kenny"
#   MonsterNames.kind_of(tk)                          # "Bandit": from its name, else its stat block
extends RefCounted

const Monsters := preload("res://core/monsters.gd")

const NAMES := [
	"Aldo", "Ambrel", "Aggie", "Arvo",
	"Bearugard", "Bertha", "Brannoc", "Bix", "Brindle",
	"Cobb", "Corla", "Cuthbert", "Crumb",
	"Dunstan", "Dilys", "Dorrin", "Duffy", "Dobbs",
	"Edna", "Ebbin", "Esk", "Ewart",
	"Fenwick", "Flossie", "Fergus", "Fitch", "Fenna",
	"Gorm", "Gertie", "Grubb", "Gwen",
	"Hesk", "Hattie", "Horace", "Hob", "Hollis",
	"Ingrid", "Ivo", "Ismay", "Irk",
	"Jasper", "Jessop", "Jorrik", "Jinny",
	"Kenny", "Klara", "Korrin", "Kip",
	"Lettie", "Lorcan", "Lump", "Lupe",
	"Moll", "Mabel", "Mott", "Murk", "Marnie",
	"Nell", "Nim", "Nesbit", "Norrie",
	"Olga", "Otto", "Orrin", "Ormond",
	"Pim", "Prue", "Podge", "Pell",
	"Quentin", "Quilla",
	"Rook", "Rosamund", "Rudd", "Rennick",
	"Saul", "Sorrel", "Sable", "Snell",
	"Tobin", "Trudy", "Thaddeus", "Tansy", "Tibor",
	"Ulla", "Urk", "Ursel", "Ulric",
	"Vince", "Vonda", "Vane",
	"Wendell", "Wren", "Wardle", "Wynn",
	"Yanna", "Yeb",
	"Zebb", "Zinnia", "Zuri",
	# Real ones from the 1000s (Faith and Ann's idea, 2027-01-01: the list "already almost reads like that … so it
	# would be funny to see names form that time period in there also"). Most are in Domesday Book, 1086 (its modern
	# spellings; the women's names are few there, so some are of ladies of the same century). Left out: names a book
	# has made its own (Uhtred, Godric), and long ones a token has no room for.
	"Aelfric", "Algar", "Alnoth", "Alstan", "Alwin", "Aelfgifu",
	"Berner", "Blohin", "Bretel", "Burgred",
	"Cola", "Cynesi",
	"Doda",
	"Edeva", "Edith", "Edmer", "Ednoth", "Edwy", "Emma", "Erneis", "Estrid",
	"Frawin", "Fulchard",
	"Godgifu", "Godwin", "Grim", "Gunnar", "Gunnhild", "Gunnora", "Gytha",
	"Hamelin", "Hawise", "Humphrey",
	"Iolf", "Iovin",
	"Judhail", "Judith",
	"Kenred", "Ketel",
	"Leofgeat", "Leofgifu", "Leofnoth", "Leofric",
	"Matilda", "Merken",
	"Nigel",
	"Ordwulf", "Osbern", "Oswulf",
	"Rabel", "Ralph", "Roland",
	"Saewulf", "Sibert", "Sihtric", "Siward",
	"Thurstan", "Tola",
	"Wace", "Waddell", "Wallo", "Wulfnoth", "Wulfric", "Wulfsi",
]

static var _given := RegEx.create_from_string("^(.*\\S)\\s+\\(([^()]+)\\)$")

# "Kenny (Bandit)" → "Kenny"; any other name as it is.
static func short(name: String) -> String:
	var m := _given.search(name.strip_edges())
	return m.get_string(1) if m != null else name.strip_edges()

# What it is: "Bandit" from "Kenny (Bandit)", else its stat block's name ("Goblin 3" with a goblin's
# picture → "Goblin"); "" for a token with neither.
static func kind_of(tk: Dictionary) -> String:
	var m := _given.search(str(tk.get("name", "")).strip_edges())
	if m != null:
		return m.get_string(2)
	var art := str(tk.get("art", ""))
	if art == "":
		return ""
	var n := str(Monsters.of(tk).get("name", ""))
	return n if n != "" else art.replace("-", " ").capitalize()

# A name for a new kind_name on a map whose tokens are named `taken` (every token's, players' too):
# one nobody there has, its first letter one no monster there starts with when there's such a name
# left; at random (rng for the tests). "" when every name is taken (the caller numbers it instead).
static func pick(taken: Array, kind_name: String, rng: RandomNumberGenerator = null) -> String:
	if kind_name == "":
		return ""
	var used := {}
	var letters := {}
	for x in taken:
		var s := short(str(x)).to_lower()
		used[s] = true
		if _given.search(str(x).strip_edges()) != null:
			letters[s.substr(0, 1)] = true
	var free := NAMES.filter(func(n): return not used.has(str(n).to_lower()))
	if free.is_empty():
		return ""
	var fresh := free.filter(func(n): return not letters.has(str(n).substr(0, 1).to_lower()))
	var from: Array = fresh if fresh.size() else free
	var i := rng.randi_range(0, from.size() - 1) if rng != null else randi_range(0, from.size() - 1)
	return "%s (%s)" % [from[i], kind_name]
