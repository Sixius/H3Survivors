extends SceneTree
## Joins Godot's exported pack with extra files (such as assets/imported, which
## .gdignore keeps out of exports) and appends the result to the game .exe, the
## way an embedded pack sits. Each extra is a file or folder and its res:// path.
## Run by tools/build/build_beta.sh from an empty helper project:
##   godot --headless --path <helper> -s repack_beta.gd -- <game.exe> <game.pck> <out.exe> [<source> <res://target>]...

const PACK_MAGIC := 0x43504447 # "GDPC"
const CHUNK := 1 << 20


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or args.size() % 2 == 0:
		_fail("expected: <game.exe> <game.pck> <out.exe> [<source> <res://target>]...")
		return
	var exe: String = args[0]
	var game_pck: String = args[1]
	var out_exe: String = args[2]
	if not ProjectSettings.load_resource_pack(game_pck):
		_fail("could not open " + game_pck)
		return

	var full_pck := out_exe.get_base_dir().path_join("full.pck")
	var packer := PCKPacker.new()
	if packer.pck_start(full_pck) != OK:
		_fail("could not create " + full_pck)
		return
	var from_game := _add_packed(packer, "res://")
	var extras := 0
	for i in range(3, args.size(), 2):
		if DirAccess.dir_exists_absolute(args[i]):
			extras += _add_dir(packer, args[i], args[i + 1])
		else:
			packer.add_file(args[i + 1], args[i])
			extras += 1
	if packer.flush() != OK:
		_fail("could not write " + full_pck)
		return
	print("packed %d game files and %d extra files" % [from_game, extras])

	var out := FileAccess.open(out_exe, FileAccess.WRITE)
	_copy_into(out, exe)
	var pck_size := _copy_into(out, full_pck)
	out.store_64(pck_size)
	out.store_32(PACK_MAGIC)
	out.close()
	DirAccess.remove_absolute(full_pck)
	quit()


## Files of the loaded pack. Files that exist on disk belong to the helper project.
func _add_packed(packer: PCKPacker, dir: String) -> int:
	var count := 0
	var access := DirAccess.open(dir)
	access.include_hidden = true
	for file in access.get_files():
		var path := dir.path_join(file)
		if FileAccess.file_exists(ProjectSettings.globalize_path(path)):
			continue
		packer.add_file(path, path)
		count += 1
	for sub in access.get_directories():
		count += _add_packed(packer, dir.path_join(sub))
	return count


# Packs a folder's files under target, all the way down; returns how many.
func _add_dir(packer: PCKPacker, source: String, target: String) -> int:
	var count := 0
	for file in DirAccess.get_files_at(source):
		if file != ".gdignore":
			packer.add_file(target.path_join(file), source.path_join(file))
			count += 1
	for sub in DirAccess.get_directories_at(source):
		if sub == "__pycache__":
			continue
		count += _add_dir(packer, source.path_join(sub), target.path_join(sub))
	return count


## Appends a whole file to out, returning its size.
func _copy_into(out: FileAccess, path: String) -> int:
	var source := FileAccess.open(path, FileAccess.READ)
	var size := source.get_length()
	while source.get_position() < size:
		out.store_buffer(source.get_buffer(CHUNK))
	return size


# Prints why and quits with 1.
func _fail(message: String) -> void:
	printerr("repack: " + message)
	quit(1)
