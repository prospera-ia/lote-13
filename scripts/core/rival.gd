extends RefCounted
## Um rival do leilão. Estima o valor do lote pelo que vê e decide até quanto pagar.
## Rivais têm dinheiro de verdade, como o jogador: um caixa (wallet) que diminui quando compram
## e só volta aos poucos, conforme revendem o que compraram. O que podem gastar no dia é o menor
## entre o caixa e o teto do dia (budget do rival ou o teto da semana).
## Quem conhece o perfil do dono (especialidade) estima melhor e aceita pagar mais.

var data: Dictionary
var budget_left: int = 0  ## quanto ainda pode gastar hoje
var wallet: int = -1      ## caixa do rival; -1 = ainda não começou o jogo
var pending: int = 0      ## valor de revenda que ainda vai entrar no caixa
var estimate: int = 0  ## quanto o rival acha que o lote atual vale
var max_bid: int = 0   ## até quanto ele paga pelo lote atual


func _init(rival_data: Dictionary) -> void:
	data = rival_data
	budget_left = int(data["budget"])  # o caixa só começa no primeiro reset_day da partida


func id() -> String:
	return data["id"]


func display_name() -> String:
	return data["name"]


## Começo do dia. cap < 0 = sem teto da semana. No primeiro dia o caixa começa igual ao teto
## (o mesmo dinheiro do jogador). sell_share = fração do que falta revender que entra hoje.
## min_share = o rival nunca começa o dia com menos que essa fração do que pode gastar no dia
## (ele tem outros negócios); assim não some do leilão e fica mais rico junto com o teto da semana.
func reset_day(cap: int = -1, sell_share: float = 1.0, min_share: float = 0.0) -> void:
	var daily := int(data["budget"])
	if cap >= 0:
		daily = mini(daily, cap)
	if wallet < 0:
		wallet = daily
	var income := mini(pending, ceili(pending * sell_share))
	pending -= income
	wallet = maxi(wallet + income, roundi(daily * min_share))
	budget_left = mini(wallet, daily)


## O rival levou um lote: o dinheiro da revenda (fração do valor real) entra nos próximos dias.
func resell_later(lot_value: int, resale_rate: float) -> void:
	pending += roundi(lot_value * resale_rate)


func knows_profile(profile: Dictionary) -> bool:
	for tag in profile.get("tags", []):
		if tag in data.get("specialty_tags", []):
			return true
	return false


## Avalia o lote. Mesma semente => mesma avaliação (o leilão é reproduzível).
func appraise(lot: Dictionary, profile: Dictionary, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [seed_value, id()])
	var specialist := knows_profile(profile)
	var accuracy: float = data["accuracy_specialty"] if specialist else data["accuracy_other"]
	var share: float = data["max_share_specialty"] if specialist else data["max_share_other"]
	estimate = int(float(lot["total_value"]) * (1.0 + rng.randf_range(-accuracy, accuracy)))
	if estimate < int(data.get("min_estimate", 0)):
		max_bid = 0
	else:
		max_bid = mini(int(estimate * share), budget_left)


func can_bid(amount: int) -> bool:
	return amount <= max_bid and amount <= budget_left


## Sinal que o jogador vê ao espiar o depósito. O blefador mostra interesse sempre.
func tell(high_bid_threshold: int) -> String:
	return data["tell_high"] if max_bid >= high_bid_threshold else data["tell_low"]


func pay(amount: int) -> void:
	budget_left -= amount
	wallet = maxi(0, wallet - amount)
