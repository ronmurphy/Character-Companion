# The in-app PDF reader (core/pdf_text.gd) against pdftotext -bbox, on D&D Beyond PDFs: the same
# words on each page, each within half a point of pdftotext's box, and the same character from
# both (core/import_pdf.gd). Also says how long the reading took.
#   godot --headless --path app -s res://tests/pdf_text_check.gd -- ../samples [MORE.pdf ...] [-v]
# With a folder: its two sample PDFs; any .pdf named is read too. Needs pdftotext; without it (or
# the PDFs) it says so and passes.
extends SceneTree

const PdfText := preload("res://core/pdf_text.gd")
const ImportPDF := preload("res://core/import_pdf.gd")
const Roster := preload("res://ui/roster.gd")

var fails := 0
var verbose := false

func eq(what: String, cond: bool, got = "") -> void:
	if cond:
		print("ok   ", what)
	else:
		fails += 1
		print("FAIL ", what, "  ", got)

# A sample PDF in the folder by its D&D Beyond number (the file is "<D&D Beyond name>_<number>.pdf";
# the name isn't written here).
func _sample(dir: String, id: String) -> String:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with("_%s.pdf" % id):
			return dir.path_join(f)
	return dir.path_join("missing_%s.pdf" % id)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	verbose = "-v" in args
	var files := []
	for a in args:
		if a == "-v":
			continue
		if a.ends_with(".pdf"):
			files.append(a)
		else:
			for n in ["100000001", "100000002", "100000003"]:
				if FileAccess.file_exists(_sample(a, n)):
					files.append(_sample(a, n))
	var probe := []
	if files.is_empty() or OS.execute("pdftotext", ["-v"], probe, true) == -1:
		print("skipped: no pdftotext or no PDFs\n0 failed")
		quit(0)
		return
	for path in files:
		_one(path)
	# Not a PDF, or not one the app can use: a plain answer, no crash.
	eq("a picture isn't a PDF", PdfText.read(FileAccess.get_file_as_bytes("res://icon.svg")).error == "That file isn't a PDF.")
	var cut := FileAccess.get_file_as_bytes(files[0])
	eq("a PDF cut short says so", PdfText.read(cut.slice(0, cut.size() / 2)).error.begins_with("This PDF looks cut short"))
	print("%d failed" % fails)
	quit(1 if fails else 0)

func _one(path: String) -> void:
	var name: String = path.get_file()
	var out := []
	OS.execute("pdftotext", ["-bbox", path, "-"], out, true)
	var want := ImportPDF.pages_from_bbox("".join(out))
	var t0 := Time.get_ticks_msec()
	var res := PdfText.read(FileAccess.get_file_as_bytes(path))
	var ms := Time.get_ticks_msec() - t0
	print("%s: read in %d ms" % [name, ms])
	eq(name + ": no error", res.error == "", res.error)
	eq(name + ": pages", res.pages.size() == want.size(), [res.pages.size(), want.size()])
	for i in mini(res.pages.size(), want.size()):
		_page(name + " p%d" % (i + 1), res.pages[i], want[i])
	var idm := RegEx.create_from_string("_(\\d{5,})\\.pdf$").search(name)
	var opts := {"id": idm.get_string(1) if idm != null else "", "file": name}
	var a := ImportPDF.convert(want, opts)
	var b := ImportPDF.convert(res.pages, opts)
	if a.error != "" or b.error != "":
		eq(name + ": converts", a.error == b.error, [a.error, b.error])
		return
	var ja := JSON.stringify(_plain(a.character))
	var jb := JSON.stringify(_plain(b.character))
	eq(name + ": the same character as from pdftotext", ja == jb, _first_diff(ja, jb))
	# "Open a file" in the app: the PDF found by its first bytes, its id from the file's name.
	var th := Thread.new()  # as the app does it: beside the screen
	th.start(Roster.read_character_file.bind(path))
	var c: Dictionary = th.wait_to_finish()
	eq(name + ": Open a file gives that character, id " + str(a.character.id), c.error == "" and JSON.stringify(_plain(c.character)) == ja,
		[c.error, c.character.get("id")])

func _plain(ch: Dictionary) -> Dictionary:
	var c := ch.duplicate(true)
	if c.has("meta"):
		c.meta.erase("importedAt")
	return c

func _first_diff(a: String, b: String) -> String:
	var i := 0
	while i < mini(a.length(), b.length()) and a[i] == b[i]:
		i += 1
	return "\n  pdftotext: …%s\n  app:       …%s" % [a.substr(maxi(0, i - 80), 200), b.substr(maxi(0, i - 80), 200)]

# Each pdftotext word matched to one of ours with the same text, nearest first.
func _page(what: String, got: Array, want: Array) -> void:
	var left := got.duplicate()
	var missing := []
	var worst := 0.0
	var worst_w := ""
	for w in want:
		var best := -1
		var bd := INF
		for j in left.size():
			var g: Dictionary = left[j]
			if g.t != w.t:
				continue
			var d := maxf(maxf(absf(g.x - w.x), absf(g.y - w.y)), maxf(absf(g.r - w.r), absf(g.b - w.b)))
			if d < bd:
				bd = d
				best = j
		if best < 0 or bd > 3.0:
			missing.append(w)
			continue
		if bd > worst:
			worst = bd
			worst_w = "%s (%.1f, %.1f)" % [w.t, w.x, w.y]
		left.remove_at(best)
	eq("%s: %d words, all found" % [what, want.size()], missing.is_empty(), _list(missing))
	eq("%s: none extra" % what, left.is_empty(), _list(left))
	eq("%s: each box within 0.5 pt (worst %.3f: %s)" % [what, worst, worst_w], worst <= 0.5)

func _list(ws: Array) -> String:
	var shown := ws.slice(0, 40 if verbose else 12).map(func(w): return "%s@%.1f,%.1f-%.1f,%.1f" % [w.t, w.x, w.y, w.r, w.b])
	return "%d: %s" % [ws.size(), " | ".join(shown)]
