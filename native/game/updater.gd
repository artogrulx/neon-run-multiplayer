extends Node
# Updates like Chrome: looks for a newer game in the background, downloads it, and it is used on the next start.

signal ready_to_restart(version: String)

const SERVER := "https://neon-run-multiplayer.onrender.com"
const DIR := "user://update/"
const Boot = preload("res://boot.gd")

var current := "0"
var server := SERVER
var status := "Up to date"
var _http: HTTPRequest
var _busy := false

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_http = HTTPRequest.new()
	add_child(_http)
	var timer := Timer.new()
	timer.wait_time = 1200
	timer.autostart = true
	timer.timeout.connect(check)
	add_child(timer)

func _fetch(url: String, file := "") -> PackedByteArray:
	_http.download_file = file
	_http.timeout = 240 if file else 90  # a sleeping server can take a minute to wake
	if _http.request(url) != OK:
		return PackedByteArray()
	var result: Array = await _http.request_completed
	if result[0] != HTTPRequest.RESULT_SUCCESS or result[1] != 200:
		return PackedByteArray()
	return PackedByteArray([1]) if file else result[3]

func check() -> void:
	if _busy:
		return
	_busy = true
	await _check()
	_busy = false

func _check() -> void:
	var body := await _fetch(server + "/native/version.json")
	var info = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	if not info is Dictionary or not info.has("version"):
		status = "Could not check for updates"
		return
	var version := str(info.version)
	var have: String = Boot.read_json(DIR + "version.json").get("version", current)
	var bad := FileAccess.get_file_as_string(DIR + "bad.txt") if FileAccess.file_exists(DIR + "bad.txt") else ""
	if not Boot.newer(version, have if Boot.newer(have, current) else current) or version == bad:
		status = "Up to date"
		if Boot.newer(have, current):
			ready_to_restart.emit(have)
		return
	status = "Downloading update %s…" % version
	var tmp := DIR + "game.pck.tmp"
	if (await _fetch(server + "/native/game.pck", tmp)).is_empty() or FileAccess.get_sha256(tmp) != str(info.sha256):
		status = "The update did not download; trying again later"
		DirAccess.remove_absolute(tmp)
		return
	DirAccess.rename_absolute(tmp, DIR + "game.pck")
	FileAccess.open(DIR + "version.json", FileAccess.WRITE).store_string(JSON.stringify({"version": version, "sha256": str(info.sha256)}))
	status = "Update %s ready" % version
	ready_to_restart.emit(version)
