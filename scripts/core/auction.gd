extends RefCounted
## Um leilão às cegas, em batidas ("ticks"). A cena chama tick() a cada segundo, mais ou menos;
## o jogador pode dar lance a qualquer momento entre as batidas.
## Depois de quiet_ticks_to_sell batidas sem lance ("dou-lhe uma, duas, três"), o lote é vendido.

const PLAYER := "player"

var config: Dictionary
var rivals: Array
var rng := RandomNumberGenerator.new()
var price: int = 0
var leader: String = ""  ## "" = ninguém deu lance ainda
var quiet_ticks: int = 0
var finished: bool = false
var history: Array = []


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


func player_can_bid(player_money: int) -> bool:
	return not finished and leader != PLAYER and next_bid() <= player_money


func player_bid(player_money: int) -> bool:
	if not player_can_bid(player_money):
		return false
	_place_bid(PLAYER, next_bid())
	return true


## Avança uma batida. Retorna o evento que aconteceu:
## {type: "bid", who, amount} | {type: "call", count} | {type: "sold", who, amount} | {type: "no_sale"}
func tick() -> Dictionary:
	if finished:
		return {}
	var amount := next_bid()
	var willing: Array = []
	for r in rivals:
		if r.id() != leader and r.can_bid(amount):
			willing.append(r)
	_shuffle(willing)
	for r in willing:
		# Na contagem final os rivais interessados quase sempre reagem: o leilão não é ganho por preguiça deles.
		var chance: float = r.data["eagerness"] if quiet_ticks == 0 else maxf(r.data["eagerness"], 0.9)
		if rng.randf() < chance:
			return _place_bid(r.id(), amount)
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


func rival_by_id(rival_id: String):
	for r in rivals:
		if r.id() == rival_id:
			return r
	return null


func _place_bid(who: String, amount: int) -> Dictionary:
	price = amount
	leader = who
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
