@tool
extends EditorPlugin
## Only the Windows export needs the small worker. Keep it out of the
## working tree, Mac builds, and all source and editor sessions.
var exporter: EditorExportPlugin

func _enter_tree() -> void:
	exporter = WindowsMain.new()
	add_export_plugin(exporter)

func _exit_tree() -> void:
	remove_export_plugin(exporter)
	exporter = null

class WindowsMain extends EditorExportPlugin:
	func _get_name() -> String:
		return "ApexWindowsMain"

	func _error(message: String) -> void:
		get_export_platform().add_message(EditorExportPlatform.EXPORT_MESSAGE_ERROR,"Windows main",message)
		push_error(message)

	func _export_begin(features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		if "windows" not in features: return
		var repo := ProjectSettings.globalize_path("res://").path_join("../..").simplify_path()
		if not _bundle(repo,"./cmd/dualsense","dualsense"):return
		add_file("res://windows-main/LICENSE-Go.txt",FileAccess.get_file_as_bytes("res://addons/windows_main/LICENSE-Go.txt"),false)
		if "moterrain_local" in features:return
		var output := []
		if OS.execute("git",["-C",repo,"rev-parse","HEAD"],output,true) != 0 or output.is_empty():
			_error("Cannot determine the game revision from Git.")
			return
		var revision := str(output[0]).strip_edges()
		if revision.length()!=40 or not revision.is_valid_hex_number(false):
			_error("Invalid source revision.")
			return
		if not _bundle(repo,".","worker"):return
		add_file("res://windows-main/LICENSE-Godot.txt",FileAccess.get_file_as_bytes(repo.path_join("tools/godot-release/Godot-LICENSE.txt")),false)
		add_file("res://windows-main/revision.txt",revision.to_utf8_buffer(),false)
		print("APEX Windows main export ",revision)

	func _bundle(repo:String,source:String,label:String)->bool:
		var build := repo.path_join("tools/windows-update")
		var binary := OS.get_cache_dir().path_join("apex-export-%d.exe" % OS.get_process_id())
		var output:=[]
		var saved := {}
		var environment := {"GOOS":"windows","GOARCH":"amd64","CGO_ENABLED":"0"}
		for key in environment:
			if OS.has_environment(key): saved[key] = OS.get_environment(key)
			OS.set_environment(key,environment[key])
		var result := OS.execute("go",["-C",build,"build","-trimpath","-buildvcs=false","-ldflags=-s -w -H=windowsgui","-o",binary,source],output,true)
		for key in environment:
			if saved.has(key): OS.set_environment(key,saved[key])
			else: OS.unset_environment(key)
		if result!=0:
			_error("Windows export requires Go 1.22+ on PATH. "+str(output))
			return false
		var bytes := FileAccess.get_file_as_bytes(binary)
		DirAccess.remove_absolute(binary)
		if bytes.size()<100000 or bytes[0]!=77 or bytes[1]!=90:
			_error("Invalid Windows binary for "+label)
			return false
		add_file("res://windows-main/"+label+".bin",bytes,false)
		return true
