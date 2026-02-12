extends Control

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")
const EnemyDataRepoScript = preload("res://domain/data/enemy_data_repo.gd")
const AttackOrMoveResolverScript = preload(
	"res://domain/combat/resolvers/attack_or_move_resolver.gd"
)
const ChestTypeEnumScript = preload("res://Data/chests/chest_type_enum.gd")
const DRAW_VIEW_TITLE := "抽牌堆"
const DRAW_VIEW_SUMMARY := "抽牌堆"
const DISCARD_VIEW_TITLE := "弃牌堆"
const DISCARD_VIEW_SUMMARY := "弃牌堆"

@export var battle_bgm_intro: AudioStream
@export var battle_bgm_loop: AudioStream

var card_repo: CardDataRepo = null
var enemy_repo = null
var end_turn_clicks: int = 0
var turn_index: int = 0
# 当前打开的牌堆视图来源（draw/discard）。
# 它和 DeckReviewHud.current_view_kind 是两层状态：
# 1) 控制器知道“我想显示哪一类牌堆”
# 2) HUD 自身知道“当前面板实际在显示哪一类”
# 两者一致时才触发增量刷新，可避免误刷新到别的视图。
var active_pile_kind: String = ""
var _bgm_token: int = 0
var _is_bootstrapped: bool = false
var _battle_finished: bool = false
var _battle_unlocked_reward_types: Array[int] = []

@onready var board: Board = get_node_or_null("%Board") as Board
@onready var hand_view: HandView = get_node_or_null("%HandView") as HandView
@onready var end_turn_button: Button = get_node_or_null("%EndTurnButton") as Button
@onready var info_label: Label = get_node_or_null("%InfoLabel") as Label
@onready var draw_pile_button: Button = get_node_or_null("%DrawPileButton") as Button
@onready var discard_pile_button: Button = get_node_or_null("%DiscardPileButton") as Button
@onready var deck_review_hud: DeckReviewHud = get_node_or_null("%DeckReviewHud") as DeckReviewHud
@onready var turn_manager: TurnManager = get_node_or_null("%TurnManager") as TurnManager


func _ready() -> void:
	_bootstrap_once()
	if visible:
		start_battle()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and _is_bootstrapped:
		_try_start_battle_bgm()


func start_battle() -> void:
	_bootstrap_once()
	end_turn_clicks = 0
	turn_index = 0
	_battle_finished = false
	_battle_unlocked_reward_types.clear()
	_reset_turn_manager_state()
	_close_pile_view()
	_reset_board()
	if RunManager.floor_data == null:
		RunManager.start_run()
	DeckManager.init_from_build(RunManager.build_cards)
	_refresh_deck_hud()
	if hand_view != null:
		hand_view.clear_cards()
	_spawn_room_enemies(RunManager.get_current_battle_room())
	if _check_enemy_clear_victory():
		return
	_refresh_pile_hud()
	_start_player_turn()
	_try_start_battle_bgm()


func _bootstrap_once() -> void:
	if _is_bootstrapped:
		return
	_resolve_ui_refs()
	_sync_turn_manager_refs()
	card_repo = CardDataRepoScript.new()
	enemy_repo = EnemyDataRepoScript.new()
	_connect_deck_signal()
	_connect_turn_signal()
	_connect_unit_died_signal()
	_bind_ui_sfx()
	_is_bootstrapped = true


func _draw_turn(is_first_turn: bool) -> void:
	var hand_keys: Array = (
		DeckManager.draw_first_turn_hand_with_unit_guarantee()
		if is_first_turn
		else DeckManager.draw_turn_hand(5)
	)
	if hand_view != null:
		hand_view.clear_cards()
		for card_key in hand_keys:
			var data := card_repo.get_card(str(card_key))
			if data == null:
				continue
			var card := hand_view.add_card_by_kind(data.card_kind)
			if card == null:
				push_error(
					(
						"RunBattleController: failed to create card view for key=%s kind=%s"
						% [str(card_key), str(data.card_kind)]
					)
				)
				continue
			_apply_card_data(card, data)
	_update_info_label()


func _apply_card_data(card: Card, data: CardData) -> void:
	card.card_key = data.card_key
	card.card_id = data.index
	card.card_cast_type = data.cast_type
	card.card_effect_script = data.effect_script
	card.card_reveal_trigger_id = data.reveal_trigger_id
	card.set_card_data(data.display_name, data.n, data.e, data.s, data.w)
	card.set_desc_text(data.desc)
	card.set_art(data.card_art, data.card_art_revealed)


