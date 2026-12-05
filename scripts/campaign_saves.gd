extends RefCounted

const SLOT_COUNT := 5
const VERSION := 1
var directory := "user://"

func path(slot: int) -> String:
	return directory.path_join("campaign_%d.sav" % slot)

func occupied(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))

func read_slot(slot: int) -> Dictionary:
	if slot < 1 or slot > SLOT_COUNT or not occupied(slot): return {}
	var file := FileAccess.open(path(slot), FileAccess.READ)
	if file == null: return {}
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != VERSION: return {}
	for field in ["appearance", "world", "markets", "squads", "levels", "experience"]:
		if not data.get(field) is Dictionary: return {}
	if not data.get("name") is String or not data.get("age") is int or not data.get("soldiers") is Array: return {}
	if not data.get("next_id") is int or not data.world.get("position") is Vector2: return {}
	return data

func write_slot(slot: int, snapshot: Dictionary) -> Error:
	if slot < 1 or slot > SLOT_COUNT: return ERR_INVALID_PARAMETER
	snapshot.version = VERSION
	var dest := path(slot)
	var file := FileAccess.open(dest + ".tmp", FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	var written := file.store_var(snapshot, false)
	file.flush()
	var error := file.get_error()
	file.close()
	if not written or error != OK: return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(dest + ".tmp", dest)
