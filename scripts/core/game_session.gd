extends RefCounted
## Estado de uma partida do protótipo: dinheiro, dia, lote atual e rivais.
## Ciclo: preparar lote (espiar) -> leilão -> se o jogador ganhou, abrir -> próximo lote.
## Provisório: ao abrir, os itens são vendidos na hora pelo valor de mercado
## (a loja e a avaliação são de outra frente).

const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")
const Rival := preload("res://scripts/core/rival.gd")
const Auction := preload("res://scripts/core/auction.gd")
const Reveal := preload("res://scripts/core/reveal.gd")

var config: Dictionary
var db
var generator
var reveal
var luck = LuckState.new()
var rivals: Array = []
var run_seed: int

var money: int = 0
var day: int = 1
var lot_index: int = 0  ## posição do lote no dia (0 a lots_per_day - 1)

var lot: Dictionary = {}  ## lote atual, com campos extras da espiada
var lot_seed: int = 0
var auction
var day_log: Array = []  ## um resumo por lote do dia
var extra_bid_tokens: int = 0  ## fichas de lance extra guardadas pelo jogador


func _init(item_db, auction_config: Dictionary, rivals_data: Dictionary, rarities_config: Dictionary, seed_value: int) -> void:
	db = item_db
	config = auction_config
	generator = LotGenerator.new(db)
	reveal = Reveal.new(rarities_config)
	run_seed = seed_value
	money = int(config["start_money"])
	for r in rivals_data.get("rivals", []):
		rivals.append(Rival.new(r))
	_reset_rivals()


## Gera o próximo depósito e o que dá para ver da porta. Os rivais já formam a opinião deles.
func prepare_lot() -> Dictionary:
	lot_seed = hash("%d:%d:%d" % [run_seed, day, lot_index])
	var rng := RandomNumberGenerator.new()
	rng.seed = lot_seed
	var profile_ids: Array = db.profiles.keys()
	profile_ids.sort()
	var profile_id: String = profile_ids[rng.randi() % profile_ids.size()]
	# A proteção contra azar entra no sorteio, mas só conta lotes que o jogador abre de fato:
	# por isso o gerador recebe uma cópia, e o estado real só muda em open_lot().
	var luck_copy = LuckState.new()
	luck_copy.pity_bonus = luck.pity_bonus
	lot = generator.generate(profile_id, lot_seed, luck_copy)
	var profile: Dictionary = db.get_profile(profile_id)
	lot["profile_name"] = profile["name"]
	lot["visible_items"] = _pick_visible(rng, lot["items"], int(config["peek_visible_items"]))
	lot["tells"] = []
	for r in rivals:
		r.appraise(lot, profile, lot_seed)
		lot["tells"].append({"rival": r.display_name(), "text": r.tell(int(config["tell_high_bid"]))})
	return lot


func start_auction():
	auction = Auction.new(config, rivals, lot_seed + 1)
	return auction


func player_won() -> bool:
	return auction != null and auction.finished and auction.leader == Auction.PLAYER


## Fecha o leilão: cobra o jogador se ele ganhou e registra o resumo.
func settle_auction() -> void:
	var entry := {
		"profile_name": lot["profile_name"],
		"winner": auction.leader,
		"price": auction.price if auction.leader != "" else 0,
		"value": int(lot["total_value"]),
	}
	if player_won():
		money -= auction.price
	elif auction.leader != "":
		for r in rivals:
			if r.id() == auction.leader:
				r.resell_later(int(lot["total_value"]), float(config.get("rival_resale_rate", 0.7)))
	day_log.append(entry)


## Abre o lote comprado: devolve o plano de revelação e vende os itens (provisório).
func open_lot() -> Array:
	assert(player_won(), "Só abre lote que o jogador comprou")
	luck.register_lot(lot["has_rare_or_better"])
	money += int(lot["total_value"])
	return reveal.plan(lot, lot_seed + 2)


func is_day_over() -> bool:
	return lot_index >= int(config["lots_per_day"])


func advance_lot() -> void:
	lot_index += 1
	auction = null


func start_next_day() -> void:
	day += 1
	lot_index = 0
	day_log.clear()
	_reset_rivals()


## Semana atual do jogo (1 = dias 1 a 7).
func week() -> int:
	return (day - 1) / 7 + 1


## Teto do dinheiro diário de cada rival nesta semana, ou -1 se não houver teto.
## Os rivais começam com o mesmo dinheiro do jogador e ficam mais ricos semana a semana.
func rival_budget_cap() -> int:
	var caps: Array = config.get("rival_budget_cap_by_week", [])
	if week() <= caps.size():
		return int(caps[week() - 1])
	return -1


func _reset_rivals() -> void:
	var cap := rival_budget_cap()
	var share := float(config.get("rival_sell_share_per_day", 1.0))
	var floor_share := float(config.get("rival_min_cash_share", 0.0))
	for r in rivals:
		r.reset_day(cap, share, floor_share)


func rival_name(rival_id: String) -> String:
	if rival_id == Auction.PLAYER:
		return "Você"
	for r in rivals:
		if r.id() == rival_id:
			return r.display_name()
	return "Ninguém"


func _pick_visible(rng: RandomNumberGenerator, items: Array, count: int) -> Array:
	var pool := items.duplicate()
	var picked: Array = []
	while picked.size() < count and not pool.is_empty():
		picked.append(pool.pop_at(rng.randi() % pool.size()))
	return picked


## Sorteia se o lote aberto trazia uma ficha de lance extra (rara). Mesma semente, mesmo resultado.
## Fica separado de open_lot() para a abertura continuar igual; a cena chama depois de abrir.
func roll_extra_bid_token() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = lot_seed + 3
	var found := rng.randf() < float(config.get("extra_bid_token_chance", 0.0))
	if found and extra_bid_tokens < int(config.get("extra_bid_token_max", 3)):
		extra_bid_tokens += 1
		return true
	return false


## Gasta uma ficha para ganhar um lance a mais no leilão atual.
func use_extra_bid_token() -> bool:
	if extra_bid_tokens <= 0 or auction == null or auction.finished:
		return false
	extra_bid_tokens -= 1
	auction.add_player_extra_bid()
	return true
