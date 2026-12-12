# The checks' test character (MUST_KNOW.md, section 9). The owner's is a D&D Beyond download kept
# out of the repo (../samples/: book text outside the free rules, and account details), so anyone
# else uses a character of their own (the user, 2026-12-12: "the person could just import a char of
# theirs from DND beyond and use that as the test char"):
#   CC_SAMPLE=<file> tests/all.sh
# The file is either the app's own (import the character in the app, then take <id>.dndv.json from
# its characters folder) or D&D Beyond's JSON download. With someone else's character, the checks of
# the owner's character's own features and numbers (Healing Light, Fey Step, the PDF answer key) are
# skipped by tests/all.sh; the rest run with it.
extends RefCounted

const DEFAULT := "../samples/ddb-100000001.json"

# The file to use: CC_SAMPLE when it's set, else the check's own default.
static func file(default := DEFAULT) -> String:
	var p := OS.get_environment("CC_SAMPLE")
	return p if p != "" else default

# The character in our format, from either kind of file ({} when it can't be read). A D&D Beyond
# file goes through the importer, as the app's link import does.
static func read(path: String) -> Dictionary:
	var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (raw is Dictionary):
		push_error("Can't read the test character: %s (set CC_SAMPLE, see tests/test_char.gd)" % path)
		return {}
	if str(raw.get("format", "")) == "dndv-character":
		return raw
	return load("res://core/import_ddb.gd").convert(raw)

# file() read.
static func load_char(default := DEFAULT) -> Dictionary:
	return read(file(default))
