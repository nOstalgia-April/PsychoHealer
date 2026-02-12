extends Control

const TerrainSpawnPlanParserScript = preload("res://domain/run/terrain_spawn_plan_parser.gd")
const EnemyDataRepoScript = preload("res://domain/data/enemy_data_repo.gd")
const UnitCardScene = preload("res://features/battle/board/unit_card/unit_card.tscn")

@export_group("Template Source")
@export var template_dir_path: String = "res://Data/levels/floor_1"
@export var browser_title: String = "Floor Template Browser"

@export_group("Rule Pool")
@export var monster_enemy_key: String = "小怪"
@export_range(0, 20, 1) var monster_count_min: int = 2
@export_range(0, 20, 1) var monster_count_max: int = 2
@export_range(0, 20, 1) var chest_count_min: int = 1
@export_range(0, 20, 1) var chest_count_max: int = 1
@export var chest_type_pool: Array[String] = ["Upgrade", "Grow", "Extent"]
@export var obstacle_key: String = "石头"
@export_range(0, 20, 1) var obstacle_count_min: int = 0
@export_range(0, 20, 1) var obstacle_count_max: int = 2

@export_group("Render")
@export var cell_size: Vector2 = Vector2(120.0, 150.0)
@export var grid_h_separation: int = 8
@export var grid_v_separation: int = 8
@export var disabled_modulate: Color = Color(0.45, 0.45, 0.45, 0.9)

var _enemy_repo = null
var _template_paths: Array[String] = []
var _round_entries: Array[Dictionary] = []
var _current_index: int = 0

@onready var prev_button: Button = %PrevButton
@onready var next_button: Button = %NextButton
@onready var title_label: Label = %TitleLabel
@onready var template_path_label: Label = %TemplatePathLabel
@onready var index_label: Label = %IndexLabel
@onready var rule_summary_label: Label = %RuleSummaryLabel
@onready var warning_label: Label = %WarningLabel
@onready var grid: GridContainer = %Grid
@onready var legend_label: Label = %LegendLabel


func _ready() -> void:
	_resolve_ui_refs()
	_enemy_repo = EnemyDataRepoScript.new()
	_configure_ui()
	_bind_events()
	_scan_template_paths()
	_generate_round_entries()
	_show_current_entry()


func _resolve_ui_refs() -> void:
	prev_button = (
		_resolve_cached_node(prev_button, "%PrevButton", "RootMargin/Root/TopBar/PrevButton")
		as Button
	)
	next_button = (
		_resolve_cached_node(next_button, "%NextButton", "RootMargin/Root/TopBar/NextButton")
		as Button
	)
	title_label = (
		_resolve_cached_node(title_label, "%TitleLabel", "RootMargin/Root/TopBar/TitleLabel")
		as Label
	)
	template_path_label = (
		_resolve_cached_node(
			template_path_label, "%TemplatePathLabel", "RootMargin/Root/InfoBar/TemplatePathLabel"
		)
		as Label
	)
	index_label = (
		_resolve_cached_node(index_label, "%IndexLabel", "RootMargin/Root/InfoBar/IndexLabel")
		as Label
	)
	rule_summary_label = (
		_resolve_cached_node(
			rule_summary_label, "%RuleSummaryLabel", "RootMargin/Root/InfoBar/RuleSummaryLabel"
		)
		as Label
	)
	warning_label = (
		_resolve_cached_node(warning_label, "%WarningLabel", "RootMargin/Root/WarningLabel")
		as Label
	)
	grid = (
		_resolve_cached_node(grid, "%Grid", "RootMargin/Root/BoardHost/BoardPanel/Grid")
		as GridContainer
	)
	legend_label = (
		_resolve_cached_node(legend_label, "%LegendLabel", "RootMargin/Root/LegendLabel") as Label
	)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node := get_node_or_null(unique_path)
	if node != null:
		return node
	return get_node_or_null(fallback_path)


func _configure_ui() -> void:
	if grid != null:
		grid.add_theme_constant_override("h_separation", grid_h_separation)
		grid.add_theme_constant_override("v_separation", grid_v_separation)
	if title_label != null:
		var title := browser_title.strip_edges()
		title_label.text = title if title != "" else "Floor Template Browser"
	if legend_label != null:
		legend_label.text = (
			"Legend: Monster=%s | Obstacle=%s(1111) | Chest=Text | Disabled=Gray"
			% [monster_enemy_key, obstacle_key]
		)


func _bind_events() -> void:
	if prev_button != null and !prev_button.pressed.is_connected(_on_prev_pressed):
		prev_button.pressed.connect(_on_prev_pressed)
	if next_button != null and !next_button.pressed.is_connected(_on_next_pressed):
		next_button.pressed.connect(_on_next_pressed)


