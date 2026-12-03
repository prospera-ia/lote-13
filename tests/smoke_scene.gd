extends SceneTree
## Teste de fumaça da cena do protótipo: abre a cena e joga sozinho alguns lotes,
## apertando o botão principal. Falha se a cena der erro ou travar numa fase.
## Uso: godot --headless --path . -s tests/smoke_scene.gd

var _main
var _frames := 0
var _presses := 0
var _phases_seen := {}


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	Engine.time_scale = 20.0  # acelera o leiloeiro e as revelações
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _main._phase != null:
		_phases_seen[_main._phase] = true
	# Dinheiro de sobra para o resultado não depender da sorte do lote (a semente da cena muda a cada execução).
	if _frames == 1:
		_main._session.money = 1000000
	# Aperta o botão principal a cada 10 quadros quando ele está ativo. No leilão, dá lance só nos lotes
	# pares (sempre ganha e abre) e deixa os ímpares para os rivais (cobre o caminho "rival levou").
	if _frames % 10 == 0 and _main._main_button.visible and not _main._main_button.disabled:
		var in_auction: bool = _main._phase == _main.Phase.AUCTION
		if not in_auction:
			_main._on_main_pressed()
			_presses += 1
		elif _main._session.lot_index % 2 == 0:
			# Com 7 lances por lote, o lance mínimo não garante vitória: um lance acima do orçamento de qualquer rival garante.
			_main._player_bid(900000)
			_presses += 1
	if _frames > 20000 or _main._session.day >= 3:
		print("Quadros: %d | botões apertados: %d | dia: %d | dinheiro: %d | fases vistas: %s" % [
			_frames, _presses, _main._session.day, _main._session.money, str(_phases_seen.keys())])
		var ok: bool = _main._session.day >= 3 and _phases_seen.has(_main.Phase.OPENING) and _phases_seen.has(_main.Phase.DAY_END)
		print("FUMAÇA: " + ("OK" if ok else "FALHOU"))
		quit(0 if ok else 1)
	return false
