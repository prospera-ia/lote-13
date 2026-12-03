extends RefCounted
## Oficina: estado de conservação dos itens achados e as restaurações que os valorizam.
## Um item no estoque é um Dictionary {uid, item, condition, price, on_display, polish_tried}.
## A oficina só decide regras; quem mexe no dinheiro é a GameSession.
## Números em data/workshop.json.

var config: Dictionary
var hours_left: int = 0


func _init(workshop_config: Dictionary) -> void:
	config = workshop_config
	reset_day()


func reset_day() -> void:
	hours_left = int(config["hours_per_day"])


## Sorteia o estado de um item recém-achado (a semente vem do lote, então é sempre igual).
func roll_condition(rng: RandomNumberGenerator) -> String:
	var weights: Dictionary = config["condition_weights"]
	var ids: Array = weights.keys()
	ids.sort_custom(func(a, b): return int(config["conditions"][a]["order"]) < int(config["conditions"][b]["order"]))
	var sum := 0.0
	for id in ids:
		sum += float(weights[id])
	var roll := rng.randf() * sum
	for id in ids:
		roll -= float(weights[id])
		if roll <= 0.0:
			return id
	return ids[-1]


func condition_label(condition: String) -> String:
	return config["conditions"][condition]["label"]


## Valor de mercado do item no estado atual.
func market_value(entry: Dictionary) -> int:
	var mult := float(config["conditions"][entry["condition"]]["mult"])
	return maxi(1, roundi(float(entry["item"]["base_value"]) * mult))


func action_info(action_id: String) -> Dictionary:
	return config["actions"][action_id]


## Ações que fazem sentido para o item agora (ainda sem olhar horas e dinheiro).
func actions_for(entry: Dictionary) -> Array:
	var out: Array = []
	for id in config["actions"]:
		var a: Dictionary = config["actions"][id]
		if a["from"] != entry["condition"]:
			continue
		if float(a["chance"]) < 1.0 and entry.get("polish_tried", false):
			continue  # restauração arriscada: uma tentativa por item
		out.append(id)
	return out


func action_cost(entry: Dictionary, action_id: String) -> int:
	return roundi(float(entry["item"]["base_value"]) * float(action_info(action_id)["cost_share"]))


func can_apply(entry: Dictionary, action_id: String, money: int) -> bool:
	if not action_id in actions_for(entry):
		return false
	return int(action_info(action_id)["hours"]) <= hours_left and action_cost(entry, action_id) <= money


## Aplica a ação. Retorna {ok, success, cost, value_before, value_after}.
## ok = false se não dava para fazer (nada muda). success = false se a restauração arriscada falhou.
func apply(entry: Dictionary, action_id: String, money: int, rng: RandomNumberGenerator) -> Dictionary:
	if not can_apply(entry, action_id, money):
		return {"ok": false, "success": false, "cost": 0, "value_before": market_value(entry), "value_after": market_value(entry)}
	var a: Dictionary = action_info(action_id)
	var before := market_value(entry)
	hours_left -= int(a["hours"])
	var chance := float(a["chance"])
	var success := chance >= 1.0 or rng.randf() < chance
	if chance < 1.0:
		entry["polish_tried"] = true
	if success:
		entry["condition"] = a["to"]
	return {"ok": true, "success": success, "cost": action_cost(entry, action_id), "value_before": before, "value_after": market_value(entry)}
