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
