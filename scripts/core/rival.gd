extends RefCounted
## Um rival do leilão. Estima o valor do lote pelo que vê e decide até quanto pagar.
## Rivais têm orçamento real: o que gastam sai do dinheiro do dia.
## Quem conhece o perfil do dono (especialidade) estima melhor e aceita pagar mais.

var data: Dictionary
var budget_left: int = 0
var estimate: int = 0  ## quanto o rival acha que o lote atual vale
var max_bid: int = 0   ## até quanto ele paga pelo lote atual


func _init(rival_data: Dictionary) -> void:
	data = rival_data
	reset_day()


func id() -> String:
	return data["id"]


func display_name() -> String:
	return data["name"]


## cap < 0 = sem teto. No começo do jogo o teto deixa o rival com o mesmo dinheiro do jogador.
func reset_day(cap: int = -1) -> void:
	budget_left = int(data["budget"])
	if cap >= 0:
		budget_left = mini(budget_left, cap)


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
