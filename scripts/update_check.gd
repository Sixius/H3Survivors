class_name UpdateCheck
extends Node
## The only place the game goes online: to check, once a session when the player has said
## yes (Settings.check_updates) or when they press Options' Check Now, it asks data/updates.json's version_url, GitHub's
## latest release of the game, and tells whether a newer version is out.
## Nothing is downloaded unless the player asks: then start_download() fetches the
## release's .exe (download, read from its assets) and checks its size and
## SHA-256 before handing it on. The answer is GitHub's release
## ({"tag_name": "beta-0.5.16", "html_url": "<the release page>"}) or a plain
## version.json ({"version": "0.5.16", "url": "<the page to open>"}).
## The playtest (GameFolder.playtest) asks playtest_url instead, GitHub's list of
## releases, and looks only at those tagged PLAYTEST_TAG: it never tells of a
## stable version, nor the stable game of a playtest. Only with no newer playtest
## does it look at the stable releases there: one that ends this playtest
## (PlaytestHandover.ends) is told by playtest_over, with its build in download.

const PATH := "res://data/updates.json"
## How a playtest release's tag begins: playtest-0.6.0.14.
const PLAYTEST_TAG := "playtest-"

## A newer version is out; url is the page the answer names ("" when none).
signal found(version: String, url: String)
## The check ended without a newer version; why is "" when this one is the newest.
signal nothing_found(why: String)
## The release's .exe is downloaded whole and checked, at file.
signal downloaded(file: String)
## The download stopped or came out wrong; nothing is left of it.
signal download_failed(why: String)
## In the playtest, with no newer playtest out: a stable version that ends this
## playtest is out (its build, if any, in download); url is its page ("" when none).
signal playtest_over(version: String, url: String)

## Set once a session's check has started, so the main menu asks only once.
static var checked_this_session := false

## The newer release's .exe, set before found: {"name", "url", "size", "sha256"};
## {} when the release offers none the game can take (download_of).
var download := {}

var _request: HTTPRequest
var _fetch: HTTPRequest
## The download's file while it comes in and is checked; "" when none.
var _file := ""
var _hash_thread: Thread
## How long the download may bring nothing before it is given up, in seconds.
var stall_sec := float(JsonFile.cached_field(PATH, "download_stall_sec"))
var _bytes_come := 0
var _still_for := 0.0


## The address asked for the latest version (data/updates.json: version_url, or
## playtest_url in the playtest); "" for none.
static func version_url() -> String:
	var value: Variant = JsonFile.cached_field(PATH, "playtest_url" if GameFolder.playtest else "version_url")
	return value.strip_edges() if value is String else ""


## Whether there is an address to check at all; without one nothing is asked or
## checked.
static func can_check() -> bool:
	return version_url().begins_with("https://")


## The answer's newer version as [version, url], or [] when it isn't newer
## than `than` or isn't a release or a version.json. A release's tag may carry
## words before the number (beta-0.5.16). In the playtest the answer is a list of
## releases, and the newest playtest among them counts.
static func newer_in(body: String, than: String) -> Array:
	var data := newer_release(body, than)
	if data.is_empty():
		return []
	# A release's "url" is its API address; the page to open is its html_url.
	var url: Variant = data.get("html_url", data.get("url", ""))
	return [_version_of(data.get("version", data.get("tag_name"))),
			url if url is String and url.begins_with("https://") else ""]


## The answer's release (or version.json) when it is newer than `than`, else {}.
static func newer_release(body: String, than: String) -> Dictionary:
	# JSON.new().parse, unlike parse_string, says nothing in the log about a bad page.
	var json := JSON.new()
	if json.parse(body) != OK:
		return {}
	var data: Variant = _newest_playtest(json.data) if GameFolder.playtest else json.data
	if not data is Dictionary:
		return {}
	var version := _version_of(data.get("version", data.get("tag_name")))
	if version == "" or not GameFolder.version_newer(version, than):
		return {}
	return data


## The release's own build to download, as {"name", "url", "size", "sha256"}, or
## {} when it has none: the asset named as tools/build/build_beta.sh names this
## kind of build (or the kind playtest_build says) for the release's version
## (GameUpdates.build_name), on GitHub, with its size and SHA-256 digest.
static func download_of(release: Dictionary, playtest_build: bool = GameFolder.playtest) -> Dictionary:
	var version := _version_of(release.get("tag_name"))
	var assets: Variant = release.get("assets")
	if version == "" or not assets is Array:
		return {}
	for asset: Variant in assets:
		if not asset is Dictionary or asset.get("name") != GameUpdates.build_name(version, playtest_build):
			continue
		var url: Variant = asset.get("browser_download_url")
		var size: Variant = asset.get("size")
		var digest: Variant = asset.get("digest")
		if not url is String or not url.begins_with("https://github.com/") \
				or not (size is float or size is int) or int(size) <= 0 \
				or not digest is String or not digest.begins_with("sha256:"):
			return {}
		var sha256: String = digest.trim_prefix("sha256:").to_lower()
		if sha256.length() != 64 or not sha256.is_valid_hex_number():
			return {}
		return {"name": asset["name"], "url": url, "size": int(size), "sha256": sha256}
	return {}


# The release with the highest version among those tagged PLAYTEST_TAG, or {}.
static func _newest_playtest(releases: Variant) -> Dictionary:
	var newest := {}
	var newest_version := ""
	if not releases is Array:
		return newest
	for release: Variant in releases:
		if not release is Dictionary or release.get("draft", false) == true \
				or not str(release.get("tag_name", "")).begins_with(PLAYTEST_TAG):
			continue
		var version := _version_of(release["tag_name"])
		if version != "" and (newest_version == "" or GameFolder.version_newer(version, newest_version)):
			newest = release
			newest_version = version
	return newest


