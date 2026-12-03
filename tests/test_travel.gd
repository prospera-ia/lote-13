extends "res://tests/test_base.gd"
## Testes das viagens: cidades com itens e rivais próprios, passagem, hospedagem e leilão de envelope.

const ItemDB := preload("res://scripts/core/item_db.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")
const SealedAuction := preload("res://scripts/core/sealed_auction.gd")
const Rival := preload("res://scripts/core/rival.gd")


func _make_session(seed_value: int = 1):
	var db = ItemDB.new()
	db.load_from()
	return GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		JsonData.read("res://data/rarities.json"), seed_value)


func test_all_cities_visible_from_day_one() -> void:
	var s = _make_session(1)
	var ids: Array = s.travel.cities().map(func(c): return c["id"])
	check("rio" in ids and "bangkok" in ids, "Rio e Bangkok precisam aparecer no mapa desde o começo")
	check(s.travel.is_home(), "O jogo começa na cidade inicial")
	for c in s.travel.cities():
		if c["id"] != s.travel.home_id():
			check(s.ticket_price(c["id"]) > int(s.config["start_money"]), "%s não pode caber no dinheiro inicial" % c["name"])
			check_eq(s.travel_block_reason(c["id"]), "falta dinheiro", "No começo falta dinheiro para %s" % c["name"])


func test_ticket_is_paid_once_and_return_is_free() -> void:
	var s = _make_session(2)
	s.money = 50000
	var price: int = s.ticket_price("rio")
	check(s.travel_to("rio"), "Com dinheiro, dá para viajar")
	check_eq(s.money, 50000 - price, "A passagem sai do caixa")
	check(not s.travel_to("bangkok"), "De fora, só dá para voltar para casa")
	check(s.travel_to("home"), "Voltar para casa é permitido")
	check_eq(s.money, 50000 - price, "A volta já estava paga (ida e volta)")


func test_lodging_charged_each_day_away() -> void:
	var s = _make_session(3)
	s.money = 50000
	s.travel_to("rio")
	var before: int = s.money
	var summary: Dictionary = s.close_day()
	check_eq(int(summary["lodging"]), int(s.travel.city("rio")["lodging_per_day"]), "Cada dia fora cobra hospedagem")
	check_eq(s.money, before - int(summary["lodging"]), "A hospedagem sai do caixa")
	s.start_next_day()
	s.travel_to("home")
	before = s.money
	summary = s.close_day()
	check_eq(int(summary["lodging"]), 0, "Em casa não há hospedagem")


func test_city_lots_match_city_profiles_and_items() -> void:
	# Sorte com lógica também fora de casa: depósito do Rio tem dono do Rio e itens do Rio.
	for city_id in ["rio", "bangkok"]:
		var s = _make_session(4)
		s.money = 50000
		s.travel_to(city_id)
		s.start_next_day()
		for i in 30:
			s.lot_index = i % 4
			s.day = 2 + i / 4
			var lot: Dictionary = s.prepare_lot()
			check_eq(s.db.get_profile(lot["profile_id"]).get("city", ""), city_id, "Perfil de fora da cidade em %s" % city_id)
			for item in lot["items"]:
				check_eq(item.get("city", "home"), city_id, "Item %s apareceu em %s" % [item["id"], city_id])
			check(lot["total_value"] >= 50, "Todo lote precisa de valor mínimo")


func test_city_rivals_are_local() -> void:
	var s = _make_session(5)
	s.money = 50000
	s.travel_to("rio")
	check(s.rivals.size() >= 2, "O Rio precisa de rivais locais")
	for r in s.rivals:
		check_eq(r.data.get("city", ""), "rio", "Rival de fora no Rio: %s" % r.id())
	s.travel_to("home")
	for r in s.rivals:
		check(not r.data.has("city"), "Rival de fora em casa: %s" % r.id())


func test_items_worth_more_away_from_origin() -> void:
	var s = _make_session(6)
	var home_item: Dictionary = s.db.items.filter(func(i): return not i.has("city"))[0]
	var rio_item: Dictionary = s.db.items.filter(func(i): return i.get("city", "") == "rio")[0]
	var e_home := {"item": home_item, "condition": "good"}
	var e_rio := {"item": rio_item, "condition": "good"}
	var home_at_home: int = s.value_of(e_home)
	var rio_at_home: int = s.value_of(e_rio)
	s.money = 50000
	s.travel_to("rio")
	check(s.value_of(e_home) > home_at_home, "Item de casa vale mais no Rio")
	check(s.value_of(e_rio) < rio_at_home, "Item do Rio vale mais em casa")


func test_same_seed_same_city_lot() -> void:
	var lots: Array = []
	for run in 2:
		var s = _make_session(7)
		s.money = 50000
		s.travel_to("bangkok")
		s.start_next_day()
		lots.append(s.prepare_lot()["items"].map(func(i): return i["id"]))
	check_eq(lots[0], lots[1], "Mesma semente, mesmo lote também fora de casa")


func test_rio_auction_is_faster() -> void:
	var s = _make_session(8)
	s.money = 50000
	s.travel_to("rio")
	s.start_next_day()
	s.prepare_lot()
	var a = s.start_auction()
	check(float(a.config["tick_seconds"]) < float(s.config["tick_seconds"]), "O leilão do Rio é mais rápido")


func test_bangkok_uses_sealed_envelopes() -> void:
	var s = _make_session(9)
	s.money = 50000
	s.travel_to("bangkok")
	s.start_next_day()
	s.prepare_lot()
	var a = s.start_auction()
	check(a.is_sealed(), "Bangkok usa leilão de envelope")


func _rival(budget: int, max_bid: int, rid: String = "r"):
	var r = Rival.new({"id": rid, "name": rid, "budget": budget})
	r.max_bid = max_bid
	return r


func test_sealed_highest_envelope_wins_and_pays_own_bid() -> void:
	var cfg := {"start_price": 100, "sealed_shade": [1.0, 1.0]}
	var rich = _rival(5000, 1000, "rico")
	var a = SealedAuction.new(cfg, [rich], 1)
	check(a.player_submit(5000, 1500), "Envelope válido")
	check_eq(a.leader, SealedAuction.PLAYER, "O maior envelope leva")
	check_eq(a.price, 1500, "Paga o que escreveu")
	check_eq(a.envelopes[-1]["who"], SealedAuction.PLAYER, "O último envelope aberto é o vencedor")
	var b = SealedAuction.new(cfg, [_rival(5000, 1000, "rico")], 1)
	b.player_submit(5000, 1000)
	check_eq(b.leader, "rico", "Empate fica com o rival, que entregou antes")
	check_eq(b.rivals[0].budget_left, 4000, "O rival que leva paga do próprio dinheiro")


func test_sealed_rejects_invalid_envelopes() -> void:
	var a = SealedAuction.new({"start_price": 100}, [], 1)
	check(not a.player_submit(500, 50), "Abaixo do lance inicial não vale")
	check(not a.player_submit(500, 600), "Não dá para escrever mais do que tem")
	check(a.player_submit(500, 0), "Dá para não participar")
	check_eq(a.leader, "", "Sem envelopes, ninguém leva")
	check(not a.player_submit(500, 200), "Só um envelope por lote")


func test_sealed_rivals_shade_below_limit() -> void:
	var r = _rival(5000, 2000)
	for i in 50:
		var a = SealedAuction.new({"start_price": 100, "sealed_shade": [0.6, 0.9]}, [r], i)
		a.run_to_end()
		check(a.price <= 2000 and a.price >= 1200 - 10, "Envelope do rival fora da faixa: %d" % a.price)
		r.budget_left = 5000
