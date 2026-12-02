extends RefCounted
## Planeja a abertura de um lote: em que ordem os itens aparecem, em que recipiente,
## e quanto dura o suspense de cada um (proporcional à raridade).
## Regra: se houver mais de um item, o melhor nunca é o primeiro a sair (a tensão cresce).

const RARITY_ORDER := ["common", "uncommon", "rare", "epic", "legendary"]

var rarities: Dictionary
var containers: Array


func _init(rarities_config: Dictionary) -> void:
	rarities = rarities_config.get("rarities", {})
	containers = rarities_config.get("containers", ["caixa"])


## Retorna uma lista de {item, container, pause, label, color}. Mesma semente => mesma ordem.
func plan(lot: Dictionary, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var items: Array = lot["items"].duplicate()
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = items[i]
		items[i] = items[j]
		items[j] = tmp
	_keep_best_out_of_first(rng, items)
	var steps: Array = []
	for item in items:
		var info: Dictionary = rarities.get(item["rarity"], {})
		steps.append({
			"item": item,
			"container": containers[rng.randi() % containers.size()],
			"pause": float(info.get("pause", 0.5)),
			"label": info.get("label", item["rarity"]),
			"color": info.get("color", "#ffffff"),
		})
	return steps


## Se o primeiro item empata com o melhor, troca por um item pior escolhido ao acaso.
## Compara pela pontuação (não pela posição) porque o mesmo item pode vir repetido no lote.
func _keep_best_out_of_first(rng: RandomNumberGenerator, items: Array) -> void:
	var best_score := -1.0
	for item in items:
		best_score = maxf(best_score, _score(item))
	if items.is_empty() or _score(items[0]) < best_score:
		return
	var worse: Array = []
	for i in range(1, items.size()):
		if _score(items[i]) < best_score:
			worse.append(i)
	if worse.is_empty():
		return  # todos os itens empatam: não há como esconder o melhor
	var swap_to: int = worse[rng.randi() % worse.size()]
	var first = items[0]
	items[0] = items[swap_to]
	items[swap_to] = first


## Raridade primeiro, valor como desempate: o "melhor" é o que mais emociona ao abrir.
func _score(item: Dictionary) -> float:
	return RARITY_ORDER.find(item["rarity"]) * 1000000.0 + float(item["base_value"])
