extends "res://tests/test_base.gd"
## Testes da geração de lotes ("sorte com lógica").

const ItemDB := preload("res://scripts/core/item_db.gd")
const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")


func _make_generator():
	var db = ItemDB.new()
	var ok: bool = db.load_from()
	check(ok, "O banco de itens deveria carregar")
	return LotGenerator.new(db)


func test_data_loads() -> void:
	var db = ItemDB.new()
	check(db.load_from(), "items.json e owner_profiles.json devem carregar")
	check(db.items.size() > 0, "Deve haver itens")
	check(db.profiles.has("musician"), "Deve haver o perfil 'musician'")


func test_same_seed_same_lot() -> void:
	var gen = _make_generator()
	var a: Dictionary = gen.generate("musician", 12345)
	var b: Dictionary = gen.generate("musician", 12345)
	check_eq(a["total_value"], b["total_value"], "Mesma semente deve gerar o mesmo valor total")
	check_eq(a["items"].size(), b["items"].size(), "Mesma semente deve gerar a mesma quantidade de itens")


func test_item_count_respects_profile() -> void:
	var gen = _make_generator()
	for s in 200:
		var lot: Dictionary = gen.generate("mechanic", s)
		check(lot["items"].size() >= 6 and lot["items"].size() <= 12, "Quantidade fora do perfil na semente %d" % s)


func test_value_floor_never_empty() -> void:
	var gen = _make_generator()
	for s in 500:
		var lot: Dictionary = gen.generate("toy_collector", s, null, 50)
		var best := 0
		for item in lot["items"]:
			best = max(best, int(item["base_value"]))
		check(best >= 50, "Lote sem item de pelo menos 50 na semente %d" % s)


func test_lots_match_owner_profile() -> void:
	# Pelo menos 40% dos itens de um lote de músico devem ser de músico (o perfil pede 60%).
	var gen = _make_generator()
	var themed := 0
	var total := 0
	for s in 300:
		var lot: Dictionary = gen.generate("musician", s)
		for item in lot["items"]:
			total += 1
			if "musician" in item["tags"]:
				themed += 1
	var share := float(themed) / float(total)
	check(share >= 0.4, "Itens temáticos abaixo do esperado: %.2f" % share)


func test_pity_grows_and_resets() -> void:
	var luck = LuckState.new()
	luck.register_lot(false)
	luck.register_lot(false)
	check(luck.pity_bonus > 0.0, "A proteção deve crescer após lotes sem sorte")
	check_eq(luck.dry_streak, 2, "A sequência sem sorte deve contar 2")
	luck.register_lot(true)
	check_eq(luck.pity_bonus, 0.0, "A proteção deve zerar após um item raro")
	for i in 100:
		luck.register_lot(false)
	check(luck.pity_bonus <= LuckState.PITY_MAX, "A proteção não pode passar do teto")


func test_pity_increases_rare_rate() -> void:
	var gen = _make_generator()
	var LuckStateMax = LuckState.new()
	var rare_without := 0
	var rare_with := 0
	for s in 1000:
		var a: Dictionary = gen.generate("musician", s)
		if a["has_rare_or_better"]:
			rare_without += 1
		LuckStateMax.pity_bonus = LuckState.PITY_MAX
		var b: Dictionary = gen.generate("musician", s, LuckStateMax)
		if b["has_rare_or_better"]:
			rare_with += 1
	check(rare_with > rare_without, "Com proteção máxima deve sair mais raro (%d vs %d)" % [rare_with, rare_without])


func test_item_ids_are_unique() -> void:
	# O id vira o nome do arquivo da imagem: dois itens com o mesmo id dividiriam a mesma imagem.
	var db = ItemDB.new()
	db.load_from()
	var seen := {}
	for item in db.items:
		check(not seen.has(item["id"]), "Id de item repetido: %s" % item["id"])
		seen[item["id"]] = true


func test_every_profile_has_variety() -> void:
	# Cada perfil precisa de itens próprios suficientes para os lotes não repetirem tudo,
	# e de pelo menos um épico, para a raridade alta ter cara de dono.
	var db = ItemDB.new()
	db.load_from()
	for profile_id in db.profiles:
		for tag in db.get_profile(profile_id)["tags"]:
			var commons := 0
			var has_epic := false
			for item in db.items_with_tag(tag):
				if item["rarity"] == "common":
					commons += 1
				if item["rarity"] == "epic":
					has_epic = true
			check(commons >= 5, "Perfil %s tem só %d itens comuns próprios" % [profile_id, commons])
			check(has_epic, "Perfil %s não tem item épico" % profile_id)
	var generic_commons := 0
	for item in db.items_with_tag("generic"):
		if item["rarity"] == "common":
			generic_commons += 1
	check(generic_commons >= 8, "Poucos itens genéricos comuns: %d" % generic_commons)
