extends RefCounted
## Estado de uma partida do protótipo: dinheiro, dia, lote atual, rivais, estoque e dívida.
## Ciclo do dia:
##   manhã: para cada lote, preparar (espiar) -> leilão -> se o jogador ganhou, abrir;
##   tarde: oficina (consertar/limpar) e vitrine (preços);
##   loja: clientes compram ou pechincham;
##   fechamento: resumo do dia e, no domingo, a parcela da dívida.
## Os itens abertos vão para o estoque; só viram dinheiro quando vendidos.

const LotGenerator := preload("res://scripts/core/lot_generator.gd")
const LuckState := preload("res://scripts/core/luck_state.gd")
const Rival := preload("res://scripts/core/rival.gd")
const Auction := preload("res://scripts/core/auction.gd")
const Reveal := preload("res://scripts/core/reveal.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const Workshop := preload("res://scripts/core/workshop.gd")
const Shop := preload("res://scripts/core/shop.gd")
const Debt := preload("res://scripts/core/debt.gd")
const SealedAuction := preload("res://scripts/core/sealed_auction.gd")
const BackRoom := preload("res://scripts/core/back_room.gd")
const Travel := preload("res://scripts/core/travel.gd")

var config: Dictionary
var db
var generator
var reveal
var luck = LuckState.new()
var rivals: Array = []  ## rivais da cidade atual
var all_rivals: Array = []
var run_seed: int

var money: int = 0
var day: int = 1
var lot_index: int = 0  ## posição do lote no dia (0 a lots_per_day - 1)

var lot: Dictionary = {}  ## lote atual, com campos extras da espiada
var lot_seed: int = 0
var auction
var day_log: Array = []  ## um resumo por lote do dia
var extra_bid_tokens: int = 0  ## fichas de lance extra guardadas pelo jogador

var workshop
var shop
var debt
var inventory: Array = []  ## itens achados: {uid, item, condition, price, on_display, polish_tried}
var _next_uid: int = 1
var day_stats: Dictionary = {}  ## números do dia para o fechamento
var sales_log: Array = []  ## vendas do dia: {name, price, value, how}
var _workshop_rng := RandomNumberGenerator.new()

var travel
var back_room
var perks: Dictionary = {}  ## o que foi comprado no Porão ontem e vale hoje
var daily_mode := false  ## leilão do dia: todos jogam com o mesmo kit, então o Porão não vale


## extra (opcional): {"workshop", "shop", "debt", "cities", "back_room"} com as configurações; sem isso, lê de data/.
func _init(item_db, auction_config: Dictionary, rivals_data: Dictionary, rarities_config: Dictionary, seed_value: int,
		extra: Dictionary = {}) -> void:
	db = item_db
	config = auction_config
	generator = LotGenerator.new(db)
	reveal = Reveal.new(rarities_config)
	run_seed = seed_value
	money = int(config["start_money"])
	for r in rivals_data.get("rivals", []):
		all_rivals.append(Rival.new(r))
	workshop = Workshop.new(extra.get("workshop", JsonData.read("res://data/workshop.json")))
	shop = Shop.new(extra.get("shop", JsonData.read("res://data/shop.json")))
	debt = Debt.new(extra.get("debt", JsonData.read("res://data/debt.json")))
	travel = Travel.new(extra.get("cities", JsonData.read("res://data/cities.json")))
	back_room = BackRoom.new(extra.get("back_room", JsonData.read("res://data/back_room.json")))
	perks = BackRoom.empty_perks()
	_pick_city_rivals()
	_reset_rivals()
	_start_day_state()


## Gera o próximo depósito e o que dá para ver da porta. Os rivais já formam a opinião deles.
func prepare_lot() -> Dictionary:
	lot_seed = _lot_seed(day, lot_index)
	var rng := RandomNumberGenerator.new()
	rng.seed = lot_seed
	var profile_id := _profile_for(lot_seed)
	rng.randi()  # mesmo sorteio de _profile_for(), para o resto do lote seguir a mesma sequência
	# A proteção contra azar entra no sorteio, mas só conta lotes que o jogador abre de fato:
	# por isso o gerador recebe uma cópia, e o estado real só muda em open_lot().
	var luck_copy = LuckState.new()
	luck_copy.pity_bonus = luck.pity_bonus
	var private := is_private_lot()
	if private:
		luck_copy.pity_bonus += float(back_room.config["private_pity"])
		for r in rivals:
			# no leilão privado os rivais vêm com todo o caixa, sem o teto do dia
			r.budget_left = mini(r.wallet, int(r.data["budget"]))
	lot = generator.generate(profile_id, lot_seed, luck_copy)
	var profile: Dictionary = db.get_profile(profile_id)
	lot["profile_name"] = profile["name"]
	lot["private"] = private
	lot["visible_items"] = _pick_visible(rng, lot["items"], int(config["peek_visible_items"]))
	lot["tells"] = []
	for r in rivals:
		r.appraise(lot, profile, lot_seed)
		lot["tells"].append({"rival": r.display_name(), "text": r.tell(int(config["tell_high_bid"]))})
	return lot


func start_auction():
	var city_config: Dictionary = travel.auction_config(config)
	if travel.is_sealed():
		auction = SealedAuction.new(city_config, rivals, lot_seed + 1)
	else:
		auction = Auction.new(city_config, rivals, lot_seed + 1)
		for i in int(perks["extra_bid"]):
			auction.add_player_extra_bid()
	return auction


## Semente do lote. Na cidade inicial a fórmula é a original (os lotes de casa não mudam).
func _lot_seed(for_day: int, index: int) -> int:
	if travel.is_home():
		return hash("%d:%d:%d" % [run_seed, for_day, index])
	return hash("%d:%d:%d:%s" % [run_seed, for_day, index, travel.current])


## Dono do depósito, sorteado entre os perfis da cidade atual.
func _profile_for(seed_value: int) -> String:
	var profile_ids: Array = city_profiles()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return profile_ids[rng.randi() % profile_ids.size()]


func city_profiles() -> Array:
	var ids: Array = []
	for id in db.profiles:
		if db.profiles[id].get("city", travel.home_id()) == travel.current:
			ids.append(id)
	ids.sort()
	return ids


## Lotes de hoje: os normais e, com o convite do Porão, o leilão privado no fim.
func lots_today() -> int:
	return int(config["lots_per_day"]) + (1 if perks["private_invite"] else 0)


func is_private_lot() -> bool:
	return perks["private_invite"] and lot_index == int(config["lots_per_day"])


## Segundos para espiar (a espiada longa do Porão multiplica).
func peek_seconds() -> float:
	var mult: float = float(back_room.config["long_peek_mult"]) if perks["long_peek"] else 1.0
	return float(config["peek_seconds"]) * mult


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
		day_stats["spent_auctions"] += auction.price
	elif auction.leader != "":
		for r in rivals:
			if r.id() == auction.leader:
				r.resell_later(int(lot["total_value"]), float(config.get("rival_resale_rate", 0.7)))
	day_log.append(entry)


## Abre o lote comprado: devolve o plano de revelação. Cada item ganha um estado de conservação
## (sorteado pela semente do lote) e vai para o estoque, com etiqueta no valor de mercado.
## Cada passo do plano traz "entry", o item como ficou no estoque.
func open_lot() -> Array:
	assert(player_won(), "Só abre lote que o jogador comprou")
	luck.register_lot(lot["has_rare_or_better"])
	var steps: Array = reveal.plan(lot, lot_seed + 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = lot_seed + 3
	for step in steps:
		var entry := {"uid": _next_uid, "item": step["item"], "condition": workshop.roll_condition(rng),
			"price": 0, "on_display": false, "polish_tried": false}
		_next_uid += 1
		entry["price"] = shop.default_price(value_of(entry))
		inventory.append(entry)
		step["entry"] = entry
	return steps


func is_day_over() -> bool:
	return lot_index >= lots_today()


func advance_lot() -> void:
	lot_index += 1
	auction = null


## Pula os lotes que faltam (por exemplo, quando não há dinheiro para o lance inicial).
func skip_rest_of_auctions() -> void:
	lot_index = lots_today()
	auction = null


## Sem dinheiro para leilão e sem nada para vender: fim da partida.
func is_broke() -> bool:
	return money < int(config["start_price"]) and inventory.is_empty()


func start_next_day() -> void:
	day += 1
	lot_index = 0
	day_log.clear()
	perks = back_room.take_tomorrow()
	if daily_mode:
		perks = BackRoom.empty_perks()
	_reset_rivals()
	_start_day_state()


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


func _start_day_state() -> void:
	workshop.reset_day()
	_workshop_rng.seed = hash("%d:%d:oficina" % [run_seed, day])
	sales_log.clear()
	day_stats = {"money_start": money, "spent_auctions": 0, "spent_workshop": 0, "sales": 0, "debt": {},
		"lodging": 0, "back_room": 0, "travel": 0}


# ---------- estoque, oficina e vitrine ----------

## Valor de mercado aqui: o estado do item e, longe da cidade de origem, o bônus de fora.
func value_of(entry: Dictionary) -> int:
	return roundi(workshop.market_value(entry) * travel.value_multiplier(entry["item"]))


func displayed() -> Array:
	return inventory.filter(func(e): return e["on_display"])


func display_free_slots() -> int:
	return int(shop.config["display_slots"]) - displayed().size()


## Aplica uma ação da oficina e cobra o material. Retorna o resultado de Workshop.apply().
func workshop_apply(entry: Dictionary, action_id: String) -> Dictionary:
	var result: Dictionary = workshop.apply(entry, action_id, money, _workshop_rng)
	if result["ok"]:
		money -= int(result["cost"])
		day_stats["spent_workshop"] += int(result["cost"])
		# Etiqueta acompanha o novo valor, mantendo a margem que o jogador escolheu.
		var factor := float(entry["price"]) / maxf(result["value_before"], 1)
		entry["price"] = Shop.round_price(result["value_after"] * factor)
	return result


## Põe ou tira da vitrine. Retorna false se a vitrine está cheia.
func set_on_display(entry: Dictionary, on: bool) -> bool:
	if on and not entry["on_display"] and display_free_slots() <= 0:
		return false
	entry["on_display"] = on
	return true


func change_price(entry: Dictionary, steps: int) -> void:
	entry["price"] = shop.adjust_price(int(entry["price"]), value_of(entry), steps)


## Enche os lugares vazios da vitrine com os itens mais valiosos do estoque.
func fill_display() -> void:
	var waiting := inventory.filter(func(e): return not e["on_display"])
	waiting.sort_custom(func(a, b): return value_of(a) > value_of(b))
	for e in waiting:
		if display_free_slots() <= 0:
			break
		e["on_display"] = true


## Venda rápida na loja de penhores: metade do valor, na hora.
func pawn(entry: Dictionary) -> int:
	var price: int = shop.pawn_price(value_of(entry))
	_sell(entry, price, "penhor")
	return price


## Leva para o ferro-velho todos os itens comuns que não estão na vitrine. Retorna {count, total}.
func sell_junk() -> Dictionary:
	var junk := inventory.filter(func(e): return not e["on_display"] and e["item"]["rarity"] == "common")
	var total := 0
	for e in junk:
		total += pawn(e)
	return {"count": junk.size(), "total": total}


# ---------- loja ----------

func open_shop() -> void:
	shop.start_day(hash("%d:%d:loja" % [run_seed, day]))


func shop_has_customers() -> bool:
	return shop.customers_left() > 0


## Atende o próximo cliente. Venda direta já entra no caixa; contraproposta espera answer_offer().
func shop_next() -> Dictionary:
	var shelf: Array = []
	for e in displayed():
		shelf.append({"entry": e, "value": value_of(e)})
	var event: Dictionary = shop.next_customer(shelf)
	if event.get("type", "") == "sale":
		_sell(event["entry"], int(event["price"]), "loja")
	return event


func shop_answer_offer(accept: bool) -> Dictionary:
	var event: Dictionary = shop.answer_offer(accept)
	if accept:
		_sell(event["entry"], int(event["offer"]), "loja")
	return event


func _sell(entry: Dictionary, price: int, how: String) -> void:
	inventory.erase(entry)
	money += price
	day_stats["sales"] += price
	sales_log.append({"name": entry["item"]["name"], "price": price, "value": value_of(entry), "how": how})


# ---------- fechamento do dia ----------

## Fecha o dia: no domingo, cobra a parcela da dívida. Retorna o resumo do dia.
func close_day() -> Dictionary:
	if not travel.is_home():
		var lodging: int = mini(travel.lodging(), money)
		money -= lodging
		day_stats["lodging"] = lodging
	if debt.is_due(day):
		var result: Dictionary = debt.settle(money)
		money -= int(result["paid"])
		day_stats["debt"] = result
	var stock_value := 0
	for e in inventory:
		stock_value += value_of(e)
	var summary := day_stats.duplicate()
	summary["money_end"] = money
	summary["stock_value"] = stock_value
	summary["stock_count"] = inventory.size()
	return summary


func rival_name(rival_id: String) -> String:
	if rival_id == Auction.PLAYER:
		return "Você"
	for r in all_rivals:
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


# ---------- viagens ----------

func _pick_city_rivals() -> void:
	rivals = all_rivals.filter(func(r): return r.data.get("city", travel.home_id()) == travel.current)


## Desconto do Porão na passagem (não vale no leilão do dia).
func ticket_discount() -> float:
	return float(back_room.config["ticket_discount"]) if back_room.ticket_discount and not daily_mode else 0.0


func ticket_price(city_id: String) -> int:
	return travel.ticket_price(city_id, ticket_discount())


func travel_block_reason(city_id: String) -> String:
	return travel.block_reason(city_id, money, ticket_discount())


## Viaja à noite; o dia seguinte já começa na outra cidade. O estoque vai junto.
func travel_to(city_id: String) -> bool:
	if travel_block_reason(city_id) != "":
		return false
	var cost := ticket_price(city_id)
	if cost > 0:
		money -= cost
		day_stats["travel"] += cost
		back_room.ticket_discount = false
	travel.current = city_id
	_pick_city_rivals()
	_reset_rivals()
	# Etiquetas acompanham o valor na nova cidade.
	for e in inventory:
		e["price"] = shop.default_price(value_of(e))
	return true


# ---------- o Porão ----------

func back_room_open() -> bool:
	return not daily_mode and back_room.is_open(day)


func back_room_price(good_id: String) -> int:
	return back_room.price(good_id, money)


func back_room_block_reason(good_id: String) -> String:
	if daily_mode:
		return "leilão do dia"
	return back_room.block_reason(good_id, money, day, week())


## Compra no Porão. Retorna {ok, price, reason, rumor?, catalog?}.
func back_room_buy(good_id: String, target: String = "") -> Dictionary:
	if daily_mode:
		return {"ok": false, "price": 0, "reason": "leilão do dia"}
	var result: Dictionary = back_room.buy(good_id, money, day, week(), target)
	if not result["ok"]:
		return result
	money -= int(result["price"])
	day_stats["back_room"] += int(result["price"])
	match back_room.good(good_id)["effect"]:
		"rumor":
			var n := int(back_room.bought_this_week.get(good_id, 0))
			result["rumor"] = back_room.rumor(hash("%d:%d:%d:boato" % [run_seed, day, n]))
		"catalog":
			result["catalog"] = tomorrow_profiles()
	return result


## Donos dos depósitos de amanhã nesta cidade (o catálogo antecipado do Porão).
func tomorrow_profiles() -> Array:
	var names: Array = []
	for i in int(config["lots_per_day"]):
		names.append(db.get_profile(_profile_for(_lot_seed(day + 1, i)))["name"])
	return names


## Ficha do rival: do que ele entende e até quanto paga no lote atual (o caixa já aparece na tela).
## Só com a ficha comprada ontem. "ceiling" só vale depois de prepare_lot().
func rival_file(rival_id: String) -> Dictionary:
	if not rival_id in perks["rival_files"]:
		return {}
	for r in rivals:
		if r.id() == rival_id:
			var names: Array = []
			for id in db.profiles:
				if r.knows_profile(db.profiles[id]):
					names.append(db.profiles[id]["name"])
			return {"name": r.display_name(), "ceiling": r.max_bid, "specialties": names}
	return {}
