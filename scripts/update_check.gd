class_name UpdateCheck
extends Node
## The only place the game goes online: once a session, when the player has said
## yes (Settings.check_updates), it asks data/updates.json's version_url, GitHub's
## latest release of the game, and tells whether a newer version is out.
## It only tells: nothing is downloaded. The answer is GitHub's release
## ({"tag_name": "beta-0.5.16", "html_url": "<the release page>"}) or a plain
## version.json ({"version": "0.5.16", "url": "<the page to open>"}).

const PATH := "res://data/updates.json"

## A newer version is out; url is the page the answer names ("" when none).
signal found(version: String, url: String)
## The check ended without a newer version; why is "" when this one is the newest.
signal nothing_found(why: String)

## Set once a session's check has started, so the main menu asks only once.
static var checked_this_session := false

var _request: HTTPRequest


## The address asked for the latest version (data/updates.json); "" for none.
static func version_url() -> String:
	var value: Variant = JsonFile.cached_field(PATH, "version_url")
	return value.strip_edges() if value is String else ""


## Whether there is an address to check at all; without one nothing is asked or checked.
static func can_check() -> bool:
	return version_url().begins_with("https://")


## The answer's newer version as [version, url], or [] when it isn't newer
## than `than` or isn't a release or a version.json. A release's tag may carry
## words before the number (beta-0.5.16).
static func newer_in(body: String, than: String) -> Array:
	# JSON.new().parse, unlike parse_string, says nothing in the log about a bad page.
	var json := JSON.new()
	if json.parse(body) != OK:
		return []
	var data: Variant = json.data
	if not data is Dictionary:
		return []
	var version := _version_of(data.get("version", data.get("tag_name")))
	if version == "" or not GameFolder.version_newer(version, than):
		return []
	# A release's "url" is its API address; the page to open is its html_url.
	var url: Variant = data.get("html_url", data.get("url", ""))
	return [version, url if url is String and url.begins_with("https://") else ""]


# "0.5.16" from "0.5.16", "beta-0.5.16" or "v0.5.16"; "" when it holds no version.
static func _version_of(value: Variant) -> String:
	if not value is String:
		return ""
	var text: String = value.strip_edges()
	var start := 0
	while start < text.length() and not text[start].is_valid_int():
		start += 1
	var version := text.substr(start)
	if version == "":
		return ""
	for part in version.split("."):
		if not part.is_valid_int():
			return ""
	return version


## Starts the check; found or nothing_found follows. The node must be in the tree.
func start() -> void:
	checked_this_session = true
	if not can_check():
		nothing_found.emit("no version_url in data/updates.json")
		return
	_request = HTTPRequest.new()
	_request.timeout = float(JsonFile.cached_field(PATH, "timeout_sec"))
	_request.request_completed.connect(_on_completed)
	add_child(_request)
	# GitHub asks for this Accept header; Godot sends its own User-Agent, which GitHub requires.
	if _request.request(version_url(), ["Accept: application/vnd.github+json"]) != OK:
		# No answer will come to free it in _on_completed.
		_request.queue_free()
		nothing_found.emit("the request could not start")


# The answer came (or the request failed): the request node goes, and the
# check says what it found.
func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_request.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		nothing_found.emit("no answer (result %d, HTTP %d)" % [result, code])
		return
	var newer := newer_in(body.get_string_from_utf8(), GameUpdates.this_version())
	if newer.is_empty():
		nothing_found.emit("")
	else:
		found.emit(newer[0], newer[1])
