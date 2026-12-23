# Who leads the test party (core/play_test.gd), and how the whole party plays under her: the user,
# 2026-12-22: "you could add in 'party leader' and each girl could be a potential leader, and that leadership
# would change the whole party's tactics. the healer would want more cautious exploring and game play, while
# the fighter would be all LEEROY JENKINS". Numbers and words only: core/brain.gd chooses by them.
#   heal    a friend at this share of her hit points or less gets a heal
#   hold    a doorway held: "never", "outnumbered" (more of them than us) or "always" (two of them or more)
#   mark    who everybody goes for first: "near", "weak" (the fewest hit points left) or "strong" (the highest CR)
#   ball    Fireball on this many or more
#   rest    between fights, a short rest when anyone's under this share (and long: a long one)
extends RefCounted

const STYLES := {
	"dorothy": {"word": "Charge!", "does": "Straight in, the strongest foe first. No doorway is held, and nobody rests until they must.",
		"heal": 0.25, "hold": "never", "mark": "strong", "ball": 2, "rest": 0.3, "long": 0.0},
	"rose": {"word": "Careful", "does": "Heals early, holds a doorway when there is one, the nearest foe first. Rests often.",
		"heal": 0.6, "hold": "always", "mark": "near", "ball": 3, "rest": 0.7, "long": 0.4},
	"blanche": {"word": "Quick kills", "does": "The weakest foe first, one at a time. Holds a doorway when they're outnumbered.",
		"heal": 0.4, "hold": "outnumbered", "mark": "weak", "ball": 3, "rest": 0.5, "long": 0.25},
	"sophia": {"word": "Clever", "does": "Holds a doorway when they're outnumbered, so the foes bunch up for Fireball. The strongest first.",
		"heal": 0.4, "hold": "outnumbered", "mark": "strong", "ball": 3, "rest": 0.5, "long": 0.34},
}
const FIRST := "rose"

static func of(leader: String) -> Dictionary:
	return STYLES.get(leader, STYLES[FIRST])

# Whether they hold a doorway, by numbers: foes and us still up.
static func holds(st: Dictionary, foes: int, us: int) -> bool:
	match str(st.hold):
		"always": return foes >= 2
		"outnumbered": return foes > us
	return false
