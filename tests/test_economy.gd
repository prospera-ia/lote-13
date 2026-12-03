extends "res://tests/test_base.gd"
## Simulador de economia: gera milhares de lotes e confere se os números continuam saudáveis.
## Se uma mudança de dados quebrar o equilíbrio (como o nerf que derrubou o Storage Hunter),
## este teste falha antes de a versão sair.

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")
const Auction := preload("res://scripts/core/auction.gd")

const SIMULATED_LOTS := 5000
const LEGENDARY_MIN_RATE := 0.005  # pelo menos 1 lote com lendário a cada 200, em média
const RARE_LOT_MIN_RATE := 0.30    # pelo menos 30% dos lotes com algo raro ou melhor


func test_economy_rates() -> void:
	var db = ItemDB.new()
	check(db.load_from(), "Dados devem carregar")
	var gen = LotGenerator.new(db)
	var luck = LuckState.new()
	var profiles: Array = db.profiles.keys()
	var lots_with_rare := 0
	var lots_with_legendary := 0
	var total_value := 0
	var longest_dry := 0
	for s in SIMULATED_LOTS:
		var lot: Dictionary = gen.generate(profiles[s % profiles.size()], s, luck)
		total_value += int(lot["total_value"])
		if lot["has_rare_or_better"]:
			lots_with_rare += 1
		for item in lot["items"]:
			if item["rarity"] == "legendary":
				lots_with_legendary += 1
				break
		longest_dry = max(longest_dry, luck.dry_streak)
	var rare_rate := float(lots_with_rare) / SIMULATED_LOTS
	var legendary_rate := float(lots_with_legendary) / SIMULATED_LOTS
	print("  Economia: valor médio por lote = %.0f | lotes com raro+ = %.1f%% | lotes com lendário = %.2f%% | maior seca = %d" % [
		float(total_value) / SIMULATED_LOTS, rare_rate * 100.0, legendary_rate * 100.0, longest_dry])
	check(rare_rate >= RARE_LOT_MIN_RATE, "Poucos lotes com raro+: %.2f" % rare_rate)
	check(legendary_rate >= LEGENDARY_MIN_RATE, "Lendários raros demais: %.4f" % legendary_rate)
	check(longest_dry <= 8, "Sequência sem sorte longa demais: %d lotes" % longest_dry)


## Joga SIM_DAYS dias com um jogador que dá lance até limit_factor x valor real do lote.
## Retorna {profit_per_lot_won, win_rate, rival_price_ratio, sold_rate}.
func _simulate_player(limit_factor: float, seed_value: int) -> Dictionary:
	const SIM_DAYS := 150
	var db = ItemDB.new()
	db.load_from()
	var s = GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		JsonData.read("res://data/rarities.json"), seed_value)
	s.money = 1000000000  # mede a margem por lote, sem o jogador ficar sem dinheiro
	var lots := 0
	var won := 0
	var profit := 0
	var losses := 0
	var sold := 0
	var rival_paid := 0
	var rival_value := 0
	for d in SIM_DAYS:
		while not s.is_day_over():
			var lot: Dictionary = s.prepare_lot()
			var limit := int(lot["total_value"] * limit_factor)
			var a = s.start_auction()
			while not a.finished:
				if a.leader != Auction.PLAYER and a.next_bid() <= limit:
					a.player_bid(s.money, _player_amount(a, limit))
				a.tick()
			lots += 1
			if a.leader != "":
				sold += 1
			if s.player_won():
				won += 1
				profit += int(lot["total_value"]) - a.price
				if a.price > int(lot["total_value"]):
					losses += 1
			elif a.leader != "":
				rival_paid += a.price
				rival_value += int(lot["total_value"])
			s.settle_auction()
			s.advance_lot()
		s.start_next_day()
	return {
		"profit_per_lot_won": float(profit) / maxf(won, 1),
		"win_rate": float(won) / lots,
		"loss_rate": float(losses) / maxf(won, 1),
		"rival_price_ratio": float(rival_paid) / maxf(rival_value, 1),
		"sold_rate": float(sold) / lots,
	}


