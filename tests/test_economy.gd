extends "res://tests/test_base.gd"
## Simulador de economia: gera milhares de lotes e confere se os números continuam saudáveis.
## Se uma mudança de dados quebrar o equilíbrio (como o nerf que derrubou o Storage Hunter),
## este teste falha antes de a versão sair.

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")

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
