extends RefCounted
## Regras da música adaptativa e dos efeitos, sem tocar som nenhum (por isso dá para testar).
## Quem toca é scripts/audio/audio_director.gd, que pergunta tudo para cá.
## Os números vêm de data/audio.json.

const RARITY_ORDER := ["common", "uncommon", "rare", "epic", "legendary"]
const SILENT_DB := -80.0

var config: Dictionary
var _last_variant: Dictionary = {}  ## evento -> última variação tocada


func _init(audio_config: Dictionary) -> void:
	config = audio_config


## Calor do leilão de 0 a 1: 0 no lance inicial, 1 a partir do preço "quente" do leilão.
static func heat_from_price(price: int, start_price: int, hot_price: int) -> float:
	if hot_price <= start_price:
		return 1.0 if price >= hot_price else 0.0
	return clampf(float(price - start_price) / float(hot_price - start_price), 0.0, 1.0)


## Converte volume de 0 a 1 (o que o jogador escolhe no menu) em dB, com 0 virando silêncio.
static func volume_to_db(linear: float) -> float:
	if linear <= 0.001:
		return SILENT_DB
	return maxf(SILENT_DB, linear_to_db(clampf(linear, 0.0, 1.0)))


func has_mood(mood: String) -> bool:
	return config.get("moods", {}).has(mood)


## Qual faixa toca neste momento do dia ("" = silêncio).
func cue_for(mood: String) -> String:
	return str(config["moods"].get(mood, {}).get("cue", ""))


func mood_loops(mood: String) -> bool:
	return bool(config["moods"].get(mood, {}).get("loop", true))


## Volume de cada camada para um momento e um calor. Mistura em amplitude (não em dB),
## porque misturar em dB faz a camada "pular" de repente no fim do fade.
func layer_volumes(mood: String, heat: float) -> Dictionary:
	var out := {}
	var layers: Dictionary = config["moods"].get(mood, {}).get("layers", {})
	var h := clampf(heat, 0.0, 1.0)
	for layer in layers:
		var cold: float = db_to_linear(float(layers[layer]["cold"]))
		var hot: float = db_to_linear(float(layers[layer]["hot"]))
		out[layer] = volume_to_db(lerpf(cold, hot, h))
	return out


## Como soa a revelação de um item desta raridade, dentro da pausa de suspense que já existe.
## Retorna {sfx, duck_db, silence_before, riser_seconds}. O silêncio fica no fim da pausa,
## para o som cair exatamente quando o item aparece (não atrasa a revelação).
func reveal_plan(rarity: String, pause: float) -> Dictionary:
	var r: Dictionary = config["reveal"].get(rarity, config["reveal"]["common"])
	var silence := minf(float(r["silence_before"]), pause)
	return {
		"sfx": str(r["sfx"]),
		"duck_db": float(r["duck_db"]),
		"silence_before": silence,
		"riser_seconds": maxf(pause - silence, 0.0) if bool(r["riser"]) else 0.0,
	}


## Escolhe a variação de um efeito sem repetir a última (o ouvido cansa da repetição).
func pick_variant(event: String, rng: RandomNumberGenerator) -> String:
	var variants: Array = config["events"].get(event, {}).get("variants", [])
	if variants.is_empty():
		return ""
	if variants.size() == 1:
		return str(variants[0])
	var options: Array = variants.filter(func(v) -> bool: return v != _last_variant.get(event, ""))
	var chosen: String = str(options[rng.randi() % options.size()])
	_last_variant[event] = chosen
	return chosen


## Pitch aleatório leve, para o mesmo som não soar robótico.
func pitch_for(event: String, rng: RandomNumberGenerator) -> float:
	var jitter := float(config["events"].get(event, {}).get("pitch_jitter", 0.0))
	return 1.0 + rng.randf_range(-jitter, jitter)


## Arquivos que um momento precisa: um por camada, todos da mesma faixa.
func layer_paths(mood: String) -> Dictionary:
	var out := {}
	var cue := cue_for(mood)
	if cue == "":
		return out
	for layer in config["moods"][mood]["layers"]:
		out[layer] = "%s%s_%s.ogg" % [config["music_dir"], cue, layer]
	return out


func sfx_path(name: String) -> String:
	return "%s%s.wav" % [config["sfx_dir"], name]


## Confere a identidade sonora contra as regras de design. Retorna a lista de problemas (vazia = ok).
func validate(rarities: Dictionary) -> Array:
	var problems: Array = []
	for rarity in rarities.get("rarities", {}):
		if not config["reveal"].has(rarity):
			problems.append("raridade sem som de revelação: %s" % rarity)
	# Quanto mais raro, mais a música abre espaço (o som da raridade precisa se destacar).
	var last_duck := 1.0
	for rarity in RARITY_ORDER:
		var duck := float(config["reveal"][rarity]["duck_db"])
		if duck > last_duck:
			problems.append("%s abaixa menos a música que a raridade anterior" % rarity)
		last_duck = duck
	if float(config["reveal"]["legendary"]["silence_before"]) < 0.5:
		problems.append("lendário precisa de pelo menos meio segundo de silêncio antes")
	var bus_names: Array = ["Master"]
	for bus in config["buses"]:
		bus_names.append(bus["name"])
	for bus in config["buses"]:
		if not bus_names.has(bus["send"]) or bus_names.find(bus["send"]) >= bus_names.find(bus["name"]):
			problems.append("barramento %s manda para %s, que não vem antes dele" % [bus["name"], bus["send"]])
	for event in config["events"]:
		if not bus_names.has(config["events"][event]["bus"]):
			problems.append("efeito %s usa barramento inexistente" % event)
	return problems