## Com lances contados, o jogador simulado divide a distância até o limite pelos lances que restam.
func _player_amount(a, limit: int) -> int:
	var minimum: int = a.next_bid()
	var left: int = a.bids_left(Auction.PLAYER)
	var step: int = a.increment_for(minimum)
	var jump := float(limit - minimum) / float(maxi(left, 1))
	return clampi(minimum + int(jump / step) * step, minimum, limit)


func test_auction_economy() -> void:
	# Quem não participa: rivais pagam menos do que o lote vale (eles também querem lucro).
	var idle: Dictionary = _simulate_player(0.0, 1)
	# Jogador atento: dá lance até 80% do valor real (representa quem lê bem as pistas).
	var smart: Dictionary = _simulate_player(0.8, 2)
	# Jogador afoito: paga até 150% do valor. Precisa ser possível perder dinheiro.
	var reckless: Dictionary = _simulate_player(1.5, 3)
	print("  Leilão: rivais pagam %.0f%% do valor | lotes vendidos %.0f%%" % [idle["rival_price_ratio"] * 100.0, idle["sold_rate"] * 100.0])
	print("  Leilão: jogador atento ganha %.0f%% dos lotes, lucro médio US$ %.0f | afoito ganha %.0f%%, lucro médio US$ %.0f, prejuízo em %.0f%% dos lotes" % [
		smart["win_rate"] * 100.0, smart["profit_per_lot_won"], reckless["win_rate"] * 100.0, reckless["profit_per_lot_won"],
		reckless["loss_rate"] * 100.0])
	check(idle["rival_price_ratio"] > 0.3 and idle["rival_price_ratio"] < 0.9, "Rivais pagando fora da faixa saudável: %.2f" % idle["rival_price_ratio"])
	check(idle["sold_rate"] > 0.8, "Lotes demais sem lance: %.2f" % idle["sold_rate"])
	check(smart["win_rate"] > 0.25, "Jogador atento ganha poucos leilões: %.2f" % smart["win_rate"])
	check(smart["profit_per_lot_won"] > 0.0, "Jogador atento deveria lucrar em média")
	check(reckless["profit_per_lot_won"] < smart["profit_per_lot_won"], "Pagar demais deveria render menos lucro")
	check(reckless["loss_rate"] > 0.05, "Deveria ser possível perder dinheiro num lance ruim: %.2f" % reckless["loss_rate"])