func _on_end_turn_button_pressed() -> void:
	if _battle_finished:
		return
	SoundManager.play_sfx("RoundEnd")
	end_turn_clicks += 1
	if _check_turn_limit_victory():
		return
	DeckManager.discard_hand_end_turn()
	if hand_view != null:
		hand_view.clear_cards()
	if turn_manager != null:
		_sync_turn_manager_refs()
		await turn_manager.end_turn()
		return
	if board != null:
		BattleEventBus.emit_signal("turn_ended", turn_index, {})
		await board.resolve_enemy_turn()
	_start_player_turn()


func _start_player_turn() -> void:
	if turn_manager != null:
		turn_manager.start_turn()
	else:
		turn_index += 1
		BattleEventBus.emit_signal("turn_started", turn_index, {})


func _on_turn_started(next_turn_index: int, _context: Dictionary) -> void:
	turn_index = next_turn_index
	_draw_turn(turn_index <= 1)


func _reset_turn_manager_state() -> void:
	if turn_manager == null:
		return
	turn_manager.turn_index = 0
	turn_manager.energy_cap = 0
	turn_manager.energy = 0
	turn_manager.reveals_left = 0


func _connect_turn_signal() -> void:
	var cb := Callable(self, "_on_turn_started")
	if !BattleEventBus.turn_started.is_connected(cb):
		BattleEventBus.turn_started.connect(cb)


func _connect_unit_died_signal() -> void:
	var cb := Callable(self, "_on_unit_died")
	if !BattleEventBus.unit_died.is_connected(cb):
		BattleEventBus.unit_died.connect(cb)


func _on_unit_died(_unit: Node, _killer: Node, _dir: int, _context: Dictionary) -> void:
	_collect_reward_from_dead_unit(_unit)
	call_deferred("_check_enemy_clear_victory")


func _check_turn_limit_victory() -> bool:
	if end_turn_clicks < 5:
		return false
	return _finish_battle("turn_limit")


func _check_enemy_clear_victory() -> bool:
	if _battle_finished or board == null:
		return false
	var enemies: Array[UnitCard] = board.find_units(Callable(self, "_is_required_enemy"))
	if enemies.is_empty():
		return _finish_battle("enemy_cleared")
	return false


func _finish_battle(_reason: String) -> bool:
	if _battle_finished:
		return false
	_battle_finished = true
	SoundManager.play_sfx("Victory")
	if RunManager != null and RunManager.has_method("set_current_battle_reward_result"):
		RunManager.set_current_battle_reward_result(_battle_unlocked_reward_types)
	RunManager.complete_current_node()
	BattleEventBus.go("run_map")
	return true


func _is_required_enemy(unit: UnitCard) -> bool:
	if unit == null:
		return false
	if !unit.is_enemy:
		return false
	return bool(unit.get_meta("required_for_victory", true))


func _collect_reward_from_dead_unit(unit_node: Node) -> void:
	var unit: UnitCard = unit_node as UnitCard
	if unit == null:
		return
	if (
		int(unit.get_meta("spawn_kind", EnemySpawnData.SpawnKind.MONSTER))
		!= EnemySpawnData.SpawnKind.CHEST
	):
		return
	var reward_type: int = int(unit.get_meta("reward_type", -1))
	if !ChestTypeEnumScript.is_valid(reward_type):
		return
	if _battle_unlocked_reward_types.has(reward_type):
		return
	_battle_unlocked_reward_types.append(reward_type)


func _update_info_label() -> void:
	if info_label == null:
		return
	info_label.text = "Minimal Battle | End Turn %d/5" % end_turn_clicks


func _on_draw_pile_button_pressed() -> void:
	_open_pile_view("draw")


func _on_discard_pile_button_pressed() -> void:
	_open_pile_view("discard")


func _open_pile_view(kind: String) -> void:
	if deck_review_hud == null:
		return
	active_pile_kind = kind
	var card_keys: Array[String] = _get_pile_keys(kind)
	# 这里用强类型直接调用，而不是 has_method/call 的动态分发。
	# 好处：调用链可读、IDE 可跳转、参数类型在编译阶段就能发现问题。
	deck_review_hud.open_with_cards(
		_get_pile_title(kind), card_keys, _get_pile_summary_prefix(kind)
	)


func _close_pile_view() -> void:
	active_pile_kind = ""
	if deck_review_hud != null:
		deck_review_hud.close_hud()


func _connect_deck_signal() -> void:
	if DeckManager == null:
		return
	if !DeckManager.deck_state_changed.is_connected(_on_deck_state_changed):
		DeckManager.deck_state_changed.connect(_on_deck_state_changed)


