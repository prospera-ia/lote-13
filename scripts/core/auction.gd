extends RefCounted
## Um leilão às cegas, em batidas ("ticks"). A cena chama tick() a cada segundo, mais ou menos;
## o jogador pode dar lance a qualquer momento entre as batidas.
## Depois de quiet_ticks_to_sell batidas sem lance ("dou-lhe uma, duas, três"), o lote é vendido.
## Cada participante (jogador e rivais) tem no máximo max_bids_per_lot lances por lote,
## então todo mundo escolhe quanto dar em cada lance; a ficha de lance extra dá +1 ao jogador.

const PLAYER := "player"

var config: Dictionary
var rivals: Array
var rng := RandomNumberGenerator.new()
var price: int = 0
var leader: String = ""  ## "" = ninguém deu lance ainda
var quiet_ticks: int = 0
var finished: bool = false
var history: Array = []
var bids_used: Dictionary = {}  ## quem -> quantos lances já deu neste lote
var player_extra_bids: int = 0  ## lances a mais vindos de fichas usadas neste lote


func _init(auction_config: Dictionary, rival_list: Array, seed_value: int) -> void:
	config = auction_config
	rivals = rival_list
	rng.seed = seed_value


func increment_for(current_price: int) -> int:
	for step in config["increments"]:
		if current_price < int(step["below"]):
			return int(step["step"])
	return 100


## Valor do próximo lance válido. O primeiro lance é o preço inicial.
func next_bid() -> int:
	if leader == "":
		return int(config["start_price"])
	return price + increment_for(price)


func is_sealed() -> bool:
	return false


## Limite de lances por lote (0 = sem limite).
func max_bids() -> int:
	return int(config.get("max_bids_per_lot", 0))


func bids_left(who: String) -> int:
	if max_bids() <= 0:
		return 1000000
	var limit := max_bids() + (player_extra_bids if who == PLAYER else 0)
	return limit - int(bids_used.get(who, 0))


## Lance rápido: sobe o preço atual em `raise` (0.1 = +10%), arredondado para cima no passo do leilão.
## Nunca fica abaixo do lance mínimo. Sem lances ainda, a base é o preço inicial.
func quick_bid_amount(raise: float) -> int:
	var minimum := next_bid()
	var base: int = price if leader != "" else int(config["start_price"])
	var step := increment_for(minimum)
	var target := int(ceil(base * (1.0 + raise) / float(step))) * step
	return maxi(minimum, target)


## Ficha de lance extra: um lance a mais para o jogador neste lote.
func add_player_extra_bid() -> void:
	player_extra_bids += 1


## amount < 0 = lance mínimo. O jogador pode dar qualquer valor a partir do mínimo, até o dinheiro que tem.
func player_can_bid(player_money: int, amount: int = -1) -> bool:
	if amount < 0:
		amount = next_bid()
	return not finished and leader != PLAYER and bids_left(PLAYER) > 0 \
		and amount >= next_bid() and amount <= player_money


func player_bid(player_money: int, amount: int = -1) -> bool:
	if amount < 0:
		amount = next_bid()
	if not player_can_bid(player_money, amount):
		return false
	_place_bid(PLAYER, amount)
	return true


## Avança uma batida. Retorna o evento que aconteceu:
## {type: "bid", who, amount} | {type: "call", count} | {type: "sold", who, amount} | {type: "no_sale"}
func tick() -> Dictionary:
	if finished:
		return {}
	var minimum := next_bid()
	var willing: Array = []
	for r in rivals:
		if r.id() != leader and r.can_bid(minimum) and bids_left(r.id()) > 0:
			willing.append(r)
	_shuffle(willing)
	for r in willing:
		# Na contagem final os rivais interessados quase sempre reagem: o leilão não é ganho por preguiça deles.
		var chance: float = r.data["eagerness"] if quiet_ticks == 0 else maxf(r.data["eagerness"], 0.9)
		if rng.randf() < chance:
			return _place_bid(r.id(), _rival_amount(r))
	quiet_ticks += 1
	if quiet_ticks < int(config["quiet_ticks_to_sell"]):
		return _log({"type": "call", "count": quiet_ticks})
	finished = true
	if leader == "":
		return _log({"type": "no_sale"})
	var winner = rival_by_id(leader)
	if winner != null:
		winner.pay(price)
	return _log({"type": "sold", "who": leader, "amount": price})


## Roda o leilão até o fim sem o jogador (usado em testes e no simulador de economia).
func run_to_end(max_ticks: int = 1000) -> Dictionary:
	var last := {}
	for i in max_ticks:
		last = tick()
		if finished:
			break
	return last


## Com lances contados, o rival pula de valor para conseguir chegar ao próprio limite.
## O pulo é sorteado em torno de (distância até o limite / lances que restam) x jump_factor:
## o blefador pula alto, a esperta vai devagar. Nunca passa do limite do rival.
func _rival_amount(r) -> int:
	var minimum := next_bid()
	var gap: int = r.max_bid - minimum
	if gap <= 0 or max_bids() <= 0:
		return minimum
	var step := increment_for(minimum)
	var jump: float = rng.randf() * float(r.data.get("jump_factor", 1.0)) * gap / float(bids_left(r.id()))
	return mini(minimum + int(round(jump / step)) * step, r.max_bid)


func rival_by_id(rival_id: String):
	for r in rivals:
		if r.id() == rival_id:
			return r
	return null


func _place_bid(who: String, amount: int) -> Dictionary:
	price = amount
	leader = who
	bids_used[who] = int(bids_used.get(who, 0)) + 1
	quiet_ticks = 0
	return _log({"type": "bid", "who": who, "amount": amount})


func _log(event: Dictionary) -> Dictionary:
	history.append(event)
	return event


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
