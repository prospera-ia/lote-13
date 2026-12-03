extends RefCounted
## Loja: vitrine, preços e clientes que compram, pechincham ou vão embora.
## Cada dia entra uma fila de clientes (sorteada pela semente do dia). Cada cliente escolhe
## um item da vitrine conforme o gosto dele e decide:
##   preço <= o que aceita pagar        -> compra pelo preço da etiqueta;
##   preço até haggle_margin acima disso -> faz uma contraproposta (o jogador aceita ou recusa);
##   mais caro que isso                  -> vai embora.
## Números em data/shop.json.

var config: Dictionary
var rng := RandomNumberGenerator.new()
var queue: Array = []  ## tipos de cliente que ainda vão entrar hoje
var pending_offer: Dictionary = {}  ## contraproposta esperando resposta do jogador


func _init(shop_config: Dictionary) -> void:
	config = shop_config


func start_day(seed_value: int) -> void:
	rng.seed = seed_value
	queue.clear()
	pending_offer = {}
	for i in int(config["customers_per_day"]):
		queue.append(_pick_customer_type())


func customers_left() -> int:
	return queue.size()


## Preço arredondado de 5 em 5 (como etiqueta de loja de verdade), nunca menor que 5.
static func round_price(value: float) -> int:
	return maxi(5, roundi(value / 5.0) * 5)


func default_price(value: int) -> int:
	return round_price(value)


## Sobe ou desce o preço em passos de price_step do valor, dentro dos limites.
func adjust_price(price: int, value: int, steps: int) -> int:
	var factor := float(price) / maxf(value, 1) + steps * float(config["price_step"])
	factor = clampf(factor, float(config["min_price_factor"]), float(config["max_price_factor"]))
	return round_price(value * factor)


func pawn_price(value: int) -> int:
	return maxi(1, roundi(value * float(config["pawn_share"])))


## Próximo cliente. shelf = [{entry, value}] dos itens na vitrine.
## Retorna {type: "sale"|"offer"|"leave"|"empty", customer, entry, price, willing}.
func next_customer(shelf: Array) -> Dictionary:
	assert(pending_offer.is_empty(), "Responda a contraproposta antes do próximo cliente")
	if queue.is_empty():
		return {}
	var customer: Dictionary = queue.pop_front()
	if shelf.is_empty():
		return {"type": "empty", "customer": customer}
	var pick: Dictionary = _pick_item(customer, shelf)
	var entry: Dictionary = pick["entry"]
	var value: int = pick["value"]
	var willing := roundi(value * rng.randf_range(float(customer["pay_min"]), float(customer["pay_max"])))
	var price := int(entry["price"])
	var event := {"customer": customer, "entry": entry, "price": price, "willing": willing}
	if price <= willing:
		event["type"] = "sale"
	elif price <= willing * (1.0 + float(config["haggle_margin"])):
		event["type"] = "offer"
		event["offer"] = mini(price - 5, round_price(willing))
		pending_offer = event
	else:
		event["type"] = "leave"
	return event


## Resposta do jogador à contraproposta. Retorna o evento com "accepted".
func answer_offer(accept: bool) -> Dictionary:
	var event := pending_offer
	pending_offer = {}
	event["accepted"] = accept
	return event


func _pick_customer_type() -> Dictionary:
	var total := 0.0
	for c in config["customers"]:
		total += float(c["weight"])
	var roll := rng.randf() * total
	for c in config["customers"]:
		roll -= float(c["weight"])
		if roll <= 0.0:
			return c
	return config["customers"][-1]


## Escolhe um item da vitrine pelo gosto do cliente (interesse por raridade).
func _pick_item(customer: Dictionary, shelf: Array) -> Dictionary:
	var likes: Dictionary = customer["likes"]
	var total := 0.0
	for s in shelf:
		total += float(likes.get(s["entry"]["item"]["rarity"], 1.0))
	var roll := rng.randf() * total
	for s in shelf:
		roll -= float(likes.get(s["entry"]["item"]["rarity"], 1.0))
		if roll <= 0.0:
			return s
	return shelf[-1]
