# The rogue's card for 2024's Cunning Strike (core/cunning.gd has the rules; the user's pick A, 2026-12-25:
# mockups/shots/app/srd-4-6-options-cunning-strike.jpg): Sneak Attack's dice, counting down as effects are tapped,
# what the picked ones do, and the button that rolls what's left. ui/sheet.gd _sneak_pick puts it up.
extends RefCounted

const K := preload("res://ui/kit.gd")
const Cunning := preload("res://core/cunning.gd")
const AfterUi := preload("res://ui/after_hit.gd")

# title: "Rapier hits". right: what gives it Sneak Attack, small beside it. at: {n (its d6), crit, opts
# (core/cunning.gd options), most, iff (what the app can't tell, "": it's sure)}. done(the options picked), or
# done(null) for no Sneak Attack (offered only with iff).
static func card(t: Dictionary, title: String, right: String, at: Dictionary, done: Callable) -> Control:
	var v := K.VB(10)
	v.name = "Cunning"
	_fill(t, v, title, right, at, [], done)
	return v

static func _fill(t: Dictionary, v: Control, title: String, right: String, at: Dictionary, picks: Array, done: Callable) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	var n := int(at.n)
	var crit: bool = at.get("crit", false) == true
	var most := int(at.most)
	var opts: Array = at.opts
	var spent := Cunning.cost(picks)
	var all := Cunning.dice(n, crit)
	var left := Cunning.dice(n - spent, crit)
	var head := K.HB(10, [K.expand(K.L(title, t.fh, 20, t.accent, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))])
	if right != "":
		var r := K.L(right, t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_RIGHT, {"wrap": true})
		r.custom_minimum_size.x = 120 * K.S
		head.add_child(K.center_v(r))
	v.add_child(head)
	var row := K.HB(6, [K.L("Sneak Attack:", t.fb, 17, t.text)])
	if picks.size():
		var was := K.L(all, t.fb, 17, t.text2)
		var bar := ColorRect.new()
		bar.color = t.text2
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
		bar.offset_top = 0
		bar.offset_bottom = maxf(1.0, 1.5 * K.S)
		was.add_child(bar)
		row.add_child(was)
	var now := K.L(left if left != "" else "no dice", t.fn, 17, t.text)
	now.name = "Dice"
	row.add_child(now)
	v.add_child(row)
	var priced := most > 1 or opts.any(func(o): return int(o.cost) > 1)
	var ask := "Give up 1d6 for one of these"
	if priced:
		ask = "%s · the number is how many d6 it costs" % ("Up to two" if most > 1 else "One of these")
	v.add_child(K.L((ask + (", twice that on this critical hit" if crit else "")).to_upper(), t.fb, 11, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var flow := AfterUi._flow()
	var why := []
	for o in opts:
		var on := picks.any(func(x): return is_same(x, o))
		# What it would be with: one more, or in place of the oldest.
		var next: Array = picks.filter(func(x): return not is_same(x, o)) if on else (picks + [o]).slice(-most)
		var can: bool = str(o.no) == "" and Cunning.cost(next) <= n
		if str(o.no) != "":
			why.append(str(o.no))
		var b := AfterUi._pill(t, "%s · %d" % [o.t, o.cost] if priced else str(o.t), t.accent, on, (func(): _fill(t, v, title, right, at, next, done)) if can or on else func(): pass)
		b.name = "Do_" + str(o.p)
		if not can and not on:
			b.modulate.a = 0.4
		flow.add_child(b)
	v.add_child(flow)
	var said := K.L("\n".join(picks.map(func(o): return Cunning.does(o))) if picks.size() else "Tap one to add it, or roll them all.", t.fb, 13, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true})
	said.name = "Said"
	v.add_child(said)
	if why.size():
		v.add_child(K.L(" ".join(why), t.fb, 12, t.text2, HORIZONTAL_ALIGNMENT_LEFT, {"wrap": true}))
	var foot := AfterUi._flow()
	if picks.size():
		var go := AfterUi._pill(t, "Roll " + left if left != "" else "No dice, just that", t.accent, true, func(): done.call(picks))
		go.name = "Roll"
		foot.add_child(go)
	var whole := AfterUi._pill(t, "All " + all if picks.size() else "Roll " + all, t.accent if picks.is_empty() else t.text, picks.is_empty(), func(): done.call([]))
	whole.name = "All"
	foot.add_child(whole)
	if str(at.get("iff", "")) != "":
		var no := AfterUi._pill(t, "No Sneak Attack", t.text, false, func(): done.call(null))
		no.name = "None"
		foot.add_child(no)
	v.add_child(foot)
