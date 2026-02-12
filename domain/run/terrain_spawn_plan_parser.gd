class_name TerrainSpawnPlanParser
extends RefCounted

const EnemyTypeEnumScript = preload("res://Data/enemies/enemy_type_enum.gd")
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")
const ObstacleTypeEnumScript = preload("res://Data/obstacles/obstacle_type_enum.gd")
const PRIORITY_ORDER := ["monster", "chest", "obstacle"]


static func build_plan_from_file(
	template_path: String, resolved_rule: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	var template := parse_template_file(template_path)
	if !bool(template.get("ok", false)):
		return template
	var plan := resolve_spawn_plan(template, resolved_rule, rng)
	var merged_warnings: Array[String] = []
	merged_warnings.append_array(template.get("warnings", []))
	merged_warnings.append_array(plan.get("warnings", []))
	plan["warnings"] = merged_warnings
	return plan


static func parse_template_file(template_path: String) -> Dictionary:
	var read_result := _read_json_dictionary(template_path)
	if !bool(read_result.get("ok", false)):
		return read_result
	var raw: Dictionary = read_result.get("data", {}) as Dictionary
	return _normalize_template(raw as Dictionary, template_path)


static func resolve_spawn_plan(
	template: Dictionary, resolved_rule: Dictionary, rng: RandomNumberGenerator
) -> Dictionary:
	if !bool(template.get("ok", false)):
		return _error_result(
			"template_not_ready",
			["Template must be parsed successfully before resolving spawn plan."]
		)

	var warnings: Array[String] = []
	var local_rng: RandomNumberGenerator = rng
	if local_rng == null:
		local_rng = RandomNumberGenerator.new()
		local_rng.randomize()
		warnings.append("resolve_spawn_plan: rng is null, fallback randomize() is used.")

	var result := {
		"ok": true,
		"error": "",
		"warnings": warnings,
		"template_path": str(template.get("template_path", "")),
		"width": int(template.get("width", 0)),
		"height": int(template.get("height", 0)),
		"terrain_complexity_weight": int(template.get("terrain_complexity_weight", 0)),
		"priority_order": PRIORITY_ORDER.duplicate(),
		"disabled_cells": (template.get("disabled_cells", []) as Array).duplicate(),
		"monster_spawns": [],
		"chest_spawns": [],
		"obstacle_spawns": [],
		"overflow":
		{
			"monster": [],
			"chest": [],
			"obstacle": [],
		},
	}

	var monster_candidates: Array[Vector2i] = _extract_positions(template, "monster_candidates")
	var chest_candidates: Array[Vector2i] = _extract_positions(template, "chest_candidates")
	var obstacle_candidates: Array[Vector2i] = _extract_positions(template, "obstacle_candidates")
	var occupied: Dictionary = {}

	var monster_targets := _as_target_array(
		resolved_rule.get("monster_targets", []), "monster", warnings
	)
	var chest_targets := _as_target_array(resolved_rule.get("chest_targets", []), "chest", warnings)
	var obstacle_targets := _as_target_array(
		resolved_rule.get("obstacle_targets", []), "obstacle", warnings
	)

	result["monster_spawns"] = _assign_monsters(
		monster_targets,
		monster_candidates,
		occupied,
		local_rng,
		warnings,
		result["overflow"]["monster"]
	)
	result["chest_spawns"] = _assign_chests(
		chest_targets, chest_candidates, occupied, local_rng, warnings, result["overflow"]["chest"]
	)
	result["obstacle_spawns"] = _assign_obstacles(
		obstacle_targets,
		obstacle_candidates,
		occupied,
		local_rng,
		warnings,
		result["overflow"]["obstacle"]
	)
	return result


static func _read_json_dictionary(template_path: String) -> Dictionary:
	var path := str(template_path).strip_edges()
	if path == "":
		return _error_result("template_path_empty")
	if !FileAccess.file_exists(path):
		return _error_result("template_not_found")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _error_result("template_open_failed")
	var raw_text := file.get_as_text()
	var parsed: Variant = JSON.parse_string(raw_text)
	if !(parsed is Dictionary):
		return _error_result("template_json_invalid")
	return {"ok": true, "error": "", "warnings": [], "data": parsed}


static func _normalize_template(raw: Dictionary, template_path: String) -> Dictionary:
	var warnings: Array[String] = []
	var width := int(raw.get("width", 0))
	var height := int(raw.get("height", 0))
	if width <= 0 or height <= 0:
		return _error_result("template_invalid_size")
	var raw_cells_variant: Variant = raw.get("cells", [])
	if !(raw_cells_variant is Array):
		return _error_result("template_cells_invalid")

	var disabled_cells: Array[Vector2i] = []
	var monster_candidates: Array[Vector2i] = []
	var chest_candidates: Array[Vector2i] = []
	var obstacle_candidates: Array[Vector2i] = []
	var raw_cells: Array = raw_cells_variant as Array
	for i in range(raw_cells.size()):
		var cell := raw_cells[i] as Dictionary
		if cell == null:
			warnings.append("template_cells[%d] ignored: not a dictionary" % i)
			continue
		var pos := Vector2i(int(cell.get("x", -1)), int(cell.get("y", -1)))
		if pos.x < 0 or pos.y < 0 or pos.x >= width or pos.y >= height:
			warnings.append("template_cells[%d] ignored: invalid position" % i)
			continue
		var enabled := bool(cell.get("enabled", true))
		if !enabled:
			disabled_cells.append(pos)
			continue
		if bool(cell.get("hasMonster", false)):
			monster_candidates.append(pos)
		if bool(cell.get("hasReward", false)):
			chest_candidates.append(pos)
		if bool(cell.get("hasObstacle", false)):
			obstacle_candidates.append(pos)

	return {
		"ok": true,
		"error": "",
		"warnings": warnings,
		"template_path": template_path,
		"width": width,
		"height": height,
		"terrain_complexity_weight": int(raw.get("terrainComplexityWeight", 0)),
		"disabled_cells": _sort_positions(_unique_positions(disabled_cells)),
		"monster_candidates": _sort_positions(_unique_positions(monster_candidates)),
		"chest_candidates": _sort_positions(_unique_positions(chest_candidates)),
		"obstacle_candidates": _sort_positions(_unique_positions(obstacle_candidates)),
	}


static func _assign_monsters(
	targets: Array[Dictionary],
	candidates: Array[Vector2i],
	occupied: Dictionary,
	rng: RandomNumberGenerator,
	warnings: Array[String],
	overflow_rows: Array
) -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	for i in range(targets.size()):
		var info := _resolve_enemy_target(targets[i], i, warnings)
		if !bool(info.get("valid", false)):
			continue
		var requested := int(info.get("count", 0))
		var picked := _pick_available_positions(candidates, occupied, requested, rng)
		for pos in picked:
			occupied[pos] = true
			(
				spawns
				. append(
					{
						"pos": pos,
						"enemy_type": int(info.get("type_id", -1)),
						"enemy_key": str(info.get("key", "")),
					}
				)
			)
		(
			overflow_rows
			. append(
				{
					"type_id": int(info.get("type_id", -1)),
					"key": str(info.get("key", "")),
					"requested": requested,
					"spawned": picked.size(),
					"overflow": maxi(0, requested - picked.size()),
				}
			)
		)
	return spawns


static func _assign_chests(
	targets: Array[Dictionary],
	candidates: Array[Vector2i],
	occupied: Dictionary,
	rng: RandomNumberGenerator,
	warnings: Array[String],
	overflow_rows: Array
) -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	for i in range(targets.size()):
		var info := _resolve_chest_target(targets[i], i, warnings)
		if !bool(info.get("valid", false)):
			continue
		var requested := int(info.get("count", 0))
		var picked := _pick_available_positions(candidates, occupied, requested, rng)
		for pos in picked:
			occupied[pos] = true
			(
				spawns
				. append(
					{
						"pos": pos,
						"chest_type": int(info.get("type_id", -1)),
						"chest_key": str(info.get("key", "")),
					}
				)
			)
		(
			overflow_rows
			. append(
				{
					"type_id": int(info.get("type_id", -1)),
					"key": str(info.get("key", "")),
					"requested": requested,
					"spawned": picked.size(),
					"overflow": maxi(0, requested - picked.size()),
				}
			)
		)
	return spawns


static func _assign_obstacles(
	targets: Array[Dictionary],
	candidates: Array[Vector2i],
	occupied: Dictionary,
	rng: RandomNumberGenerator,
	warnings: Array[String],
	overflow_rows: Array
) -> Array[Dictionary]:
	var spawns: Array[Dictionary] = []
	for i in range(targets.size()):
		var info := _resolve_obstacle_target(targets[i], i, warnings)
		if !bool(info.get("valid", false)):
			continue
		var requested := int(info.get("count", 0))
		var picked := _pick_available_positions(candidates, occupied, requested, rng)
		for pos in picked:
			occupied[pos] = true
			(
				spawns
				. append(
					{
						"pos": pos,
						"obstacle_type": int(info.get("type_id", -1)),
						"obstacle_key": str(info.get("key", "")),
					}
				)
			)
		(
			overflow_rows
			. append(
				{
					"type_id": int(info.get("type_id", -1)),
					"key": str(info.get("key", "")),
					"requested": requested,
					"spawned": picked.size(),
					"overflow": maxi(0, requested - picked.size()),
				}
			)
		)
	return spawns


static func _pick_available_positions(
	candidates: Array[Vector2i], occupied: Dictionary, count: int, rng: RandomNumberGenerator
) -> Array[Vector2i]:
	var available: Array[Vector2i] = []
	for pos in candidates:
		if !occupied.has(pos):
			available.append(pos)
	available = _sort_positions(available)
	var picked: Array[Vector2i] = []
	var needed := maxi(0, count)
	while needed > 0 and !available.is_empty():
		var pick_index := rng.randi_range(0, available.size() - 1)
		var pos := available[pick_index]
		picked.append(pos)
		available.remove_at(pick_index)
		needed -= 1
	return picked


static func _resolve_enemy_target(target: Dictionary, index: int, warnings) -> Dictionary:
	var count := maxi(0, int(target.get("count", 0)))
	var type_id := int(target.get("enemy_type", -1))
	var key := str(target.get("enemy_key", "")).strip_edges()
	if type_id < 0 and key != "":
		type_id = EnemyTypeEnumScript.from_key(key)
	if !EnemyTypeEnumScript.is_valid(type_id):
		warnings.append("monster_targets[%d] ignored: invalid enemy type" % index)
		return {"valid": false}
	if key == "":
		key = EnemyTypeEnumScript.to_key(type_id)
	return {"valid": true, "count": count, "type_id": type_id, "key": key}


static func _resolve_chest_target(target: Dictionary, index: int, warnings) -> Dictionary:
	var count := maxi(0, int(target.get("count", 0)))
	var type_id := int(target.get("chest_type", -1))
	var key := str(target.get("chest_key", "")).strip_edges()
	if type_id < 0 and key != "":
		type_id = ChestTypeEnumScript.from_key(key)
	if !ChestTypeEnumScript.is_valid(type_id):
		warnings.append("chest_targets[%d] ignored: invalid chest type" % index)
		return {"valid": false}
	if key == "":
		key = ChestTypeEnumScript.to_key(type_id)
	return {"valid": true, "count": count, "type_id": type_id, "key": key}


static func _resolve_obstacle_target(
	target: Dictionary, index: int, warnings: Array[String]
) -> Dictionary:
	var count := maxi(0, int(target.get("count", 0)))
	var type_id := int(target.get("obstacle_type", -1))
	var key := str(target.get("obstacle_key", "")).strip_edges()
	if type_id < 0 and key != "":
		type_id = ObstacleTypeEnumScript.from_key(key)
	if !ObstacleTypeEnumScript.is_valid(type_id):
		warnings.append("obstacle_targets[%d] ignored: invalid obstacle type" % index)
		return {"valid": false}
	if key == "":
		key = ObstacleTypeEnumScript.to_key(type_id)
	return {"valid": true, "count": count, "type_id": type_id, "key": key}


static func _as_target_array(
	raw_value: Variant, name: String, warnings: Array[String]
) -> Array[Dictionary]:
	if !(raw_value is Array):
		warnings.append("%s ignored: must be Array[Dictionary]" % name)
		return []
	var raw_array: Array = raw_value as Array
	var output: Array[Dictionary] = []
	for i in range(raw_array.size()):
		var row := raw_array[i] as Dictionary
		if row == null:
			warnings.append("%s[%d] ignored: not a dictionary" % [name, i])
			continue
		output.append(row)
	return output


static func _extract_positions(source: Dictionary, key: String) -> Array[Vector2i]:
	var raw: Variant = source.get(key, [])
	if !(raw is Array):
		return []
	var out: Array[Vector2i] = []
	for entry in raw as Array:
		if entry is Vector2i:
			out.append(entry)
	return out


static func _unique_positions(input: Array[Vector2i]) -> Array[Vector2i]:
	var seen: Dictionary = {}
	var output: Array[Vector2i] = []
	for pos in input:
		if seen.has(pos):
			continue
		seen[pos] = true
		output.append(pos)
	return output


static func _sort_positions(input: Array[Vector2i]) -> Array[Vector2i]:
	var output := input.duplicate()
	output.sort_custom(Callable(TerrainSpawnPlanParser, "_compare_pos"))
	return output


static func _compare_pos(a: Vector2i, b: Vector2i) -> bool:
	if a.y == b.y:
		return a.x < b.x
	return a.y < b.y


static func _error_result(code: String, warnings: Array[String] = []) -> Dictionary:
	return {
		"ok": false,
		"error": code,
		"warnings": warnings,
	}
