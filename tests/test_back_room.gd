extends "res://tests/test_base.gd"
## Testes do Porão: preço que sobe com a riqueza, limite por semana, efeitos no dia seguinte
## e a regra de ouro: nada do Porão vale no leilão do dia.

const ItemDB := preload("res://scripts/core/item_db.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")


func _make_session(seed_value: int = 1):
	var db = ItemDB.new()
	db.load_from()
	return GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		JsonData.read("res://data/rarities.json"), seed_value)


func _night_of(s, day: int) -> void:
	while s.day < day:
		s.start_next_day()


func test_closed_before_unlock_day() -> void:
	var s = _make_session(1)
	var unlock := int(s.back_room.config["unlock_day"])
	check(unlock > 1 or s.back_room_open(), "Dia de abertura inválido")
	if unlock > 1:
		check(not s.back_room_open(), "O Porão não abre antes do dia %d" % unlock)
		check(not s.back_room_buy("rumor")["ok"], "Fechado não vende")


func test_price_rises_with_wealth_but_has_ceiling() -> void:
	var s = _make_session(2)
	var poor: int = s.back_room.price("extra_bid", 1000)
	var rich: int = s.back_room.price("extra_bid", 50000)
	var very_rich: int = s.back_room.price("extra_bid", 10000000)
	check(rich > poor, "Quem é rico paga mais")
	var base := int(s.back_room.good("extra_bid")["base_price"])
	check(very_rich <= int(base * float(s.back_room.config["max_mult"])) + 10, "O preço tem teto")


func test_weekly_limit_resets_next_week() -> void:
	var s = _make_session(3)
	_night_of(s, 2)
	s.money = 100000
	var limit := int(s.back_room.good("long_peek")["weekly_limit"])
	for i in limit:
		check(s.back_room_buy("long_peek")["ok"], "Compra %d dentro do limite" % (i + 1))
	var over: Dictionary = s.back_room_buy("long_peek")
	check(not over["ok"] and over["reason"] == "acabou esta semana", "Passou do limite da semana")
	_night_of(s, 8)
	check(s.back_room_buy("long_peek")["ok"], "Na semana seguinte o limite volta")


func test_purchase_charges_and_applies_tomorrow() -> void:
	var s = _make_session(4)
	_night_of(s, 2)
	s.money = 3000
	var price: int = s.back_room_price("extra_bid")
	check(s.back_room_buy("extra_bid")["ok"], "Compra o lance extra")
	check_eq(s.money, 3000 - price, "O preço sai do caixa")
	s.back_room_buy("long_peek")
	var base_peek: float = s.peek_seconds()
	s.start_next_day()
	check_eq(s.peek_seconds(), base_peek * float(s.back_room.config["long_peek_mult"]), "Espiada longa vale no dia seguinte")
	s.prepare_lot()
	var a = s.start_auction()
	check_eq(a.bids_left("player"), int(s.config["max_bids_per_lot"]) + 1, "Lance extra vale no dia seguinte")
	s.start_next_day()
	check_eq(s.peek_seconds(), base_peek, "O efeito dura só um dia")


func test_private_invite_adds_rare_heavy_lot() -> void:
	var s = _make_session(5)
	_night_of(s, 2)
	s.money = 100000
	check(s.back_room_buy("private_invite")["ok"], "Compra o convite")
	s.start_next_day()
	check_eq(s.lots_today(), int(s.config["lots_per_day"]) + 1, "O convite dá um lote a mais")
	s.lot_index = int(s.config["lots_per_day"])
	var lot: Dictionary = s.prepare_lot()
	check(lot["private"], "O último lote é o privado")
	for r in s.rivals:
		check_eq(r.budget_left, mini(r.wallet, int(r.data["budget"])), "No privado os rivais vêm com todo o caixa, sem o teto do dia")


func test_rival_file_and_catalog() -> void:
	var s = _make_session(6)
	_night_of(s, 2)
	s.money = 100000
	check(s.rival_file("earl").is_empty(), "Sem ficha, nada de informação")
	s.back_room_buy("rival_file", "earl")
	var catalog: Dictionary = s.back_room_buy("catalog")
	check_eq(catalog["catalog"].size(), int(s.config["lots_per_day"]), "O catálogo lista os donos de amanhã")
	s.start_next_day()
	var info: Dictionary = s.rival_file("earl")
	check(info.has("ceiling") and info["specialties"].size() > 0, "Ficha mostra teto e especialidade")
	s.lot_index = 0
	s.prepare_lot()
	var earl = null
	for r in s.rivals:
		if r.id() == "earl":
			earl = r
	check_eq(int(s.rival_file("earl")["ceiling"]), earl.max_bid, "O teto da ficha é o lance máximo do rival no lote")
	for i in int(s.config["lots_per_day"]):
		s.lot_index = i
		check_eq(s.prepare_lot()["profile_name"], catalog["catalog"][i], "O catálogo acerta o dono do lote %d" % (i + 1))


func test_ticket_discount_used_once() -> void:
	var s = _make_session(7)
	_night_of(s, 2)
	s.money = 100000
	var full: int = s.ticket_price("rio")
	s.back_room_buy("ticket_discount")
	check(s.ticket_price("rio") < full, "Desconto barateia a passagem")
	s.travel_to("rio")
	s.travel_to("home")
	check_eq(s.ticket_price("rio"), full, "O desconto vale só uma vez")


func test_rumor_is_deterministic() -> void:
	var texts: Array = []
	for run in 2:
		var s = _make_session(8)
		_night_of(s, 2)
		s.money = 100000
		texts.append(s.back_room_buy("rumor")["rumor"]["text"])
	check_eq(texts[0], texts[1], "Mesma partida, mesmo boato")


func test_nothing_counts_in_daily_auction() -> void:
	# Regra de ouro: no leilão do dia todos jogam com o mesmo kit.
	var s = _make_session(9)
	_night_of(s, 2)
	s.money = 100000
	s.back_room_buy("extra_bid")
	s.back_room_buy("long_peek")
	s.back_room_buy("private_invite")
	s.daily_mode = true
	check(not s.back_room_open(), "No leilão do dia o Porão fica fechado")
	check(not s.back_room_buy("rumor")["ok"], "No leilão do dia não dá para comprar")
	var base_peek := float(s.config["peek_seconds"])
	s.start_next_day()
	check_eq(s.peek_seconds(), base_peek, "Espiada longa não vale no leilão do dia")
	check_eq(s.lots_today(), int(s.config["lots_per_day"]), "Convite não vale no leilão do dia")
	s.prepare_lot()
	check_eq(s.start_auction().bids_left("player"), int(s.config["max_bids_per_lot"]), "Lance extra não vale no leilão do dia")