## Joga uma campanha de WEEKS semanas com o ciclo completo (leilão, oficina, loja, dívida), com dinheiro real.
## bid_factor: até quanto do valor real do lote o robô paga. use_workshop: se ele restaura itens.
## Retorna {weeks_paid, weeks, final_money, stock_value, sales_per_day, workshop_gain_per_day, profit_per_week}.
## trip = cidade para onde o robô viaja assim que a passagem couber (fica trip_days dias e volta).
func _simulate_campaign(bid_factor: float, use_workshop: bool, seed_value: int, trip: String = "", trip_days: int = 7) -> Dictionary:
	const WEEKS := 10
	var db = ItemDB.new()
	db.load_from()
	var s = GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		JsonData.read("res://data/rarities.json"), seed_value)
	var weeks_paid := 0
	var total_sales := 0
	var workshop_gain := 0
	var debt_paid := 0
	var first_week_paid := false
	var weekly: Array = []  ## dinheiro + estoque no fim de cada domingo
	var trip_day := -1  ## dia em que o robô viajou
	var travel_spent := 0
	var days: int = WEEKS * s.debt.days_per_week()
	for d in days:
		# Manhã: leilões
		while not s.is_day_over():
			if s.money < int(s.config["start_price"]):
				s.skip_rest_of_auctions()
				break
			var lot: Dictionary = s.prepare_lot()
			var limit := int(lot["total_value"] * bid_factor)
			var a = s.start_auction()
			if a.is_sealed():
				# Envelope: escreve um pouco abaixo do limite (paga o que escreveu, então não vai até o fim).
				var envelope := mini(int(limit * 0.8 / 10) * 10, s.money)
				a.player_submit(s.money, envelope if envelope >= a.min_bid() else 0)
			while not a.finished:
				if a.leader != Auction.PLAYER and a.next_bid() <= limit:
					a.player_bid(s.money, _player_amount(a, limit))
				a.tick()
			s.settle_auction()
			if s.player_won():
				s.open_lot()
			s.advance_lot()
		# Tarde: oficina (o que mais valoriza por hora primeiro)
		if use_workshop:
			workshop_gain += _robot_workshop(s)
		s.fill_display()
		s.sell_junk()
		# Loja
		s.open_shop()
		while s.shop_has_customers():
			var ev: Dictionary = s.shop_next()
			if ev.get("type", "") == "offer":
				s.shop_answer_offer(int(ev["offer"]) >= int(s.value_of(ev["entry"]) * 0.85))
		# Domingo sem dinheiro: o robô vende no penhor o que estiver fora da vitrine, do mais caro ao mais barato.
		if s.debt.is_due(s.day) and s.money < s.debt.amount_due():
			var extra: Array = s.inventory.filter(func(e): return not e["on_display"])
			extra.sort_custom(func(x, y): return s.value_of(x) > s.value_of(y))
			for e in extra:
				if s.money >= s.debt.amount_due():
					break
				s.pawn(e)
		var summary: Dictionary = s.close_day()
		travel_spent += int(summary["lodging"])
		total_sales += int(summary["sales"])
		if not summary["debt"].is_empty():
			debt_paid += int(summary["debt"]["paid"])
			if not summary["debt"]["missed"]:
				weeks_paid += 1
				if s.day == s.debt.days_per_week():
					first_week_paid = true
		if s.day % s.debt.days_per_week() == 0:
			var worth: int = s.money
			for e in s.inventory:
				worth += s.value_of(e)
			weekly.append(worth)
		# Noite: viagem. Só vai com folga para a próxima parcela; volta depois de trip_days.
		if trip != "":
			if trip_day < 0 and s.travel.is_home() and s.money >= s.ticket_price(trip) + s.debt.amount_due() + 2000:
				travel_spent += s.ticket_price(trip)
				s.travel_to(trip)
				trip_day = s.day
			elif not s.travel.is_home() and s.day - trip_day >= trip_days:
				s.travel_to(s.travel.home_id())
		s.start_next_day()
	var stock := 0
	for e in s.inventory:
		stock += s.value_of(e)
	var start := int(s.config["start_money"])
	return {
		"weeks_paid": weeks_paid, "weeks": WEEKS, "first_week_paid": first_week_paid, "debt_left": s.debt.remaining, "weekly": weekly, "final_money": s.money, "stock_value": stock,
		"sales_per_day": float(total_sales) / days, "workshop_gain_per_day": float(workshop_gain) / days,
		"profit_per_week": float(s.money + stock + debt_paid - start) / WEEKS,
		"trip_day": trip_day, "travel_spent": travel_spent,
	}


## Robô da oficina: aplica as ações que mais valorizam por hora, enquanto houver horas e lucro.
## Retorna quanto o estoque valorizou, já descontado o material.
func _robot_workshop(s) -> int:
	var gain := 0
	while true:
		var best: Dictionary = {}
		var best_rate := 0.0
		for e in s.inventory:
			for action_id in s.workshop.actions_for(e):
				if not s.workshop.can_apply(e, action_id, s.money):
					continue
				var info: Dictionary = s.workshop.action_info(action_id)
				var to_value := roundi(float(e["item"]["base_value"]) * float(s.workshop.config["conditions"][info["to"]]["mult"]))
				var expected: float = (to_value - s.value_of(e)) * float(info["chance"]) - s.workshop.action_cost(e, action_id)
				var rate: float = expected / float(info["hours"])
				if rate > best_rate:
					best_rate = rate
					best = {"entry": e, "action": action_id}
		if best.is_empty():
			return gain
		var r: Dictionary = s.workshop_apply(best["entry"], best["action"])
		gain += int(r["value_after"]) - int(r["value_before"]) - int(r["cost"])
	return gain


