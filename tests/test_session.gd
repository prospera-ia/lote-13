extends "res://tests/test_base.gd"
## Testes do ciclo do dia: espiar, leiloar, abrir e passar para o próximo lote.

const ItemDB := preload("res://scripts/core/item_db.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")
const Auction := preload("res://scripts/core/auction.gd")


func _make_session(seed_value: int = 1):
	var db = ItemDB.new()
	db.load_from()
	return GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		JsonData.read("res://data/rarities.json"), seed_value)


## Faz o jogador ganhar: dá lance sempre que perder a liderança.
func _win_auction(session) -> void:
	var a = session.start_auction()
	for i in 1000:
		if a.finished:
			break
		if a.leader != Auction.PLAYER:
			# Um lance bem acima do limite de qualquer rival: com lances contados, ir de mínimo em mínimo não garante a vitória.
			a.player_bid(10000000, a.next_bid() + 1000000)
		a.tick()


func test_same_seed_same_day() -> void:
	var a = _make_session(5)
	var b = _make_session(5)
	check_eq(a.prepare_lot()["total_value"], b.prepare_lot()["total_value"], "Mesma partida deve gerar o mesmo lote")


func test_peek_shows_real_items_and_tells() -> void:
	var s = _make_session(6)
	var lot: Dictionary = s.prepare_lot()
	check_eq(lot["visible_items"].size(), 2, "A espiada deve mostrar 2 itens")
	for item in lot["visible_items"]:
		check(item in lot["items"], "Item visto pela porta deve estar no lote")
	check_eq(lot["tells"].size(), s.rivals.size(), "Cada rival deve dar um sinal")
	check(not lot["hints"].is_empty(), "Deve haver pistas do dono")


func test_buying_and_opening_moves_money() -> void:
	var s = _make_session(7)
	s.money = 1000000
	var lot: Dictionary = s.prepare_lot()
	_win_auction(s)
	check(s.player_won(), "O jogador deveria ter ganhado")
	var paid: int = s.auction.price
	s.settle_auction()
	check_eq(s.money, 1000000 - paid, "O lance deve sair do dinheiro do jogador")
	var steps: Array = s.open_lot()
	check_eq(steps.size(), lot["items"].size(), "A abertura deve mostrar todos os itens")
	check_eq(s.money, 1000000 - paid, "Abrir não vende nada: o dinheiro só entra na venda")
	check_eq(s.inventory.size(), lot["items"].size(), "Todos os itens abertos vão para o estoque")
	for step in steps:
		check(step["entry"] in s.inventory, "Cada passo da abertura aponta para o item no estoque")


func test_luck_counts_only_opened_lots() -> void:
	var s = _make_session(8)
	for i in 4:
		s.prepare_lot()
		var a = s.start_auction()
		a.run_to_end()  # o jogador não participa
		s.settle_auction()
		s.advance_lot()
	check_eq(s.luck.dry_streak, 0, "Lotes que o jogador não abriu não mexem na proteção contra azar")


func test_day_ends_and_rivals_recover_budget() -> void:
	var s = _make_session(9)
	var per_day := int(s.config["lots_per_day"])
	for i in per_day:
		check(not s.is_day_over(), "O dia não deve acabar antes do lote %d" % (i + 1))
		s.prepare_lot()
		s.start_auction().run_to_end()
		s.settle_auction()
		s.advance_lot()
	check(s.is_day_over(), "O dia deve acabar depois de %d lotes" % per_day)
	s.start_next_day()
	check_eq(s.day, 2, "Deve começar o dia 2")
	var share := float(s.config["rival_min_cash_share"])
	for r in s.rivals:
		var daily := mini(int(r.data["budget"]), s.rival_budget_cap())
		check(r.budget_left <= daily, "%s não pode gastar acima do teto do dia" % r.id())
		check(r.budget_left >= roundi(daily * share), "%s precisa começar o dia com o caixa mínimo" % r.id())


