extends Node
## Diretor de áudio: toca a música adaptativa e os efeitos. As decisões vêm de
## scripts/core/audio_rules.gd; aqui só existem players, fades e tempos.
## A cena chama: set_mood(), set_heat(), play(), reveal(), stop_music().
## Tecla M liga/desliga a música. O som some quando a janela perde o foco (opção salva).

const AudioRules := preload("res://scripts/core/audio_rules.gd")
const BusSetup := preload("res://scripts/audio/bus_setup.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const SETTINGS_PATH := "user://audio.cfg"

var rules
var mood := ""
var heat := 0.0
var mute_when_unfocused := true

var _cue := ""
var _layers: Dictionary = {}  ## camada -> AudioStreamPlayer
var _rng := RandomNumberGenerator.new()
var _user_volume: Dictionary = {}  ## barramento -> 0..1, o que o jogador escolheu
var _duck_db := 0.0
var _streams: Dictionary = {}


func _ready() -> void:
	var config: Dictionary = JsonData.read("res://data/audio.json")
	rules = AudioRules.new(config)
	BusSetup.apply(config)
	for bus in config["buses"]:
		_user_volume[bus["name"]] = float(bus["default_volume"])
	_load_settings()
	_apply_bus_volumes()
	_rng.randomize()


# ---------- música ----------

## Troca o momento do dia. Mesma faixa: só ajusta as camadas. Outra faixa: cruza as duas.
func set_mood(new_mood: String) -> void:
	if not rules.has_mood(new_mood):
		push_warning("Momento de música desconhecido: %s" % new_mood)
		return
	mood = new_mood
	var cue: String = rules.cue_for(new_mood)
	if cue == _cue and not _layers.is_empty():
		_retarget_layers()
		return
	_fade_out_current()
	_cue = cue
	if cue == "":
		return
	var paths: Dictionary = rules.layer_paths(new_mood)
	var targets: Dictionary = rules.layer_volumes(new_mood, heat)
	for layer in paths:
		var player := AudioStreamPlayer.new()
		player.bus = "Music"
		player.stream = _music_stream(paths[layer], rules.mood_loops(new_mood))
		player.volume_db = AudioRules.SILENT_DB
		add_child(player)
		_layers[layer] = player
	# Todas as camadas começam juntas para ficarem no mesmo compasso.
	for layer in _layers:
		_layers[layer].play()
		_fade(_layers[layer], targets[layer])


## Calor de 0 a 1 (ex.: o leilão esquentando). As camadas acompanham suavemente.
func set_heat(value: float) -> void:
	if is_equal_approx(value, heat):
		return
	heat = clampf(value, 0.0, 1.0)
	_retarget_layers()


## Para a música. hard = corte seco (o "vendido!" pede silêncio de repente).
func stop_music(hard: bool = false) -> void:
	if hard:
		for layer in _layers:
			_layers[layer].queue_free()
		_layers.clear()
	else:
		_fade_out_current()
	_cue = ""


func _retarget_layers() -> void:
	var targets: Dictionary = rules.layer_volumes(mood, heat)
	for layer in _layers:
		_fade(_layers[layer], targets.get(layer, AudioRules.SILENT_DB), 0.8)


func _fade_out_current() -> void:
	for layer in _layers:
		var player: AudioStreamPlayer = _layers[layer]
		var t := create_tween()
		t.tween_property(player, "volume_db", AudioRules.SILENT_DB, float(rules.config["crossfade_seconds"]))
		t.tween_callback(player.queue_free)
	_layers.clear()


func _fade(player: AudioStreamPlayer, target_db: float, seconds: float = -1.0) -> void:
	if seconds < 0.0:
		seconds = float(rules.config["crossfade_seconds"])
	create_tween().tween_property(player, "volume_db", target_db, seconds)


func _music_stream(path: String, loop: bool) -> AudioStream:
	var stream = _load(path)
	if stream is AudioStreamOggVorbis:
		stream.loop = loop
	return stream


# ---------- efeitos ----------

## Toca um efeito de data/audio.json ("rival_bid", "sold", "open_box"...). Retorna o player.
func play(event: String) -> AudioStreamPlayer:
	var name: String = rules.pick_variant(event, _rng)
	if name == "":
		push_warning("Efeito desconhecido: %s" % event)
		return null
	var info: Dictionary = rules.config["events"][event]
	return _play_sfx(name, str(info["bus"]), float(info.get("volume_db", 0.0)), rules.pitch_for(event, _rng))


## Revelação de um item: a música abre espaço, o rufar segura o suspense e o som da raridade
## cai junto com o item na tela. Usa a mesma pausa que a cena já espera (não muda o ritmo).
func reveal(rarity: String, pause: float) -> void:
	var plan: Dictionary = rules.reveal_plan(rarity, pause)
	_set_duck(float(plan["duck_db"]), 0.25)
	var riser: AudioStreamPlayer = null
	if float(plan["riser_seconds"]) > 0.0:
		riser = play("riser")
	await get_tree().create_timer(float(plan["riser_seconds"]) if riser else maxf(pause - float(plan["silence_before"]), 0.0)).timeout
	if is_instance_valid(riser):
		riser.queue_free()
	if float(plan["silence_before"]) > 0.0:
		_set_duck(AudioRules.SILENT_DB, 0.05)  # o meio segundo de silêncio do lendário
		await get_tree().create_timer(float(plan["silence_before"])).timeout
	_play_sfx(str(plan["sfx"]), "Reveal", 0.0, 1.0)
	_set_duck(0.0, 1.5)


func _play_sfx(name: String, bus: String, volume_db: float, pitch: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = _load(rules.sfx_path(name))
	player.bus = bus
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.finished.connect(player.queue_free)
	add_child(player)
	player.play()
	return player


func _load(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path)
	return _streams[path]


# ---------- volume e opções ----------

## Volume de um barramento de 0 a 1 (para o menu de opções). Salva na hora.
func set_bus_volume(bus: String, linear: float) -> void:
	_user_volume[bus] = clampf(linear, 0.0, 1.0)
	_apply_bus_volumes()
	save_settings()


func get_bus_volume(bus: String) -> float:
	return float(_user_volume.get(bus, 1.0))


func _set_duck(db: float, seconds: float) -> void:
	create_tween().tween_method(func(v: float) -> void:
		_duck_db = v
		_apply_bus_volumes(), _duck_db, db, seconds)


func _apply_bus_volumes() -> void:
	for bus in _user_volume:
		var index := AudioServer.get_bus_index(bus)
		if index == -1:
			continue
		var db: float = AudioRules.volume_to_db(_user_volume[bus])
		if bus == "Music":
			db = maxf(db + _duck_db, AudioRules.SILENT_DB)
		AudioServer.set_bus_volume_db(index, db)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus in _user_volume:
		cfg.set_value("volume", bus, _user_volume[bus])
	cfg.set_value("options", "mute_when_unfocused", mute_when_unfocused)
	cfg.set_value("options", "music_muted", AudioServer.is_bus_mute(AudioServer.get_bus_index("Music")))
	cfg.save(SETTINGS_PATH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for bus in _user_volume:
		_user_volume[bus] = float(cfg.get_value("volume", bus, _user_volume[bus]))
	mute_when_unfocused = bool(cfg.get_value("options", "mute_when_unfocused", true))
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), bool(cfg.get_value("options", "music_muted", false)))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		var music := AudioServer.get_bus_index("Music")
		AudioServer.set_bus_mute(music, not AudioServer.is_bus_mute(music))
		save_settings()


func _notification(what: int) -> void:
	if not mute_when_unfocused:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)


## Para tudo ao sair: um player ainda tocando quando o jogo fecha deixa o som preso na memória.
func _exit_tree() -> void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
	_streams.clear()