func _scan_template_paths() -> void:
	_template_paths.clear()
	var dir := DirAccess.open(template_dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	while true:
		var file_name := dir.get_next()
		if file_name == "":
			break
		if dir.current_is_dir():
			continue
		if !file_name.to_lower().ends_with(".json"):
			continue
		_template_paths.append("%s/%s" % [template_dir_path.trim_suffix("/"), file_name])
	dir.list_dir_end()
	_template_paths.sort()


func _generate_round_entries() -> void:
	_round_entries.clear()
	for template_path in _template_paths:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var resolved_rule := _build_resolved_rule(rng)
		var plan := TerrainSpawnPlanParserScript.build_plan_from_file(
			template_path, resolved_rule, rng
		)
		(
			_round_entries
			. append(
				{
					"template_path": template_path,
					"resolved_rule": resolved_rule,
					"plan": plan,
				}
			)
		)
	_current_index = 0


func _build_resolved_rule(rng: RandomNumberGenerator) -> Dictionary:
	var chest_pool: Array[String] = []
	for chest_key in chest_type_pool:
		var key := str(chest_key).strip_edges()
		if key != "":
			chest_pool.append(key)
	if chest_pool.is_empty():
		chest_pool.append("Upgrade")
	var selected_chest_key := chest_pool[rng.randi_range(0, chest_pool.size() - 1)]
	return {
		"monster_targets":
		[
			{
				"enemy_key": monster_enemy_key,
				"count": _random_count(rng, monster_count_min, monster_count_max),
			}
		],
		"chest_targets":
		[
			{
				"chest_key": selected_chest_key,
				"count": _random_count(rng, chest_count_min, chest_count_max),
			}
		],
		"obstacle_targets":
		[
			{
				"obstacle_key": obstacle_key,
				"count": _random_count(rng, obstacle_count_min, obstacle_count_max),
			}
		],
	}


func _random_count(rng: RandomNumberGenerator, min_count: int, max_count: int) -> int:
	var low: int = mini(min_count, max_count)
	var high: int = maxi(min_count, max_count)
	return rng.randi_range(low, high)


func _show_current_entry() -> void:
	if _round_entries.is_empty():
		_render_empty_state("No template files found in: %s" % template_dir_path)
		return
	_current_index = wrapi(_current_index, 0, _round_entries.size())
	var entry: Dictionary = _round_entries[_current_index]
	var template_path := str(entry.get("template_path", ""))
	var resolved_rule: Dictionary = entry.get("resolved_rule", {})
	var plan: Dictionary = entry.get("plan", {})
	_update_header(template_path, resolved_rule, plan)
	_render_plan(plan)


func _update_header(template_path: String, resolved_rule: Dictionary, plan: Dictionary) -> void:
	if template_path_label != null:
		template_path_label.text = "Template: %s" % template_path.get_file()
	if index_label != null:
		index_label.text = "%d / %d" % [_current_index + 1, _round_entries.size()]
	if rule_summary_label != null:
		rule_summary_label.text = _build_rule_summary(resolved_rule, plan)
	var warning_lines: Array[String] = []
	var warnings: Array = plan.get("warnings", [])
	for warning in warnings:
		warning_lines.append(str(warning))
	if warning_label != null:
		warning_label.visible = !warning_lines.is_empty()
		warning_label.text = "\n".join(warning_lines)


func _build_rule_summary(resolved_rule: Dictionary, plan: Dictionary) -> String:
	var monster_count := _read_rule_count(resolved_rule, "monster_targets")
	var chest_count := _read_rule_count(resolved_rule, "chest_targets")
	var obstacle_count := _read_rule_count(resolved_rule, "obstacle_targets")
	var overflow_summary := _build_overflow_summary(plan.get("overflow", {}))
	return (
		"Rule M:%d C:%d O:%d | %s" % [monster_count, chest_count, obstacle_count, overflow_summary]
	)


func _read_rule_count(rule: Dictionary, key: String) -> int:
	var rows: Array = rule.get(key, [])
	if rows.is_empty():
		return 0
	var first_row: Dictionary = rows[0] as Dictionary
	return int(first_row.get("count", 0))


func _build_overflow_summary(overflow: Dictionary) -> String:
	var m := _overflow_total(overflow.get("monster", []))
	var c := _overflow_total(overflow.get("chest", []))
	var o := _overflow_total(overflow.get("obstacle", []))
	return "Overflow M:%d C:%d O:%d" % [m, c, o]


func _overflow_total(rows_variant: Variant) -> int:
	if !(rows_variant is Array):
		return 0
	var total := 0
	for row_variant in rows_variant as Array:
		var row := row_variant as Dictionary
		total += int(row.get("overflow", 0))
	return total


func _render_plan(plan: Dictionary) -> void:
	_clear_grid()
	if grid == null:
		_render_empty_state("Grid node is missing in template_room_browser.tscn")
		return
	if !bool(plan.get("ok", false)):
		_render_empty_state("Parse failed: %s" % str(plan.get("error", "unknown_error")))
		return
	var width: int = maxi(1, int(plan.get("width", 0)))
	var height: int = maxi(1, int(plan.get("height", 0)))
	grid.columns = width
	var disabled_set := _build_position_set(plan.get("disabled_cells", []))
	var monster_map := _build_spawn_map(plan.get("monster_spawns", []), "enemy_key")
	var chest_map := _build_spawn_map(plan.get("chest_spawns", []), "chest_key")
	var obstacle_map := _build_spawn_map(plan.get("obstacle_spawns", []), "obstacle_key")

	for y in range(height):
		for x in range(width):
			var pos := Vector2i(x, y)
			var cell := _create_cell_container()
			grid.add_child(cell)
			var key := _pos_key(pos)
			if disabled_set.has(key):
				cell.modulate = disabled_modulate
				_add_center_text(cell, "X")
				continue
			if monster_map.has(key):
				_add_unit_card(cell, str(monster_map[key]), false)
				continue
			if chest_map.has(key):
				_add_center_text(cell, "Chest\n%s" % str(chest_map[key]))
				continue
			if obstacle_map.has(key):
				_add_obstacle_card(cell)
				continue
			_add_center_text(cell, ".")


func _render_empty_state(message: String) -> void:
	_clear_grid()
	if template_path_label != null:
		template_path_label.text = "Template: -"
	if index_label != null:
		index_label.text = "0 / 0"
	if rule_summary_label != null:
		rule_summary_label.text = "Rule: -"
	if warning_label != null:
		warning_label.visible = true
		warning_label.text = message


func _create_cell_container() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = cell_size
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return panel


func _add_center_text(cell: Control, text: String) -> void:
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cell.add_child(label)


func _add_unit_card(cell: Control, enemy_key: String, force_ones: bool) -> void:
	var unit := UnitCardScene.instantiate() as UnitCard
	if unit == null:
		_add_center_text(cell, enemy_key)
		return
	unit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit.set_process_input(false)
	unit.set_process_unhandled_input(false)
	var enemy_data := _enemy_repo.get_enemy(enemy_key) as EnemyData
	if enemy_data != null:
		unit.apply_enemy_data(enemy_data, true)
		if force_ones:
			var display_name := (
				enemy_data.display_name if enemy_data.display_name != "" else enemy_key
			)
			unit.set_card_data(display_name, 1, 1, 1, 1, true)
	else:
		unit.set_card_data(enemy_key, 1, 1, 1, 1, true)
	unit.set_anchors_preset(Control.PRESET_TOP_LEFT)
	cell.add_child(unit)
	call_deferred("_fit_unit_into_cell", unit, cell)


func _add_obstacle_card(cell: Control) -> void:
	var obstacle_enemy_key := str(obstacle_key).strip_edges()
	if obstacle_enemy_key == "":
		obstacle_enemy_key = "石头"
	_add_unit_card(cell, obstacle_enemy_key, true)


func _fit_unit_into_cell(unit: UnitCard, cell: Control) -> void:
	if unit == null or cell == null:
		return
	var base_size := Vector2(140.0, 180.0)
	var inner_size := cell.size - Vector2(8.0, 8.0)
	if inner_size.x <= 0.0 or inner_size.y <= 0.0:
		inner_size = cell.custom_minimum_size - Vector2(8.0, 8.0)
	var scale_factor: float = minf(inner_size.x / base_size.x, inner_size.y / base_size.y)
	scale_factor = clampf(scale_factor, 0.2, 1.0)
	unit.size = base_size
	unit.scale = Vector2.ONE * scale_factor
	unit.position = (cell.size - base_size * scale_factor) * 0.5


func _build_position_set(raw_positions: Array) -> Dictionary:
	var result: Dictionary = {}
	for raw_pos in raw_positions:
		var pos := _to_vec2i(raw_pos)
		result[_pos_key(pos)] = true
	return result


func _build_spawn_map(rows: Array, key_field: String) -> Dictionary:
	var result: Dictionary = {}
	for row_variant in rows:
		var row := row_variant as Dictionary
		if row == null:
			continue
		var pos := _to_vec2i(row.get("pos", Vector2i(-1, -1)))
		result[_pos_key(pos)] = str(row.get(key_field, ""))
	return result


func _to_vec2i(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value as Vector2i
	if value is Vector2:
		return Vector2i(int((value as Vector2).x), int((value as Vector2).y))
	if value is Dictionary:
		var dict := value as Dictionary
		return Vector2i(int(dict.get("x", -1)), int(dict.get("y", -1)))
	return Vector2i(-1, -1)


func _pos_key(pos: Vector2i) -> String:
	return "%d:%d" % [pos.x, pos.y]


func _clear_grid() -> void:
	if grid == null:
		return
	for child in grid.get_children():
		child.queue_free()


func _on_prev_pressed() -> void:
	if _round_entries.is_empty():
		return
	_current_index = wrapi(_current_index - 1, 0, _round_entries.size())
	_show_current_entry()


func _on_next_pressed() -> void:
	if _round_entries.is_empty():
		return
	_current_index = wrapi(_current_index + 1, 0, _round_entries.size())
	_show_current_entry()
