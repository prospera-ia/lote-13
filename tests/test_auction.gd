extends "res://tests/test_base.gd"
## Testes do leilão às cegas e dos rivais.

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const Rival := preload("res://scripts/core/rival.gd")
const Auction := preload("res://scripts/core/auction.gd")

var _db
var _gen
var _config: Dictionary
var _rivals_data: Dictionary


func _setup() -> void:
	if _db != null:
		return
	_db = ItemDB.new()
	_db.load_from()
	_gen = LotGenerator.new(_db)
	_config = JsonData.read("res://data/auction.json")
	_rivals_data = JsonData.read("res://data/rivals.json")


func _make_rivals() -> Array:
	var list: Array = []
	for r in _rivals_data["rivals"]:
		list.append(Rival.new(r))
	return list


## Prepara um leilão com rivais que já avaliaram o lote da semente dada.
func _make_auction(profile_id: String, seed_value: int, rivals: Array = []):
	_setup()
	if rivals.is_empty():
		rivals = _make_rivals()
	var lot: Dictionary = _gen.generate(profile_id, seed_value)
	for r in rivals:
		r.appraise(lot, _db.get_profile(profile_id), seed_value)
	return Auction.new(_config, rivals, seed_value)


func test_data_files_load() -> void:
	_setup()
	check(not _config.is_empty(), "auction.json deve carregar")
	check(_rivals_data.get("rivals", []).size() >= 3, "Deve haver pelo menos 3 rivais")


func test_increment_grows_with_price() -> void:
	var a = _make_auction("musician", 1)
	check(a.increment_for(100) <= a.increment_for(1000), "O passo do lance deve crescer com o preço")
	check(a.increment_for(1000) <= a.increment_for(5000), "O passo do lance deve crescer com o preço")


func test_first_bid_is_start_price() -> void:
	var a = _make_auction("musician", 2)
	check_eq(a.next_bid(), int(_config["start_price"]), "O primeiro lance deve ser o preço inicial")
	check(a.player_bid(10000), "O jogador deve conseguir dar o primeiro lance")
	check_eq(a.leader, Auction.PLAYER, "O jogador deve liderar após o lance")
	check(not a.player_bid(10000), "O jogador não pode cobrir o próprio lance")


func test_player_cannot_bid_without_money() -> void:
	var a = _make_auction("musician", 3)
	check(not a.player_bid(int(_config["start_price"]) - 1), "Sem dinheiro para o lance, não pode dar lance")


func test_sold_after_quiet_ticks() -> void:
	# Rivais sem interesse nenhum: o lote vai para o jogador pelo preço inicial depois da contagem.
	_setup()
	var rivals := _make_rivals()
	for r in rivals:
		r.max_bid = 0
	var a = Auction.new(_config, rivals, 4)
	a.player_bid(10000)
	var last := {}
	for i in int(_config["quiet_ticks_to_sell"]):
		check(not a.finished, "Não pode vender antes da contagem terminar")
		last = a.tick()
	check(a.finished, "Deve vender depois da contagem")
	check_eq(last.get("type"), "sold", "O último evento deve ser a venda")
	check_eq(last.get("who"), Auction.PLAYER, "O lote deve ir para o jogador")
	check_eq(a.price, int(_config["start_price"]), "Preço deve ser o do lance do jogador")


func test_no_bids_no_sale() -> void:
	_setup()
	var rivals := _make_rivals()
	for r in rivals:
		r.max_bid = 0
	var a = Auction.new(_config, rivals, 5)
	var last: Dictionary = a.run_to_end()
	check_eq(last.get("type"), "no_sale", "Sem lances, o lote não é vendido")


func test_rivals_respect_limit_and_budget() -> void:
	_setup()
	var profiles: Array = _db.profiles.keys()
	for s in 400:
		var rivals := _make_rivals()
		var a = _make_auction(profiles[s % profiles.size()], s, rivals)
		var limits := {}
		for r in rivals:
			limits[r.id()] = r.max_bid
		a.run_to_end()
		if a.leader != "":
			check(a.price <= limits[a.leader], "Rival pagou acima do próprio limite na semente %d" % s)
		for r in rivals:
			check(r.budget_left >= 0, "Orçamento negativo para %s na semente %d" % [r.id(), s])


func test_same_seed_same_auction() -> void:
	var a = _make_auction("mechanic", 77)
	var b = _make_auction("mechanic", 77)
	a.run_to_end()
	b.run_to_end()
	check_eq(a.leader, b.leader, "Mesma semente deve dar o mesmo vencedor")
	check_eq(a.price, b.price, "Mesma semente deve dar o mesmo preço")


func test_specialist_estimates_better() -> void:
	# Duke conhece mecânicos: deve errar menos neles do que nos lotes de músico.
	_setup()
	var duke = null
	for r in _make_rivals():
		if r.id() == "duke":
			duke = r
	check(duke != null, "Duke deve existir em rivals.json")
	if duke == null:
		return
	var err_special := 0.0
	var err_other := 0.0
	for s in 300:
		var lot_m: Dictionary = _gen.generate("mechanic", s)
		duke.appraise(lot_m, _db.get_profile("mechanic"), s)
		err_special += absf(duke.estimate - lot_m["total_value"]) / float(lot_m["total_value"])
		var lot_o: Dictionary = _gen.generate("musician", s)
		duke.appraise(lot_o, _db.get_profile("musician"), s)
		err_other += absf(duke.estimate - lot_o["total_value"]) / float(lot_o["total_value"])
	check(err_special < err_other, "Especialista deve estimar melhor (%.2f vs %.2f)" % [err_special / 300.0, err_other / 300.0])


