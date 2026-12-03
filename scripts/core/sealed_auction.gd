extends RefCounted
## Leilão silencioso (Bangkok): cada participante entrega um único lance num envelope.
## Quem escreveu o maior valor leva e paga o que escreveu. Empate fica com o rival,
## que entregou o envelope antes. Pede leitura dos rivais, não rapidez.
## Expõe os mesmos campos que Auction usa na GameSession (finished, leader, price, history).

const PLAYER := "player"

var config: Dictionary
var rivals: Array
var rng := RandomNumberGenerator.new()
var price: int = 0
var leader: String = ""
var finished: bool = false
var history: Array = []
var envelopes: Array = []  ## {who, amount}, na ordem em que foram abertos (do menor para o maior)
var player_amount: int = -1  ## -1 = ainda não entregou; 0 = não participou


func _init(auction_config: Dictionary, rival_list: Array, seed_value: int) -> void:
	config = auction_config
	rivals = rival_list
	rng.seed = seed_value


func min_bid() -> int:
	return int(config["start_price"])


func is_sealed() -> bool:
	return true


func player_can_submit(player_money: int, amount: int) -> bool:
	return not finished and player_amount < 0 and amount >= min_bid() and amount <= player_money


## Entrega o envelope do jogador e abre todos. amount = 0 para não participar.
func player_submit(player_money: int, amount: int) -> bool:
	if amount != 0 and not player_can_submit(player_money, amount):
		return false
	player_amount = amount
	_resolve()
	return true


## Quanto o rival escreve: uma fração do limite dele, sorteada (ele também quer lucro).
func _rival_envelope(r) -> int:
	if r.max_bid < min_bid():
		return 0
	var shade: Array = r.data.get("sealed_shade", config.get("sealed_shade", [0.7, 0.9]))
	var amount := int(r.max_bid * rng.randf_range(float(shade[0]), float(shade[1])))
	amount = int(amount / 10) * 10
	return clampi(amount, min_bid(), mini(r.max_bid, r.budget_left))


func _resolve() -> void:
	envelopes.clear()
	for r in rivals:
		var amount := _rival_envelope(r)
		if amount > 0:
			envelopes.append({"who": r.id(), "amount": amount})
	if player_amount > 0:
		envelopes.append({"who": PLAYER, "amount": player_amount})
	# Ordem de abertura: do menor para o maior (o suspense fica para o fim).
	# Empate: o envelope do jogador vem antes, então o rival fica por último e leva.
	envelopes.sort_custom(func(a, b):
		if a["amount"] != b["amount"]:
			return a["amount"] < b["amount"]
		return a["who"] == PLAYER and b["who"] != PLAYER)
	finished = true
	if envelopes.is_empty():
		history.append({"type": "no_sale"})
		return
	var best: Dictionary = envelopes[-1]
	leader = best["who"]
	price = int(best["amount"])
	for r in rivals:
		if r.id() == leader:
			r.pay(price)
	history.append({"type": "sold", "who": leader, "amount": price})


## Usado em testes e no simulador: os rivais entregam e o jogador fica de fora.
func run_to_end(_max_ticks: int = 0) -> Dictionary:
	player_submit(0, 0)
	return history[-1]