func _on_deck_state_changed(_context: Dictionary) -> void:
	_refresh_pile_hud()
	if active_pile_kind == "" or deck_review_hud == null:
		return
	if !deck_review_hud.is_open():
		return
	# 双状态校验：
	# - active_pile_kind：控制器记录的目标视图
	# - get_current_view_kind()：HUD 当前实际显示视图
	# 不一致时说明 HUD 已切换到别的页（比如牌组），这里不应覆盖它。
	var view_kind := deck_review_hud.get_current_view_kind()
	if view_kind != active_pile_kind:
		return
	_refresh_active_pile_view()


func _refresh_active_pile_view() -> void:
	if active_pile_kind == "" or deck_review_hud == null:
		return
	var card_keys: Array[String] = _get_pile_keys(active_pile_kind)
	deck_review_hud.refresh_with_cards(
		_get_pile_title(active_pile_kind), card_keys, _get_pile_summary_prefix(active_pile_kind)
	)


func _refresh_pile_hud() -> void:
	if DeckManager == null:
		return
	if draw_pile_button != null:
		draw_pile_button.text = "Draw %d" % DeckManager.get_pile_count("draw")
	if discard_pile_button != null:
		discard_pile_button.text = "Discard %d" % DeckManager.get_pile_count("discard")


func _get_pile_keys(kind: String) -> Array[String]:
	if kind == "discard":
		return DeckManager.get_discard_pile_for_view()
	return DeckManager.get_draw_pile_for_view()


func _get_pile_title(kind: String) -> String:
	if kind == "discard":
		return DISCARD_VIEW_TITLE
	return DRAW_VIEW_TITLE


func _get_pile_summary_prefix(kind: String) -> String:
	if kind == "discard":
		return DISCARD_VIEW_SUMMARY
	return DRAW_VIEW_SUMMARY


func _resolve_ui_refs() -> void:
	board = _resolve_cached_node(board, "%Board", "Board") as Board
	hand_view = _resolve_cached_node(hand_view, "%HandView", "HandView") as HandView
	end_turn_button = (
		_resolve_cached_node(end_turn_button, "%EndTurnButton", "EndTurnButton") as Button
	)
	info_label = _resolve_cached_node(info_label, "%InfoLabel", "InfoLabel") as Label
	draw_pile_button = (
		_resolve_cached_node(draw_pile_button, "%DrawPileButton", "PileHud/DrawPileButton")
		as Button
	)
	discard_pile_button = (
		_resolve_cached_node(discard_pile_button, "%DiscardPileButton", "PileHud/DiscardPileButton")
		as Button
	)
	deck_review_hud = (
		_resolve_cached_node(deck_review_hud, "%DeckReviewHud", "DeckReviewHud") as DeckReviewHud
	)
	turn_manager = (
		_resolve_cached_node(turn_manager, "%TurnManager", "TurnManager") as TurnManager
	)
	_sync_turn_manager_refs()


func _sync_turn_manager_refs() -> void:
	if turn_manager == null:
		return
	if board != null:
		turn_manager.board = board


func _refresh_deck_hud() -> void:
	if deck_review_hud == null:
		return
	deck_review_hud.refresh_with_build(RunManager.build_cards)


func _resolve_cached_node(current: Node, unique_path: String, fallback_path: String) -> Node:
	if current != null:
		return current
	var node = get_node_or_null(unique_path)
	if node != null:
		return node
	return get_node_or_null(fallback_path)


func _spawn_room_enemies(room: BattleRoomData) -> void:
	if room == null or board == null or enemy_repo == null:
		return
	for spawn in room.enemy_spawns:
		_spawn_enemy_from_spawn(spawn)


func _spawn_enemy_from_spawn(spawn: EnemySpawnData) -> void:
	var payload := _resolve_spawn_payload(spawn)
	if payload.is_empty():
		return
	var unit: UnitCard = payload.get("unit", null) as UnitCard
	var enemy_data: EnemyData = payload.get("enemy_data", null) as EnemyData
	var display_name: String = str(payload.get("display_name", ""))
	var numbers: Dictionary = payload.get("numbers", {})
	unit.apply_enemy_data(enemy_data, true)
	if _has_spawn_number_override(spawn):
		unit.set_card_data(
			display_name,
			int(numbers.get("n", 0)),
			int(numbers.get("e", 0)),
			int(numbers.get("s", 0)),
			int(numbers.get("w", 0)),
			true
		)
	unit.turn_manager = board.turn_manager
	unit.set_meta("spawn_kind", int(spawn.spawn_kind))
	unit.set_meta("required_for_victory", bool(spawn.required_for_victory))
	unit.set_meta("reward_type", int(spawn.reward_type))
	_attach_small_monster_resolver(unit, enemy_data)
	unit.set_reveal_trigger_id(unit.reveal_trigger_id)


