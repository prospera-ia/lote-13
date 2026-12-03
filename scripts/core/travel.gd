extends RefCounted
## Viagens entre cidades. Todas aparecem no mapa desde o começo, com o preço;
## o jogador viaja quando juntar o dinheiro. A passagem é de ida e volta, paga ao sair
## da cidade inicial; fora de casa, cada dia cobra hospedagem. De uma cidade de fora
## só se volta para casa (sem pular de uma para outra).
## Lógica pura: quem mexe no dinheiro é a GameSession. Números em data/cities.json.

var config: Dictionary
var current: String = ""


func _init(cities_config: Dictionary) -> void:
	config = cities_config
	current = home_id()


func home_id() -> String:
	return config["start_city"]


func cities() -> Array:
	return config["cities"]


func city(city_id: String = "") -> Dictionary:
	if city_id == "":
		city_id = current
	for c in config["cities"]:
		if c["id"] == city_id:
			return c
	return {}


func is_home() -> bool:
	return current == home_id()


## Preço da passagem para city_id agora (0 para voltar para casa).
func ticket_price(city_id: String, discount: float = 0.0) -> int:
	if city_id == home_id():
		return 0
	return int(round(float(city(city_id)["ticket"]) * (1.0 - discount) / 10.0)) * 10


func lodging() -> int:
	return int(city()["lodging_per_day"])


## Motivo para não poder ir, ou "" se pode.
func block_reason(city_id: String, money: int, discount: float = 0.0) -> String:
	if city(city_id).is_empty():
		return "cidade desconhecida"
	if city_id == current:
		return "você já está aqui"
	if not is_home() and city_id != home_id():
		return "volte para casa antes"
	if money < ticket_price(city_id, discount):
		return "falta dinheiro"
	return ""


## Itens valem mais longe de onde vieram: isso cria rotas de comércio.
func value_multiplier(item: Dictionary) -> float:
	return float(config["foreign_bonus"]) if item.get("city", home_id()) != current else 1.0


## Números do leilão nesta cidade: os de data/auction.json com as trocas da cidade.
func auction_config(base: Dictionary) -> Dictionary:
	var merged := base.duplicate(true)
	merged.merge(city().get("auction_overrides", {}), true)
	return merged


func is_sealed() -> bool:
	return city().get("auction_format", "open") == "sealed"