func test_rivals_start_with_player_money() -> void:
	var s = _make_session(11)
	var start := int(s.config["start_money"])
	# Semana 1: nenhum rival tem mais dinheiro que o jogador, e nenhum lote sai mais caro que isso.
	for i in 40:
		s.lot_index = 0
		s.prepare_lot()
		var a = s.start_auction()
		a.run_to_end()
		check(a.price <= start, "Na semana 1 um rival pagou US$ %d, acima dos US$ %d do jogador" % [a.price, start])
		s.settle_auction()
		s.start_next_day()
		s.day = 1  # fica na semana 1 para testar vários lotes
		s._reset_rivals()
	for r in s.rivals:
		check(r.budget_left <= start, "%s começa com mais dinheiro que o jogador" % r.id())
	# Os rivais ficam mais ricos com as semanas e, depois da lista de tetos, usam o próprio orçamento.
	var caps: Array = s.config["rival_budget_cap_by_week"]
	var last_cap := 0
	for w in caps.size():
		s.day = w * 7 + 1
		check(s.rival_budget_cap() > last_cap, "O teto dos rivais deve subir na semana %d" % (w + 1))
		last_cap = s.rival_budget_cap()
	s.day = caps.size() * 7 + 1
	s._reset_rivals()
	check_eq(s.rival_budget_cap(), -1, "Depois das semanas da lista não há mais teto")
	for r in s.rivals:
		check(r.budget_left >= roundi(int(r.data["budget"]) * float(s.config["rival_min_cash_share"])),
			"%s deve ficar mais rico mais tarde (caixa mínimo sobe com o orçamento dele)" % r.id())


## Rival tem caixa de verdade: o que gasta num lote só volta aos poucos, quando ele revende.
func test_rival_cash_drains_and_comes_back_slowly() -> void:
	var s = _make_session(12)
	var start := int(s.config["start_money"])
	var r = s.rivals[0]
	check_eq(r.wallet, start, "O caixa do rival começa igual ao do jogador")
	r.pay(1500)
	r.resell_later(3000, float(s.config["rival_resale_rate"]))
	s.start_next_day()
	var floor_cash := roundi(start * float(s.config["rival_min_cash_share"]))
	check(r.budget_left < start, "Quem gastou ontem não volta com o caixa cheio: %d" % r.budget_left)
	check(r.budget_left >= floor_cash, "O caixa nunca começa o dia abaixo do mínimo")
	var expected_resale := roundi(3000 * float(s.config["rival_resale_rate"]))
	check(r.pending > 0 and r.pending < expected_resale, "A revenda entra aos poucos, não toda de uma vez")
	for i in 20:
		s.day = 1  # fica na semana 1, para o caixa mínimo não subir no meio do teste
		s.start_next_day()
	check_eq(r.pending, 0, "Depois de alguns dias a revenda inteira já entrou no caixa")
	check(r.wallet >= start - 1500 + expected_resale, "O caixa recebe toda a revenda (e o mínimo do dia pode completar): %d" % r.wallet)


func test_extra_bid_token_is_rare_and_capped() -> void:
	var s = _make_session(10)
	var found := 0
	for i in 2000:
		s.lot_seed = i
		s.extra_bid_tokens = 0
		if s.roll_extra_bid_token():
			found += 1
	var rate := float(found) / 2000.0
	var expected := float(s.config["extra_bid_token_chance"])
	check(absf(rate - expected) < 0.03, "Taxa de fichas longe do esperado: %.3f" % rate)
	check(rate < 0.2, "Ficha de lance extra deveria ser rara: %.3f" % rate)
	s.extra_bid_tokens = int(s.config["extra_bid_token_max"])
	for i in 200:
		s.lot_seed = i
		s.roll_extra_bid_token()
	check_eq(s.extra_bid_tokens, int(s.config["extra_bid_token_max"]), "Não pode guardar mais fichas que o máximo")


func test_using_token_needs_token_and_auction() -> void:
	var s = _make_session(12)
	s.prepare_lot()
	s.start_auction()
	check(not s.use_extra_bid_token(), "Sem ficha não dá para usar")
	s.extra_bid_tokens = 1
	check(s.use_extra_bid_token(), "Com ficha e leilão aberto deve funcionar")
	check_eq(s.extra_bid_tokens, 0, "A ficha deve ser gasta")
	check_eq(s.auction.player_extra_bids, 1, "O leilão deve dar um lance a mais ao jogador")


