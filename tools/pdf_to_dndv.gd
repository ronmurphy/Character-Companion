# Laptop tool: a D&D Beyond character sheet PDF -> a character file the app opens with "Open a file"
# (for a character whose D&D Beyond page is private, so the link import can't fetch it).
#   godot --headless --path app -s res://tools/pdf_to_dndv.gd -- IN.pdf OUT.dndv.json
# Needs pdftotext (poppler). Prints every number the PDF shows next to the app's own (the ones that
# differ first) and the warnings. The character's id comes from D&D Beyond's number in the file
# name (Name_123456789.pdf -> pdf-123456789), so a newer PDF of the same character replaces it.
extends SceneTree

const ImportPDF := preload("res://core/import_pdf.gd")

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		print("usage: pdf_to_dndv.gd -- IN.pdf OUT.dndv.json")
		quit(2)
		return
	var out := []
	var code := OS.execute("pdftotext", ["-bbox", args[0], "-"], out, true)
	if code != 0 or out.is_empty():
		print("pdftotext failed (%d): %s" % [code, "".join(out).left(300)])
		quit(1)
		return
	var idm := RegEx.create_from_string("_(\\d{5,})\\.pdf$").search(args[0].get_file())
	var res := ImportPDF.convert(ImportPDF.pages_from_bbox("".join(out)), {"id": idm.get_string(1) if idm != null else "", "file": args[0].get_file()})
	if res.error != "":
		print(res.error)
		quit(1)
		return
	var ch: Dictionary = res.character
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(ch, "\t"))
	f.close()
	var cls := ", ".join(ch.classes.map(func(c): return "%s %d%s" % [c.name, c.level, (" (%s)" % c.subclass) if c.subclass != null else ""]))
	print("%s · %s · %s · rules %s · %d features, %d uses, %d items, %d spells" % [ch.identity.name, ch.identity.species, cls,
		ch.meta.rules, ch.features.size(), ch.resources.size(), ch.items.size(), ch.spells.size()])
	var bad := 0
	for row in ImportPDF.compare(ch, res.sheet):
		var same := str(row[1]) == str(row[2])
		bad += 0 if same else 1
		if not same or "-v" in args:
			print("%s %-24s PDF %-22s app %s" % ["  " if same else "!!", row[0], str(row[1]), str(row[2])])
	print("%d numbers differ" % bad)
	for w in ch.meta.warnings:
		print("warning: ", w)
	print("wrote ", args[1])
	quit(0 if bad == 0 else 3)
