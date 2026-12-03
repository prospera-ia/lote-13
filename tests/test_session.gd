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
	check_eq(s.money, 1000000 - paid + int(lot["total_value"]), "Os itens devem ser vendidos pelo valor do lote (provisório)")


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
