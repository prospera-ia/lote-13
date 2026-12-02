extends "res://tests/test_base.gd"
## Testes da abertura dos depósitos (ordem e suspense da revelação).

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const Reveal := preload("res://scripts/core/reveal.gd")


func _make():
	var db = ItemDB.new()
	db.load_from()
	return [LotGenerator.new(db), Reveal.new(JsonData.read("res://data/rarities.json"))]


func test_plan_has_every_item() -> void:
	var parts: Array = _make()
	var lot: Dictionary = parts[0].generate("musician", 10)
	var steps: Array = parts[1].plan(lot, 10)
	check_eq(steps.size(), lot["items"].size(), "A abertura deve mostrar todos os itens")
	var total := 0
	for st in steps:
		total += int(st["item"]["base_value"])
	check_eq(total, int(lot["total_value"]), "A soma revelada deve bater com o valor do lote")


func test_best_item_never_first() -> void:
	var parts: Array = _make()
	for s in 500:
		var lot: Dictionary = parts[0].generate("toy_collector", s)
		var steps: Array = parts[1].plan(lot, s)
		var scores: Array = []
		for st in steps:
			scores.append(parts[1]._score(st["item"]))
		if scores.min() == scores.max():
			continue  # todos iguais: não há "melhor" para esconder
		check(scores[0] < scores.max(), "O melhor item saiu primeiro na semente %d" % s)


func test_rarer_means_longer_pause() -> void:
	var cfg: Dictionary = JsonData.read("res://data/rarities.json")
	var last := -1.0
	for r in Reveal.RARITY_ORDER:
		check(cfg["rarities"].has(r), "Falta a raridade %s em rarities.json" % r)
		var pause: float = cfg["rarities"][r]["pause"]
		check(pause > last, "A pausa de %s deve ser maior que a da raridade anterior" % r)
		last = pause


func test_same_seed_same_order() -> void:
	var parts: Array = _make()
	var lot: Dictionary = parts[0].generate("mechanic", 33)
	var a: Array = parts[1].plan(lot, 99)
	var b: Array = parts[1].plan(lot, 99)
	for i in a.size():
		check_eq(a[i]["item"]["id"], b[i]["item"]["id"], "Mesma semente deve dar a mesma ordem")