func test_opened_conditions_are_deterministic() -> void:
	var conds: Array = []
	for run in 2:
		var s = _make_session(11)
		s.money = 1000000
		s.prepare_lot()
		_win_auction(s)
		s.settle_auction()
		var c: Array = []
		for step in s.open_lot():
			c.append(step["entry"]["condition"])
		conds.append(c)
	check_eq(conds[0], conds[1], "Mesma semente deve dar o mesmo estado de conservação aos itens")


func test_shop_sells_and_pays() -> void:
	var s = _make_session(12)
	s.money = 1000000
	s.prepare_lot()
	_win_auction(s)
	s.settle_auction()
	s.open_lot()
	s.fill_display()
	check(s.displayed().size() > 0, "A vitrine deve receber itens")
	var before: int = s.money
	var sold := 0
	s.open_shop()
	while s.shop_has_customers():
		var ev: Dictionary = s.shop_next()
		if ev.get("type", "") == "sale":
			sold += int(ev["price"])
		elif ev.get("type", "") == "offer":
			var answer: Dictionary = s.shop_answer_offer(true)
			sold += int(answer["offer"])
	check_eq(s.money, before + sold, "Cada venda deve entrar no caixa pelo preço combinado")
	check_eq(s.day_stats["sales"], sold, "O resumo do dia deve somar as vendas")


func test_display_respects_slots() -> void:
	var s = _make_session(13)
	for i in 30:
		s.inventory.append({"uid": 1000 + i, "item": s.db.items[i % s.db.items.size()], "condition": "good",
			"price": 10, "on_display": false, "polish_tried": false})
	s.fill_display()
	var slots := int(s.shop.config["display_slots"])
	check_eq(s.displayed().size(), slots, "A vitrine não pode passar do número de lugares")
	var outside: Dictionary = s.inventory.filter(func(e): return not e["on_display"])[0]
	check(not s.set_on_display(outside, true), "Com a vitrine cheia, não dá para expor mais")


func test_junk_goes_to_scrapyard() -> void:
	var s = _make_session(14)
	var common: Dictionary = s.db.items.filter(func(i): return i["rarity"] == "common")[0]
	var rare: Dictionary = s.db.items.filter(func(i): return i["rarity"] == "rare")[0]
	s.inventory.append({"uid": 1, "item": common, "condition": "good", "price": 10, "on_display": false, "polish_tried": false})
	s.inventory.append({"uid": 2, "item": rare, "condition": "good", "price": 10, "on_display": false, "polish_tried": false})
	var before: int = s.money
	var result: Dictionary = s.sell_junk()
	check_eq(result["count"], 1, "Só os comuns vão para o ferro-velho")
	check_eq(s.inventory.size(), 1, "O raro fica no estoque")
	check_eq(s.money, before + result["total"], "O ferro-velho paga na hora")


func test_sunday_charges_debt() -> void:
	var s = _make_session(15)
	s.money = 100000
	for d in 6:
		var summary: Dictionary = s.close_day()
		check(summary["debt"].is_empty(), "A dívida não vence antes de domingo (dia %d)" % s.day)
		s.start_next_day()
	var installment: int = s.debt.installment()
	var sunday: Dictionary = s.close_day()
	check_eq(int(sunday["debt"].get("paid", 0)), installment, "No domingo a parcela é paga")
	check_eq(s.money, 100000 - installment, "A parcela sai do caixa")


func test_broke_only_without_stock() -> void:
	var s = _make_session(16)
	s.money = 0
	s.inventory.append({"uid": 1, "item": s.db.items[0], "condition": "good", "price": 10, "on_display": false, "polish_tried": false})
	check(not s.is_broke(), "Quem tem estoque ainda pode vender e continuar")
	s.inventory.clear()
	check(s.is_broke(), "Sem dinheiro e sem estoque, acabou")
