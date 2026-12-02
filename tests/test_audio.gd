extends "res://tests/test_base.gd"
## Regras da identidade sonora: dados coerentes, música adaptativa, revelação por raridade e mixagem.

const AudioRules := preload("res://scripts/core/audio_rules.gd")
const BusSetup := preload("res://scripts/audio/bus_setup.gd")
const JsonData := preload("res://scripts/core/json_data.gd")

## Momentos que o jogo usa hoje; a frente de oficina e loja já encontra os dela prontos.
const MOODS_IN_USE := ["menu", "peek", "auction", "sold", "opening", "workshop", "shop", "night", "day_end"]


func _rules():
	return AudioRules.new(JsonData.read("res://data/audio.json"))


func test_audio_config_follows_design_rules() -> void:
	var problems: Array = _rules().validate(JsonData.read("res://data/rarities.json"))
	check(problems.is_empty(), "data/audio.json quebra regras: %s" % str(problems))


func test_every_mood_in_use_exists() -> void:
	var rules = _rules()
	for mood in MOODS_IN_USE:
		check(rules.has_mood(mood), "momento sem música definida: %s" % mood)


func test_every_audio_file_exists() -> void:
	var rules = _rules()
	for mood in rules.config["moods"]:
		var paths: Dictionary = rules.layer_paths(mood)
		for layer in paths:
			check(ResourceLoader.exists(paths[layer]), "música faltando: %s" % paths[layer])
	for event in rules.config["events"]:
		for v in rules.config["events"][event]["variants"]:
			check(ResourceLoader.exists(rules.sfx_path(v)), "efeito faltando: %s" % v)
	for rarity in rules.config["reveal"]:
		if rarity.begins_with("_"):
			continue
		check(ResourceLoader.exists(rules.sfx_path(rules.config["reveal"][rarity]["sfx"])), "som de raridade faltando: %s" % rarity)


## Camadas da mesma faixa precisam ter o mesmo tamanho, senão saem do compasso depois do primeiro laço.
func test_layers_of_a_cue_have_same_length() -> void:
	var rules = _rules()
	for mood in rules.config["moods"]:
		var lengths: Array = []
		var paths: Dictionary = rules.layer_paths(mood)
		for layer in paths:
			var stream: AudioStream = load(paths[layer])
			check(stream != null, "não carregou %s" % paths[layer])
			if stream:
				lengths.append(stream.get_length())
		for l in lengths:
			check(absf(l - lengths[0]) < 0.05, "camadas de %s com tamanhos diferentes: %s" % [mood, str(lengths)])


func test_heat_from_price() -> void:
	check_eq(AudioRules.heat_from_price(100, 100, 1000), 0.0, "lance inicial é frio")
	check_eq(AudioRules.heat_from_price(550, 100, 1000), 0.5, "meio do caminho")
	check_eq(AudioRules.heat_from_price(5000, 100, 1000), 1.0, "acima do quente fica em 1")
	check_eq(AudioRules.heat_from_price(0, 100, 1000), 0.0, "abaixo do inicial fica em 0")


## A bateria do leilão só entra quando esquenta, e sobe sem pular.
func test_auction_drums_follow_heat() -> void:
	var rules = _rules()
	var cold: Dictionary = rules.layer_volumes("auction", 0.0)
	var hot: Dictionary = rules.layer_volumes("auction", 1.0)
	check(cold["hot"] <= -60.0, "bateria deveria estar muda no leilão frio (%s dB)" % cold["hot"])
	check(hot["hot"] > -10.0, "bateria deveria aparecer no leilão quente (%s dB)" % hot["hot"])
	var last := -1000.0
	for i in 11:
		var v: float = rules.layer_volumes("auction", i / 10.0)["hot"]
		check(v >= last, "volume da bateria caiu enquanto o calor subia")
		last = v


func test_volume_to_db() -> void:
	check_eq(AudioRules.volume_to_db(0.0), AudioRules.SILENT_DB, "volume 0 é silêncio")
	check(absf(AudioRules.volume_to_db(1.0)) < 0.001, "volume 1 é 0 dB")
	check_eq(AudioRules.volume_to_db(5.0), AudioRules.volume_to_db(1.0), "volume acima de 1 é limitado")


## O silêncio do lendário fica dentro da pausa: o som cai junto com o item, sem atrasar.
func test_reveal_plan_fits_inside_pause() -> void:
	var rules = _rules()
	var rarities: Dictionary = JsonData.read("res://data/rarities.json")["rarities"]
	for rarity in rarities:
		var pause := float(rarities[rarity]["pause"])
		var plan: Dictionary = rules.reveal_plan(rarity, pause)
		check(plan["riser_seconds"] + plan["silence_before"] <= pause + 0.001, "%s: suspense passa da pausa" % rarity)
	check_eq(rules.reveal_plan("common", 0.35)["riser_seconds"], 0.0, "comum não tem rufar")
	var legendary: Dictionary = rules.reveal_plan("legendary", 2.6)
	check_eq(legendary["silence_before"], 0.5, "lendário tem meio segundo de silêncio")
	check(is_equal_approx(legendary["riser_seconds"], 2.1), "rufar do lendário ocupa o resto da pausa")
	check(rules.reveal_plan("legendary", 0.2)["silence_before"] <= 0.2, "silêncio nunca passa da pausa")


## Variações nunca repetem a mesma duas vezes seguidas, e a mesma semente dá a mesma sequência.
func test_variants_never_repeat_back_to_back() -> void:
	var a = _rules()
	var b = _rules()
	var rng_a := RandomNumberGenerator.new()
	var rng_b := RandomNumberGenerator.new()
	rng_a.seed = 7
	rng_b.seed = 7
	var last := ""
	for i in 300:
		var v: String = a.pick_variant("open_box", rng_a)
		check(v != last, "variação repetida seguida: %s" % v)
		check_eq(b.pick_variant("open_box", rng_b), v, "mesma semente deveria dar a mesma variação")
		last = v
	check_eq(a.pick_variant("sold", rng_a), "sold", "efeito com uma só variação sempre toca ela")
	check_eq(a.pick_variant("nao_existe", rng_a), "", "efeito desconhecido não toca nada")


## Os barramentos saem dos dados, com a música abaixando sozinha quando a revelação toca.
func test_bus_setup_creates_mix() -> void:
	var config: Dictionary = JsonData.read("res://data/audio.json")
	BusSetup.apply(config)
	BusSetup.apply(config)  # rodar duas vezes não pode duplicar nada
	for bus in config["buses"]:
		var index := AudioServer.get_bus_index(bus["name"])
		check(index != -1, "barramento não criado: %s" % bus["name"])
		check_eq(String(AudioServer.get_bus_send(index)), bus["send"], "envio do barramento %s" % bus["name"])
	check_eq(AudioServer.bus_count, config["buses"].size() + 1, "barramentos duplicados")
	var music := AudioServer.get_bus_index("Music")
	check_eq(AudioServer.get_bus_effect_count(music), 1, "Music deveria ter só o compressor")
	var comp = AudioServer.get_bus_effect(music, 0)
	check(comp is AudioEffectCompressor and String(comp.sidechain) == "Reveal", "música não abaixa com a revelação")
	check_eq(AudioServer.get_bus_effect_count(0), 1, "Master deveria ter só o limitador")
