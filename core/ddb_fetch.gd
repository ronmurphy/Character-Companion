# Fetch a public D&D Beyond character by link or id, and convert it to our format.
# D&D Beyond's character-service endpoint is unofficial: used only for the user's own
# public character, by the user's action. Never logs in, never writes back.
extends Node

const ImportDDB := preload("res://core/import_ddb.gd")
const API := "https://character-service.dndbeyond.com/character/v5/character/%s"

# ok: the converted character (our format) or {}. error: a message for the player, or "".
signal finished(character: Dictionary, error: String)

var _http: HTTPRequest

# The character id from a pasted link or a bare number; "" when there's none.
# Accepts e.g. https://www.dndbeyond.com/characters/100000001/builder/whats-next,
# …/profile/<name>/characters/100000001, the API URL itself, or "100000001".
static func parse_id(text: String) -> String:
	var t := text.strip_edges()
	if t.is_valid_int() and not t.begins_with("-"):
		return t
	var re := RegEx.create_from_string("/characters?/(\\d+)")
	var m := re.search(t)
	return m.get_string(1) if m != null else ""

func fetch(link_or_id: String) -> void:
	var id := parse_id(link_or_id)
	if id == "":
		finished.emit({}, "That doesn't look like a D&D Beyond character link. Paste the link of the character sheet, e.g. dndbeyond.com/characters/123456789.")
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = 30.0
		_http.body_size_limit = 32 * 1024 * 1024
		add_child(_http)
		_http.request_completed.connect(_on_done)
	var err := _http.request(API % id, ["Accept: application/json", "User-Agent: CharacterCompanion/0.1"])
	if err != OK:
		finished.emit({}, "Couldn't start the download (error %d)." % err)

func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		finished.emit({}, "Couldn't reach D&D Beyond. Check the internet connection and try again.")
		return
	var obj = JSON.parse_string(body.get_string_from_utf8())
	if code == 403 or code == 404 or (obj is Dictionary and obj.get("success") == false):
		finished.emit({}, "D&D Beyond didn't share this character. Make sure its privacy is set to Public (character sheet → Manage → Character Privacy).")
		return
	if code != 200 or not ImportDDB.is_ddb(obj):
		finished.emit({}, "D&D Beyond answered, but not with a character (HTTP %d). Their format may have changed." % code)
		return
	finished.emit(ImportDDB.convert(obj), "")
