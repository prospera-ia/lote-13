extends Control
## Cena provisória: gera um lote e mostra o resultado na tela.
## Pressione Espaço para abrir outro lote. Será substituída pelo protótipo do leilão (fase 1).

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")

var _db = ItemDB.new()
var _gen
var _luck = LuckState.new()
var _seed := 1


func _ready() -> void:
	_db.load_from()
	_gen = LotGenerator.new(_db)
	_show_lot()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		_seed += 1
		_show_lot()


func _show_lot() -> void:
	var profiles: Array = _db.profiles.keys()
	var profile_id: String = profiles[_seed % profiles.size()]
	var lot: Dictionary = _gen.generate(profile_id, _seed, _luck)
	var lines := ["LOTE %d  |  dono: %s" % [_seed, _db.get_profile(profile_id)["name"]], ""]
	for item in lot["items"]:
		lines.append("[%s] %s  US$ %d" % [item["rarity"].to_upper(), item["name"], item["base_value"]])
	lines.append("")
	lines.append("Valor total: US$ %d  |  proteção contra azar: %d%%" % [lot["total_value"], int(_luck.pity_bonus * 100)])
	lines.append("Espaço: abrir outro lote")
	$Output.text = "\n".join(PackedStringArray(lines))