func test_tells_follow_interest() -> void:
	_setup()
	var threshold := int(_config["tell_high_bid"])
	for r in _make_rivals():
		r.max_bid = threshold
		check_eq(r.tell(threshold), r.data["tell_high"], "Interesse alto deve mostrar o sinal alto (%s)" % r.id())
		r.max_bid = 0
		check_eq(r.tell(threshold), r.data["tell_low"], "Sem interesse deve mostrar o sinal baixo (%s)" % r.id())


func test_auctioneer_pace_is_readable() -> void:
	# O Daniel achou o "dou-lhe uma" rápido demais: o ritmo mínimo fica travado aqui.
	_setup()
	check(float(_config["tick_seconds"]) >= 1.5, "Batida normal do leiloeiro rápida demais")
	check(float(_config["tick_seconds_hot"]) >= 1.0, "Batida acelerada rápida demais")
	check(float(_config["tick_seconds_hot"]) <= float(_config["tick_seconds"]), "O leiloeiro deve acelerar, não desacelerar")


func test_bid_limit_for_everyone() -> void:
	# Limite de lances por lote vale para todos: rivais e jogador.
	_setup()
	var limit := int(_config["max_bids_per_lot"])
	check(limit > 0, "max_bids_per_lot deve estar ligado em auction.json")
	var profiles: Array = _db.profiles.keys()
	for s in 300:
		var a = _make_auction(profiles[s % profiles.size()], s)
		for i in 1000:
			if a.finished:
				break
			if a.leader != Auction.PLAYER:
				a.player_bid(1000000)  # jogador teimoso: sempre o lance mínimo
			a.tick()
		for who in a.bids_used:
			check(int(a.bids_used[who]) <= limit, "%s passou do limite de lances na semente %d" % [who, s])


func test_player_stops_at_limit_and_token_adds_one() -> void:
	_setup()
	var rivals := _make_rivals()
	for r in rivals:
		r.max_bid = 0
	var a = Auction.new(_config, rivals, 11)
	var limit := int(_config["max_bids_per_lot"])
	for i in limit:
		a.leader = ""  # simula um rival cobrindo, para o jogador poder dar lance de novo
		check(a.player_bid(1000000), "Lance %d deveria ser aceito" % (i + 1))
	a.leader = ""
	check_eq(a.bids_left(Auction.PLAYER), 0, "Depois do limite não sobra lance")
	check(not a.player_bid(1000000), "Não pode dar lance além do limite")
	a.add_player_extra_bid()
	check(a.player_bid(1000000), "A ficha de lance extra deve liberar mais um lance")


func test_player_chooses_amount() -> void:
	var a = _make_auction("musician", 12)
	var minimum: int = a.next_bid()
	check(not a.player_bid(1000000, minimum - 1), "Lance abaixo do mínimo deve ser recusado")
	check(not a.player_bid(500, 600), "Lance acima do dinheiro deve ser recusado")
	check(a.player_bid(1000000, 777), "Lance de valor escolhido deve ser aceito")
	check_eq(a.price, 777, "O preço deve ser o valor escolhido pelo jogador")


func test_rival_jumps_never_pass_limit() -> void:
	_setup()
	var profiles: Array = _db.profiles.keys()
	for s in 300:
		var rivals := _make_rivals()
		var a = _make_auction(profiles[s % profiles.size()], s, rivals)
		var limits := {}
		for r in rivals:
			limits[r.id()] = r.max_bid
		a.run_to_end()
		for ev in a.history:
			if ev["type"] == "bid" and limits.has(ev["who"]):
				check(int(ev["amount"]) <= int(limits[ev["who"]]), "Rival pulou acima do limite na semente %d" % s)


func test_quick_bids_raise_price() -> void:
	# Botões de lance rápido: +10%, +25%, +50% sobre o preço atual, nunca abaixo do mínimo.
	_setup()
	var rivals := _make_rivals()
	for r in rivals:
		r.max_bid = 0
	var a = Auction.new(_config, rivals, 21)
	check(a.quick_bid_amount(0.1) >= a.next_bid(), "Sem lances, o lance rápido parte do preço inicial")
	a.player_bid(100000, 1000)
	a.leader = "earl"  # simula um rival na frente com US$ 1.000
	check_eq(a.quick_bid_amount(0.1), 1100, "+10% de US$ 1.000")
	check_eq(a.quick_bid_amount(0.25), 1250, "+25% de US$ 1.000")
	check_eq(a.quick_bid_amount(0.5), 1500, "+50% de US$ 1.000")
	a.price = 1010
	check_eq(a.quick_bid_amount(0.1), 1150, "Arredonda para cima no passo do leilão")
	var last := 0
	for raise in _config["quick_bid_raises"]:
		var amount: int = a.quick_bid_amount(float(raise))
		check(amount > last, "Cada botão deve dar um lance maior que o anterior")
		check(amount >= a.next_bid(), "Lance rápido nunca abaixo do mínimo")
		last = amount


func test_custom_bid_pause_is_short() -> void:
	# Digitar um valor pausa o leilão, mas só por alguns segundos.
	_setup()
	var seconds := float(_config["custom_bid_seconds"])
	check(seconds >= 3.0 and seconds <= 10.0, "Pausa para digitar fora da faixa: %.1f" % seconds)
