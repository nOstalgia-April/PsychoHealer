extends CombatEffect
class_name BombUnitEffect

const BOMB_DEATH_BEHAVIOR := "bomb_cross_line"
const BOMB_DECAY_PER_TURN := 1

var _turn_started_connected: bool = false


func _init() -> void:
	persistent = true


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null or !is_instance_valid(unit):
		return
	unit.death_behavior = BOMB_DEATH_BEHAVIOR
	_bind_turn_started()


func cleanup() -> void:
	_unbind_turn_started()
	super.cleanup()


func _bind_turn_started() -> void:
	if _turn_started_connected:
		return
	var cb := Callable(self, "_on_turn_started")
	if !BattleEventBus.turn_started.is_connected(cb):
		BattleEventBus.turn_started.connect(cb)
	_turn_started_connected = true


func _unbind_turn_started() -> void:
	if !_turn_started_connected:
		return
	var cb := Callable(self, "_on_turn_started")
	if BattleEventBus.turn_started.is_connected(cb):
		BattleEventBus.turn_started.disconnect(cb)
	_turn_started_connected = false


func _on_turn_started(_turn_index: int, _context: Dictionary) -> void:
	if unit == null or !is_instance_valid(unit):
		return
	var already_zero: bool = (
		unit.get_dir_value(0) <= 0
		and unit.get_dir_value(1) <= 0
		and unit.get_dir_value(2) <= 0
		and unit.get_dir_value(3) <= 0
	)
	if already_zero:
		unit.kill_with_death_behavior(unit, -1)
		return
	unit.add_stats_clamped(-BOMB_DECAY_PER_TURN, 0)
	var all_zero: bool = (
		unit.get_dir_value(0) <= 0
		and unit.get_dir_value(1) <= 0
		and unit.get_dir_value(2) <= 0
		and unit.get_dir_value(3) <= 0
	)
	if all_zero:
		# Armed: it will explode on the next turn start tick.
		return
