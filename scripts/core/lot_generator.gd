extends RefCounted
## Gera o conteúdo de um depósito a partir do perfil do dono ("sorte com lógica").
## Regras (ver docs/design.md, seção "Sorte com lógica"):
## - Parte dos itens vem das tags do perfil; o resto vem de itens genéricos
##   (os da cidade do perfil, em generic_tag; na cidade inicial, "generic").
## - A raridade é sorteada com pesos; a proteção contra azar aumenta raro+.
## - Todo lote tem pelo menos um item de valor >= value_floor (nunca vem vazio).
## - Mesma semente => mesmo lote (necessário para o "Lote do dia" e para testes).

const RARITIES := ["common", "uncommon", "rare", "epic", "legendary"]
const BASE_WEIGHTS := {
	"common": 60.0,
	"uncommon": 25.0,
	"rare": 10.0,
	"epic": 4.0,
	"legendary": 1.0,
}
const RARE_OR_BETTER := ["rare", "epic", "legendary"]

var db


func _init(item_db) -> void:
	db = item_db


## Retorna {profile_id, hints, items, total_value, has_rare_or_better}.
func generate(profile_id: String, seed_value: int, luck = null, value_floor: int = 50) -> Dictionary:
	var profile: Dictionary = db.get_profile(profile_id)
	assert(not profile.is_empty(), "Perfil desconhecido: %s" % profile_id)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var pity: float = luck.pity_bonus if luck != null else 0.0
	var generic_tag: String = profile.get("generic_tag", "generic")
	var count := rng.randi_range(int(profile["min_items"]), int(profile["max_items"]))
	var lot_items: Array = []
	for i in count:
		var themed := rng.randf() < float(profile["theme_share"])
		var tag: String = profile["tags"][rng.randi() % profile["tags"].size()] if themed else generic_tag
		var rarity := _roll_rarity(rng, pity)
		var item = _pick_item(rng, tag, rarity, generic_tag)
		if item != null:
			lot_items.append(item)

	_apply_value_floor(rng, profile, lot_items, value_floor)

	var total := 0
	var has_rare := false
	for item in lot_items:
		total += int(item["base_value"])
		if item["rarity"] in RARE_OR_BETTER:
			has_rare = true

	if luck != null:
		luck.register_lot(has_rare)

	return {
		"profile_id": profile_id,
		"hints": profile.get("hints", []),
		"items": lot_items,
		"total_value": total,
		"has_rare_or_better": has_rare,
	}


func _roll_rarity(rng: RandomNumberGenerator, pity: float) -> String:
	var weights := BASE_WEIGHTS.duplicate()
	if pity > 0.0:
		# Distribui o bônus de proteção entre raro, épico e lendário, proporcional aos pesos base.
		var total_weight := 0.0
		for r in RARITIES:
			total_weight += weights[r]
		var bonus_weight := total_weight * pity
		var rare_base := 0.0
		for r in RARE_OR_BETTER:
			rare_base += BASE_WEIGHTS[r]
		for r in RARE_OR_BETTER:
			weights[r] += bonus_weight * (BASE_WEIGHTS[r] / rare_base)
	var sum := 0.0
	for r in RARITIES:
		sum += weights[r]
	var roll := rng.randf() * sum
	for r in RARITIES:
		roll -= weights[r]
		if roll <= 0.0:
			return r
	return "common"


## Procura um item da tag com a raridade sorteada; se não houver, desce de raridade.
func _pick_item(rng: RandomNumberGenerator, tag: String, rarity: String, generic_tag: String = "generic"):
	var start := RARITIES.find(rarity)
	for idx in range(start, -1, -1):
		var candidates := []
		for item in db.items_with_tag(tag):
			if item["rarity"] == RARITIES[idx]:
				candidates.append(item)
		if not candidates.is_empty():
			return candidates[rng.randi() % candidates.size()]
	# Nenhum item da tag em raridade igual ou menor: tenta genéricos.
	if tag != generic_tag:
		return _pick_item(rng, generic_tag, rarity, generic_tag)
	return null


## Garante que o lote tenha pelo menos um item que vale value_floor ou mais.
func _apply_value_floor(rng: RandomNumberGenerator, profile: Dictionary, lot_items: Array, value_floor: int) -> void:
	for item in lot_items:
		if int(item["base_value"]) >= value_floor:
			return
	var options := []
	for tag in profile["tags"] + [profile.get("generic_tag", "generic")]:
		for item in db.items_with_tag(tag):
			if int(item["base_value"]) >= value_floor and item["rarity"] in ["uncommon", "rare"]:
				options.append(item)
	if options.is_empty():
		return
	var replacement = options[rng.randi() % options.size()]
	if lot_items.is_empty():
		lot_items.append(replacement)
	else:
		lot_items[0] = replacement
