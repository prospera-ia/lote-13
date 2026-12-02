extends RefCounted
## Cria os barramentos de mixagem a partir de data/audio.json (Music, Ambience, SFX, Reveal, UI, Radio).
## Feito em código, e não num .tres, para a lista ficar nos dados e ser conferida pelos testes.
## Pode rodar mais de uma vez: barramento que já existe é só reconfigurado.

const AudioRules := preload("res://scripts/core/audio_rules.gd")


static func apply(config: Dictionary) -> void:
	for bus in config["buses"]:
		var index := AudioServer.get_bus_index(bus["name"])
		if index == -1:
			AudioServer.add_bus()
			index = AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus["name"])
		AudioServer.set_bus_send(index, bus["send"])
		AudioServer.set_bus_volume_db(index, AudioRules.volume_to_db(float(bus["default_volume"])))
	_add_music_duck(config["music_duck"])
	_add_master_limiter()


## A música abaixa sozinha quando o barramento Reveal toca (compressor com sidechain).
## É isso que abre espaço para o som da raridade sem cortar a música de forma brusca.
static func _add_music_duck(duck: Dictionary) -> void:
	var music := AudioServer.get_bus_index("Music")
	var comp: AudioEffectCompressor = _find_effect(music, "AudioEffectCompressor")
	if comp == null:
		comp = AudioEffectCompressor.new()
		AudioServer.add_bus_effect(music, comp)
	comp.sidechain = StringName(duck["sidechain_bus"])
	comp.threshold = float(duck["threshold_db"])
	comp.ratio = float(duck["ratio"])
	comp.attack_us = float(duck["attack_ms"]) * 1000.0
	comp.release_ms = float(duck["release_ms"])


## Limitador no Master: nenhum som passa do teto, mesmo com tudo tocando junto
## (evita estouro e susto no fone, uma reclamação comum de jogos com terror).
static func _add_master_limiter() -> void:
	if _find_effect(0, "AudioEffectHardLimiter") == null:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0, limiter)


static func _find_effect(bus: int, type_name: String) -> AudioEffect:
	for i in AudioServer.get_bus_effect_count(bus):
		var effect := AudioServer.get_bus_effect(bus, i)
		if effect.is_class(type_name):
			return effect
	return null
