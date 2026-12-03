extends "res://tests/test_base.gd"
## Testes da loja: preço, clientes, contraproposta e penhor.

const JsonData := preload("res://scripts/core/json_data.gd")
const Shop := preload("res://scripts/core/shop.gd")


func _make():
	return Shop.new(JsonData.read("res://data/shop.json"))


func _shelf(price: int, value: int, rarity: String = "rare") -> Array:
	var entry := {"uid": 1, "item": {"name": "Teste", "rarity": rarity, "base_value": value},
		"condition": "good", "price": price, "on_display": true, "polish_tried": false}
	return [{"entry": entry, "value": value}]


func _run_day(shop, price: int, value: int, seed_value: int) -> Dictionary:
	var counts := {"sale": 0, "offer": 0, "leave": 0}
	shop.start_day(seed_value)
	while shop.customers_left() > 0:
		var ev: Dictionary = shop.next_customer(_shelf(price, value))
		counts[ev["type"]] += 1
		if ev["type"] == "offer":
			check(ev["offer"] < price, "Contraproposta deve ser menor que a etiqueta")
			shop.answer_offer(false)
	return counts


func test_cheap_sells_expensive_does_not() -> void:
	var shop = _make()
	var cheap := {"sale": 0, "offer": 0, "leave": 0}
	var pricey := {"sale": 0, "offer": 0, "leave": 0}
	for d in 30:
		var a: Dictionary = _run_day(shop, 500, 1000, d)
		var b: Dictionary = _run_day(shop, 2000, 1000, d)
		for k in cheap:
			cheap[k] += a[k]
			pricey[k] += b[k]
	check(cheap["sale"] > pricey["sale"], "Preço baixo deve vender mais")
	check_eq(cheap["leave"], 0, "Pela metade do valor ninguém deveria achar caro")
	check(pricey["leave"] > pricey["sale"], "O dobro do valor deve espantar a maioria")


func test_offer_needs_answer() -> void:
	var shop = _make()
	# Preço um pouco acima do valor: deve aparecer alguma contraproposta.
	var found := false
	for d in 30:
		shop.start_day(d)
		while shop.customers_left() > 0 and not found:
			var ev: Dictionary = shop.next_customer(_shelf(1150, 1000))
			if ev["type"] == "offer":
				found = true
				check(not shop.pending_offer.is_empty(), "A contraproposta fica esperando resposta")
				var answer: Dictionary = shop.answer_offer(true)
				check(answer["accepted"], "Resposta registrada")
				check(shop.pending_offer.is_empty(), "Depois da resposta, segue o próximo cliente")
	check(found, "Com preço um pouco acima do valor, algum cliente deveria pechinchar")


func test_same_seed_same_customers() -> void:
	var a = _make()
	var b = _make()
	a.start_day(99)
	b.start_day(99)
	for i in a.customers_left():
		var ea: Dictionary = a.next_customer(_shelf(1000, 1000))
		var eb: Dictionary = b.next_customer(_shelf(1000, 1000))
		check_eq(ea["customer"]["id"], eb["customer"]["id"], "Mesma semente, mesmos clientes")
		check_eq(ea["willing"], eb["willing"], "Mesma semente, mesma disposição a pagar")
		if ea["type"] == "offer":
			a.answer_offer(false)
			b.answer_offer(false)


func test_price_limits_and_rounding() -> void:
	var shop = _make()
	var p: int = shop.default_price(1003)
	check_eq(p % 5, 0, "Etiqueta arredondada de 5 em 5")
	for i in 40:
		p = shop.adjust_price(p, 1000, 1)
	check_eq(p, roundi(1000 * float(shop.config["max_price_factor"])), "Preço tem teto")
	for i in 40:
		p = shop.adjust_price(p, 1000, -1)
	check_eq(p, roundi(1000 * float(shop.config["min_price_factor"])), "Preço tem piso")
	check_eq(shop.pawn_price(1000), roundi(1000 * float(shop.config["pawn_share"])), "Penhor paga a fração configurada")


func test_empty_shelf() -> void:
	var shop = _make()
	shop.start_day(1)
	check_eq(shop.next_customer([])["type"], "empty", "Sem vitrine, o cliente vai embora sem comprar")
