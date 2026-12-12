# Where names go over a crowd of tokens: each where it meets no other name and covers as few other
# tokens as it can, else beside its token or further out, with a thin line back to it (moved). Made
# for the upright phone's map (ui/map_still.gd: names above); the map sideways puts the monsters'
# names under them (ui/map_view.gd _draw_names; the user's pick B, 2026-12-12).
#   var spots := NameTags.place([[middle, radius, width], …], height, below, other_faces)
#   # → [[Rect2, moved], …] in the same order: place the most important first
extends RefCounted

const K := preload("res://ui/kit.gd")

# items: [token's middle, its radius, the name's width]; th: a name's height; below: under the token
# first (else above); others: tokens without a name of their own (Rect2), not to be covered either.
static func place(items: Array, th: float, below := false, others: Array = []) -> Array:
	var faces := others.duplicate()
	for it in items:
		faces.append(Rect2(it[0] - Vector2(it[1], it[1]), Vector2(it[1], it[1]) * 2.0))
	var gap := 3 * K.S
	var placed := []
	var out := []
	for it in items:
		var at: Vector2 = it[0]
		var r: float = it[1]
		var tw: float = it[2]
		var up := Rect2(at + Vector2(-tw / 2.0, -r - th - gap), Vector2(tw, th))
		var down := Rect2(at + Vector2(-tw / 2.0, r + gap), Vector2(tw, th))
		var first := down if below else up
		var tries := [first, up if below else down,
			Rect2(at + Vector2(-r - 4 * K.S - tw, -th / 2.0), first.size), Rect2(at + Vector2(r + 4 * K.S, -th / 2.0), first.size)]
		var step := (th + gap) * (1.0 if below else -1.0)
		for k in range(1, 4):
			tries.append(Rect2(first.position + Vector2(0, step * k), first.size))
		var best := first
		var least := INF
		for c in tries:
			var hit := 0.0
			for o in placed:
				hit += (o as Rect2).grow(2 * K.S).intersection(c).get_area()
			for o in faces:
				if not (o as Rect2).has_point(at):
					hit += (o as Rect2).intersection(c).get_area() * 0.8
			if hit < least - 0.5:
				least = hit
				best = c
			if hit <= 0.0:
				break
		placed.append(best)
		out.append([best, best != first])
	return out

# The thin line from a moved name to its token's edge.
static func line_ends(box: Rect2, at: Vector2, r: float) -> Array:
	var to := at + (box.get_center() - at).normalized() * r
	return [Vector2(clampf(to.x, box.position.x, box.end.x), clampf(to.y, box.position.y, box.end.y)), to]