func _resolve_spawn_payload(spawn: EnemySpawnData) -> Dictionary:
	if spawn == null:
		return {}
	var cell: Cell = board.get_cell_at(spawn.pos)
	if cell == null or cell.is_occupied():
		return {}
	var enemy_data: EnemyData = enemy_repo.get_enemy(spawn.enemy_key)
	if enemy_data == null:
		return {}
	var numbers := _resolve_spawn_numbers(spawn, enemy_data)
	var display_name: String = (
		enemy_data.display_name if enemy_data.display_name != "" else enemy_data.enemy_key
	)
	var unit: UnitCard = _spawn_unit_for_enemy(cell, display_name, numbers)
	if unit == null:
		return {}
	return {
		"unit": unit,
		"enemy_data": enemy_data,
		"display_name": display_name,
		"numbers": numbers,
	}


func _spawn_unit_for_enemy(cell: Cell, display_name: String, numbers: Dictionary) -> UnitCard:
	var placed: bool = cell.spawn_unit(
		display_name,
		int(numbers.get("n", 0)),
		int(numbers.get("e", 0)),
		int(numbers.get("s", 0)),
		int(numbers.get("w", 0)),
		true
	)
	if !placed:
		return null
	return cell.get_unit() as UnitCard


func _resolve_spawn_numbers(spawn: EnemySpawnData, enemy_data: EnemyData) -> Dictionary:
	if _has_spawn_number_override(spawn):
		return {"n": spawn.n, "e": spawn.e, "s": spawn.s, "w": spawn.w}
	return {"n": enemy_data.n, "e": enemy_data.e, "s": enemy_data.s, "w": enemy_data.w}


func _has_spawn_number_override(spawn: EnemySpawnData) -> bool:
	return spawn.n != 0 or spawn.e != 0 or spawn.s != 0 or spawn.w != 0


func _attach_small_monster_resolver(unit: UnitCard, enemy_data: EnemyData) -> void:
	if unit == null or enemy_data == null:
		return
	if enemy_data.enemy_key != "小怪":
		return
	var resolver := AttackOrMoveResolverScript.new()
	_set_resolver_debug_off(resolver)
	unit.custom_resolver = resolver


func _set_resolver_debug_off(resolver: Object) -> void:
	if resolver == null:
		return
	for prop in resolver.get_property_list():
		if prop.name == "debug_log":
			resolver.set("debug_log", false)
			return


func _reset_board() -> void:
	if board == null:
		return
	for cell_node in board.cell_map.values():
		var cell := cell_node as Cell
		if cell == null:
			continue
		cell.visited_by_player = false
		var unit := cell.remove_unit()
		if unit != null:
			unit.queue_free()
	board.first_placement_done = false
	board.visible_cells.clear()
	board.clear_available_cells(false)
	board.update_visibility()


func _try_start_battle_bgm() -> void:
	if !is_inside_tree() or !visible:
		return
	_bgm_token += 1
	var token := _bgm_token
	if battle_bgm_intro != null:
		SoundManager.play_bgm(battle_bgm_intro)
		_queue_bgm_loop_after_intro(token, battle_bgm_intro.get_length())
		return
	if battle_bgm_loop != null:
		SoundManager.play_bgm(battle_bgm_loop)


func _queue_bgm_loop_after_intro(token: int, intro_length: float) -> void:
	if battle_bgm_loop == null:
		return
	if intro_length <= 0.0:
		SoundManager.play_bgm(battle_bgm_loop)
		return
	await get_tree().create_timer(intro_length).timeout
	if token != _bgm_token:
		return
	if !is_inside_tree() or !visible:
		return
	SoundManager.play_bgm(battle_bgm_loop)


func _bind_ui_sfx() -> void:
	_bind_button_sfx(end_turn_button)
	_bind_button_sfx(draw_pile_button)
	_bind_button_sfx(discard_pile_button)


func _bind_button_sfx(button: Button) -> void:
	if button == null:
		return
	var hover_cb := Callable(self, "_play_wood_hover")
	if !button.mouse_entered.is_connected(hover_cb):
		button.mouse_entered.connect(hover_cb)
	var click_cb := Callable(self, "_play_wood_click")
	if !button.pressed.is_connected(click_cb):
		button.pressed.connect(click_cb)


func _play_wood_hover() -> void:
	SoundManager.play_sfx("UiWoodHover")


func _play_wood_click() -> void:
	SoundManager.play_sfx("UiWoodClick")