## In a list of releases (playtest_url's answer), the newest stable one (no
## draft, no pre-release, not tagged PLAYTEST_TAG) that ends the playtest of
## playtest_version (PlaytestHandover.ends), or {}.
static func stable_after(body: String, playtest_version: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(body) != OK or not json.data is Array:
		return {}
	var newest := {}
	var newest_version := ""
	for release: Variant in json.data:
		if not release is Dictionary or release.get("draft", false) == true or release.get("prerelease", false) == true \
				or str(release.get("tag_name", "")).begins_with(PLAYTEST_TAG):
			continue
		var version := _version_of(release.get("tag_name"))
		if PlaytestHandover.ends(version, playtest_version) \
				and (newest_version == "" or GameFolder.version_newer(version, newest_version)):
			newest = release
			newest_version = version
	return newest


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
		nothing_found.emit("no address in data/updates.json")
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
	var text := body.get_string_from_utf8()
	var newer := newer_in(text, GameUpdates.this_version())
	if newer.is_empty() and GameFolder.playtest:
		var stable := stable_after(text, GameUpdates.this_version())
		if not stable.is_empty():
			download = download_of(stable, false)
			var page: Variant = stable.get("html_url", "")
			playtest_over.emit(_version_of(stable.get("tag_name")),
					page if page is String and page.begins_with("https://") else "")
			return
	if newer.is_empty():
		nothing_found.emit("")
	else:
		download = download_of(newer_release(text, GameUpdates.this_version()))
		found.emit(newer[0], newer[1])


## Downloads download's .exe into file (under a .part name until it is whole
## and checked); downloaded or download_failed follows. Returns "" or why it
## could not start. The node must be in the tree.
func start_download(file: String) -> String:
	if download.is_empty():
		return "the release has no build to download"
	if is_downloading():
		return "already downloading"
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	_file = file
	DirAccess.remove_absolute(_part())
	_fetch = HTTPRequest.new()
	_fetch.timeout = float(JsonFile.cached_field(PATH, "download_timeout_sec"))
	_fetch.download_file = _part()
	# Not on a thread: cancelling waits for the thread, which waits for the next
	# bytes, so on a dead connection the game would hang. A chunk is read each
	# frame, so it is a large one (64 KB at 60 FPS would take half a minute).
	_fetch.download_chunk_size = 1 << 20
	_bytes_come = 0
	_still_for = 0.0
	_fetch.request_completed.connect(_on_downloaded)
	add_child(_fetch)
	if _fetch.request(download["url"]) != OK:
		_stop_fetch()
		_file = ""
		return "the download could not start"
	return ""


## True from start_download() until downloaded or download_failed.
func is_downloading() -> bool:
	return not _file.is_empty()


## How much of the download has come, 0.0 to 1.0.
func download_progress() -> float:
	if _fetch == null or download.is_empty():
		return 1.0 if is_downloading() else 0.0
	return clampf(float(_fetch.get_downloaded_bytes()) / float(download["size"]), 0.0, 1.0)


## Stops the download and removes what came of it; no signal follows.
func cancel_download() -> void:
	if not is_downloading():
		return
	_stop_fetch()
	if _hash_thread != null:
		_hash_thread.wait_to_finish()
		_hash_thread = null
	DirAccess.remove_absolute(_part())
	_file = ""


# The download's name until it has proved whole.
func _part() -> String:
	return _file + ".part"


# Drops the connection, if there is one. What came so far stays on the disk.
func _stop_fetch() -> void:
	if _fetch != null:
		_fetch.cancel_request()
		_fetch.queue_free()
		_fetch = null


# The download ended: its size first, then its SHA-256 on a thread (a build is
# over 100 MB), seen to in _process.
func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_stop_fetch()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("no download (result %d, HTTP %d)" % [result, code])
		return
	var file := FileAccess.open(_part(), FileAccess.READ)
	var size := file.get_length() if file != null else -1
	file = null
	if size != int(download["size"]):
		_fail("the download came out the wrong size")
		return
	_hash_thread = Thread.new()
	_hash_thread.start(GameUpdates.file_sha256.bind(_part()))


func _process(delta: float) -> void:
	if _fetch != null:
		_watch_for_stall(delta)
	if _hash_thread == null or _hash_thread.is_alive():
		return
	var sha256: String = _hash_thread.wait_to_finish()
	_hash_thread = null
	if sha256 != download["sha256"]:
		_fail("the download came out different from the release")
		return
	if FileAccess.file_exists(_file):
		DirAccess.remove_absolute(_file)
	if DirAccess.rename_absolute(_part(), _file) != OK:
		_fail("the download could not be kept")
		return
	var file := _file
	_file = ""
	downloaded.emit(file)


# A connection that went silent (the network gone) never ends by itself.
func _watch_for_stall(delta: float) -> void:
	var come := _fetch.get_downloaded_bytes()
	_still_for = _still_for + delta if come == _bytes_come else 0.0
	_bytes_come = come
	if _still_for > stall_sec:
		_stop_fetch()
		_fail("the connection was lost")


# Removes what came of the download and says why it failed.
func _fail(why: String) -> void:
	DirAccess.remove_absolute(_part())
	_file = ""
	download_failed.emit(why)


# Leaving mid-download: the thread is waited for and the part removed.
func _exit_tree() -> void:
	cancel_download()
