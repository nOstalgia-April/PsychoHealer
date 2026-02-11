extends RefCounted
class_name KeywordRepo

const KEYWORD_DEFS_PATH := "res://Data/keywords/keyword_defs.json"

static var _loaded: bool = false
static var _defs: Array[Dictionary] = []


static func get_defs() -> Array[Dictionary]:
	_ensure_loaded()
	return _defs.duplicate(true)


static func extract_from_text(text: String) -> Array[Dictionary]:
	_ensure_loaded()
	var source: String = str(text)
	var results: Array[Dictionary] = []
	var seen: Dictionary = {}
	for entry in _defs:
		var name: String = str(entry.get("name", "")).strip_edges()
		if name == "":
			continue
		if source.find(name) < 0:
			continue
		if seen.has(name):
			continue
		seen[name] = true
		results.append(entry.duplicate(true))
	return results


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_defs.clear()
	var file: FileAccess = FileAccess.open(KEYWORD_DEFS_PATH, FileAccess.READ)
	if file == null:
		return
	var json_text: String = file.get_as_text()
	var parsed: Variant = JSON.parse_string(json_text)
	if !(parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var raw_keywords: Variant = data.get("keywords", [])
	if !(raw_keywords is Array):
		return
	var keyword_array: Array = raw_keywords
	for item in keyword_array:
		if !(item is Dictionary):
			continue
		var kw: Dictionary = item
		var name: String = str(kw.get("name", "")).strip_edges()
		if name == "":
			continue
		var desc: String = str(kw.get("description", ""))
		_defs.append(
			{
				"name": name,
				"description": desc,
			}
		)
