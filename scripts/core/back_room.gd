extends RefCounted
## O Porão: loja clandestina que só abre à noite e só aceita dinheiro do jogo.
## Tudo o que se compra vale para o dia seguinte. Regras de equilíbrio (docs/design.md):
## - o preço sobe conforme o jogador enriquece, para a loja nunca virar atalho;
## - cada item tem limite por semana;
## - nada vale no leilão do dia (quem cuida disso é a GameSession, com daily_mode).
## Lógica pura: quem tira o dinheiro do caixa é a GameSession. Números em data/back_room.json.

var config: Dictionary
var bought_this_week: Dictionary = {}  ## id do item -> quantas vezes comprou nesta semana
var tomorrow: Dictionary = {}          ## efeitos comprados hoje, que valem amanhã
var ticket_discount := false           ## guardado até a próxima passagem
var _week := 0


func _init(back_room_config: Dictionary) -> void:
	config = back_room_config
	tomorrow = empty_perks()


static func empty_perks() -> Dictionary:
	return {"extra_bid": 0, "long_peek": false, "rival_files": [], "private_invite": false}


func is_open(day: int) -> bool:
	return day >= int(config["unlock_day"])


func goods() -> Array:
	return config["goods"]


func good(good_id: String) -> Dictionary:
	for g in config["goods"]:
		if g["id"] == good_id:
			return g
	return {}


## Preço para quem tem `money` no caixa. Sobe por faixa de riqueza, até max_mult vezes o base.
func price(good_id: String, money: int) -> int:
	var base := float(good(good_id)["base_price"])
	var steps := floori(maxf(money, 0) / float(config["wealth_step"]))
	var mult := minf(1.0 + steps * float(config["wealth_raise"]), float(config["max_mult"]))
	var round_to := int(config["round_to"])
	return int(ceil(base * mult / round_to)) * round_to


func left_this_week(good_id: String, week: int) -> int:
	_roll_week(week)
	return int(good(good_id)["weekly_limit"]) - int(bought_this_week.get(good_id, 0))


## Motivo para não poder comprar, ou "" se pode.
func block_reason(good_id: String, money: int, day: int, week: int) -> String:
	if not is_open(day):
		return "fechado"
	if left_this_week(good_id, week) <= 0:
		return "acabou esta semana"
	if money < price(good_id, money):
		return "sem dinheiro"
	return ""


## Compra e guarda o efeito. Retorna {ok, price, reason}. `target` = id do rival (ficha do rival).
func buy(good_id: String, money: int, day: int, week: int, target: String = "") -> Dictionary:
	var reason := block_reason(good_id, money, day, week)
	if reason != "":
		return {"ok": false, "price": 0, "reason": reason}
	var cost := price(good_id, money)
	bought_this_week[good_id] = int(bought_this_week.get(good_id, 0)) + 1
	match good(good_id)["effect"]:
		"extra_bid":
			tomorrow["extra_bid"] += 1
		"long_peek":
			tomorrow["long_peek"] = true
		"rival_file":
			if target != "" and not target in tomorrow["rival_files"]:
				tomorrow["rival_files"].append(target)
		"private_invite":
			tomorrow["private_invite"] = true
		"ticket_discount":
			ticket_discount = true
	return {"ok": true, "price": cost, "reason": ""}


## Passa os efeitos comprados hoje para o dia que começa.
func take_tomorrow() -> Dictionary:
	var perks := tomorrow
	tomorrow = empty_perks()
	return perks


## Boato da noite: sorteado pela semente, para a mesma partida ouvir os mesmos boatos.
func rumor(seed_value: int) -> Dictionary:
	var list: Array = config["rumors"]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return list[rng.randi() % list.size()]


func _roll_week(week: int) -> void:
	if week != _week:
		_week = week
		bought_this_week.clear()
