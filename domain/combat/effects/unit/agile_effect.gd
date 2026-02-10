extends CombatEffect
class_name AgileEffect

var _turn_started_connected: bool = false


func _init() -> void:
	persistent = true


func apply(context: Dictionary) -> void:
	super.apply(context)
	if unit == null:
		return
	_bind_turn_started()
	unit.add_agility(1)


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
	if !unit.is_revealed():
		return
	unit.add_agility(1)
