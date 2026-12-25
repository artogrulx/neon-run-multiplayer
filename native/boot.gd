extends Node
# Starts the game. If a newer downloaded update exists, it is loaded over the installed files first.
# This file must not preload anything from res://game, or updates could not replace it.

const DIR := "user://update/"

static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}

static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

# The Steam build leaves updating to Steam.
static func steam() -> bool:
	return OS.has_feature("steam") or OS.has_environment("SteamAppId")

func _ready() -> void:
	var built := read_json("res://version.json")
	var update := read_json(DIR + "version.json")
	var version: String = built.get("version", "0")
	if not steam() and update.has("version") and newer(update.version, version):
		# "starting" holds the version and how many starts have not got going yet
		var mark := FileAccess.get_file_as_string(DIR + "starting").split(" ") if FileAccess.file_exists(DIR + "starting") else PackedStringArray()
		var tries := int(mark[1]) if mark.size() > 1 and mark[0] == str(update.version) else 0
		if tries >= 2:
			# two starts with this update never got going: throw it away and remember that
			FileAccess.open(DIR + "bad.txt", FileAccess.WRITE).store_string(update.version)
			for f in ["starting", "version.json", "game.pck"]:
				DirAccess.remove_absolute(DIR + f)
		elif FileAccess.get_sha256(DIR + "game.pck") == update.sha256:
			FileAccess.open(DIR + "starting", FileAccess.WRITE).store_string("%s %d" % [update.version, tries + 1])
			if ProjectSettings.load_resource_pack(DIR + "game.pck"):
				version = update.version
	print("City Run 3D ", version)
	var main: Node = load("res://game/main.gd").new()
	main.version = version
	get_tree().root.add_child.call_deferred(main)
	queue_free()
