extends Resource
class_name CardData

@export var card_key: String = ""
@export var index: int = 0
@export var display_name: String = ""
@export var card_type: int = 0
@export var card_kind: String = "unit"
@export var price: int = 0
@export var slot_cost: int = 4
@export var consume_on_use: bool = false
@export var upgrade_tier: int = 0
@export var n: int = 0
@export var e: int = 0
@export var s: int = 0
@export var w: int = 0
@export var cast_type: String = "placement"
@export var effect_script: Script = null
@export var reveal_trigger_id: String = "input"
@export var desc: String = ""
@export var card_art: Texture2D = null
@export var card_art_revealed: Texture2D = null
