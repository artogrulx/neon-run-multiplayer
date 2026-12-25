extends SceneTree
# Writes the licence notices of the engine the game is built with (they must travel with it).
func _init() -> void:
	var text := "City Run 3D is made with Godot Engine (godotengine.org).\n\n" + Engine.get_license_text() + "\n\n----- Third-party parts inside the engine -----\n"
	for part in Engine.get_copyright_info():
		text += "\n" + str(part.name) + "\n"
		for p in part.parts:
			text += "  (c) " + "; ".join(p.copyright) + "  [" + str(p.license) + "]\n"
	var licenses: Dictionary = Engine.get_license_info()
	for key in licenses:
		text += "\n\n----- " + str(key) + " -----\n" + str(licenses[key])
	var out := OS.get_cmdline_user_args()[0]
	FileAccess.open(out, FileAccess.WRITE).store_string(text.replace("\r", "").replace("\n", "\r\n"))
	quit()