## Campanha de 10 semanas com dinheiro de verdade e a dívida do tio Ray.
## Os robôs sabem o valor real do lote (um jogador humano erra mais), por isso as metas são folgadas.
func test_campaign_economy() -> void:
	var smart: Dictionary = _simulate_campaign(0.8, true, 21)       # lê bem as pistas e usa a oficina
	var lazy: Dictionary = _simulate_campaign(0.6, false, 21)       # paga com cuidado, mas ignora a oficina
	var with_shop: Dictionary = _simulate_campaign(0.6, true, 21)   # mesmo lance, usando a oficina
	var idle: Dictionary = _simulate_campaign(0.0, false, 24)       # nunca dá lance
	for pair in [["atento", smart], ["sem oficina", lazy], ["cuidadoso com oficina", with_shop], ["parado", idle]]:
		var r: Dictionary = pair[1]
		print("  Campanha (%s): pagou %d/%d parcelas em dia (1ª semana: %s) | dívida restante US$ %d | lucro por semana US$ %.0f | vendas por dia US$ %.0f | oficina rende US$ %.0f por dia | fim: caixa US$ %d + estoque US$ %d" % [
			pair[0], r["weeks_paid"], r["weeks"], "sim" if r["first_week_paid"] else "não", r["debt_left"], r["profit_per_week"],
			r["sales_per_day"], r["workshop_gain_per_day"], r["final_money"], r["stock_value"]])
	check(smart["first_week_paid"], "A primeira parcela precisa ser possível para quem joga bem")
	check_eq(smart["weeks_paid"], smart["weeks"], "Quem joga bem deveria pagar todas as parcelas")
	check(lazy["weeks_paid"] >= 7, "Sem oficina ainda dá para pagar a maioria das parcelas: %d" % lazy["weeks_paid"])
	check(with_shop["weekly"][-1] > lazy["weekly"][-1], "Usar a oficina precisa render mais do que ignorá-la")
	check(idle["weeks_paid"] <= 2, "Sem comprar nada, a dívida precisa apertar: pagou %d" % idle["weeks_paid"])
	check(idle["debt_left"] > 0, "Sem comprar nada, não dá para quitar a dívida")


## Viagens: a primeira passagem precisa de umas 2 semanas de jogo, e viajar não pode ser
## nem obrigatório nem um atalho (rende parecido com ficar em casa, por caminhos diferentes).
func test_travel_economy() -> void:
	var home: Dictionary = _simulate_campaign(0.8, true, 21)
	for city in ["rio", "bangkok"]:
		var trip: Dictionary = _simulate_campaign(0.8, true, 21, city)
		print("  Viagem (%s): o atento viajou no dia %d | gastou US$ %d com passagem e hotel | pagou %d/%d parcelas | fim: US$ %d (em casa: US$ %d)" % [
			city, trip["trip_day"], trip["travel_spent"], trip["weeks_paid"], trip["weeks"],
			trip["weekly"][-1], home["weekly"][-1]])
		# O robô atento sabe o valor real dos lotes (é o teto do que um jogador consegue):
		# nem ele pode viajar na primeira semana; um jogador comum leva umas 2 semanas.
		check(trip["trip_day"] > 7, "A passagem para %s cabe já na primeira semana (dia %d)" % [city, trip["trip_day"]])
		var casual: Dictionary = _simulate_campaign(0.6, false, 21, city)
		check(casual["trip_day"] < 0 or casual["trip_day"] >= 12, "Jogador comum viaja para %s cedo demais (dia %d)" % [city, casual["trip_day"]])
		check(trip["trip_day"] > 0 and trip["trip_day"] <= 28, "A viagem para %s precisa caber até a semana 4 (dia %d)" % [city, trip["trip_day"]])
		check(trip["weeks_paid"] >= home["weeks_paid"] - 1, "Viajar não pode quebrar o jogador em %s" % city)
		var ratio := float(trip["weekly"][-1]) / float(home["weekly"][-1])
		check(ratio > 0.6 and ratio < 1.6, "Viajar para %s rende fora da faixa: %.2f do que ficar em casa" % [city, ratio])
