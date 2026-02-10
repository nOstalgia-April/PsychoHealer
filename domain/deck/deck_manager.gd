extends Node

signal deck_state_changed(context: Dictionary)

const CardDataRepoScript = preload("res://domain/data/card_data_repo.gd")

var card_repo: CardDataRepo = null
var build_cards: Array = []
var draw_pile: Array = []
var discard_pile: Array = []
var exhaust_pile: Array = []
var hand: Array = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	card_repo = CardDataRepoScript.new()


func init_from_build(cards: Array) -> void:
	build_cards.clear()
	for key in cards:
		build_cards.append(str(key))
	draw_pile = build_cards.duplicate()
	discard_pile.clear()
	exhaust_pile.clear()
	hand.clear()
	draw_pile.shuffle()
	_emit_deck_state_changed("init_from_build")


func draw_first_turn_hand_with_unit_guarantee() -> Array:
	hand.clear()
	if _count_unit_cards(build_cards) == 0:
		return draw_turn_hand(5)
	var guaranteed = _take_unit_from_draw_pile()
	if guaranteed != "":
		hand.append(guaranteed)
	while hand.size() < 5:
		var card_key = _draw_one()
		if card_key == "":
			break
		hand.append(card_key)
	_emit_deck_state_changed("draw_first_turn_hand_with_unit_guarantee")
	return hand.duplicate()


func draw_turn_hand(count: int = 5) -> Array:
	hand.clear()
	for _i in range(count):
		var card_key = _draw_one()
		if card_key == "":
			break
		hand.append(card_key)
	_emit_deck_state_changed("draw_turn_hand")
	return hand.duplicate()


func play_card(card_id: String) -> bool:
	var idx = hand.find(card_id)
	if idx == -1:
		return false
	hand.remove_at(idx)
	var data = get_card_data(card_id)
	if data == null:
		_emit_deck_state_changed("play_card")
		return true
	if data.card_kind == "unit":
		_emit_deck_state_changed("play_card")
		return true
	if data.consume_on_use:
		exhaust_pile.append(card_id)
	else:
		discard_pile.append(card_id)
	_emit_deck_state_changed("play_card")
	return true


func add_card_to_hand(card_key: String) -> bool:
	var normalized_key: String = str(card_key)
	if normalized_key == "":
		return false
	hand.append(normalized_key)
	_emit_deck_state_changed("add_card_to_hand")
	return true


func discard_hand_end_turn() -> void:
	for card_key in hand:
		discard_pile.append(card_key)
	hand.clear()
	_emit_deck_state_changed("discard_hand_end_turn")


func get_card_data(card_key: String) -> CardData:
	if card_repo == null:
		card_repo = CardDataRepoScript.new()
	return card_repo.get_card(card_key)


func _draw_one() -> String:
	if draw_pile.is_empty():
		_refill_draw_pile()
	if draw_pile.is_empty():
		return ""
	return draw_pile.pop_back()


func _refill_draw_pile() -> void:
	if discard_pile.is_empty():
		return
	draw_pile = discard_pile.duplicate()
	discard_pile.clear()
	draw_pile.shuffle()
	_emit_deck_state_changed("refill_draw_pile")


func _take_unit_from_draw_pile() -> String:
	for i in range(draw_pile.size()):
		var key = str(draw_pile[i])
		var data = get_card_data(key)
		if data != null and data.card_kind == "unit":
			draw_pile.remove_at(i)
			return key
	_refill_draw_pile()
	for i in range(draw_pile.size()):
		var key = str(draw_pile[i])
		var data = get_card_data(key)
		if data != null and data.card_kind == "unit":
			draw_pile.remove_at(i)
			return key
	return ""


func _count_unit_cards(cards: Array) -> int:
	var total = 0
	for key in cards:
		var data = get_card_data(str(key))
		if data != null and data.card_kind == "unit":
			total += 1
	return total


func get_draw_pile_for_view() -> Array[String]:
	var result: Array[String] = []
	for i in range(draw_pile.size() - 1, -1, -1):
		result.append(str(draw_pile[i]))
	return result


func get_discard_pile_for_view() -> Array[String]:
	var result: Array[String] = []
	for i in range(discard_pile.size() - 1, -1, -1):
		result.append(str(discard_pile[i]))
	return result


func get_pile_count(kind: String) -> int:
	match kind:
		"draw":
			return draw_pile.size()
		"discard":
			return discard_pile.size()
		"exhaust":
			return exhaust_pile.size()
	return 0


func _emit_deck_state_changed(reason: String) -> void:
	emit_signal(
		"deck_state_changed",
		{
			"reason": reason,
			"draw_count": draw_pile.size(),
			"discard_count": discard_pile.size(),
			"hand_count": hand.size(),
			"exhaust_count": exhaust_pile.size(),
		}
	)
