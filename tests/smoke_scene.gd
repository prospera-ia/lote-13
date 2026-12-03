extends SceneTree
## Teste de fumaça da cena do protótipo: abre a cena e joga sozinho três dias inteiros
## (leilão, abertura, galpão, loja, fechamento e noite). Na noite do dia 2 compra no Porão
## e viaja para Bangkok, para o dia 3 passar pelo leilão de envelope.
## O robô aperta o botão principal. Falha se a cena der erro ou travar numa fase.
## Uso: godot --headless --path . -s tests/smoke_scene.gd

var _main
var _frames := 0
var _presses := 0
var _phases_seen := {}
var _workshop_day := 0  ## último dia em que o robô usou a oficina
var _workshop_uses := 0
var _night_done := false


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	Engine.time_scale = 20.0  # acelera o leiloeiro e as revelações
	root.add_child(_main)
	# Se main.gd tiver erro de sintaxe, a cena carrega sem o script e o teste ficaria rodando para sempre.
	if not _main.has_method("_start_peek"):
		printerr("FUMAÇA: FALHOU (scenes/main.gd não carregou)")
		quit(1)


func _process(_delta: float) -> bool:
	_frames += 1
	if _main._phase != null:
		_phases_seen[_main._phase] = true
	# Dinheiro de sobra para o resultado não depender da sorte do lote (a semente da cena muda a cada execução).
	if _frames == 1:
		_main._session.money = 1000000
	# Aperta o botão principal a cada 10 quadros quando ele está ativo. No leilão, dá lance só nos lotes
	# pares (sempre ganha e abre) e deixa os ímpares para os rivais (cobre o caminho "rival levou").
	# No galpão, aperta uma vez por dia o primeiro botão de ação disponível na lista (oficina, preço ou vitrine).
	if _main._phase == _main.Phase.WORKSHOP and _workshop_day != _main._session.day and _frames % 10 == 5:
		_workshop_day = _main._session.day
		for row in _main._list.get_children():
			if row is HBoxContainer:
				for b in row.get_children():
					if b is Button and not b.disabled:
						b.pressed.emit()
						_workshop_uses += 1
						break
				break
	if _main._phase == _main.Phase.NIGHT and _main._session.day == 2 and not _night_done and _frames % 10 == 5:
		_night_done = true
		_main._start_back_room()
		_phases_seen[_main._phase] = true
		_main._buy("long_peek", "", "Espiada longa")
		_main._buy("rumor", "", "Boato")
		_main._start_night()
		_main._travel("bangkok")
	if _main._phase == _main.Phase.SEALED and _main._session.lot_index % 2 == 0:
		_main._sealed_box.value = _main._session.money  # tudo o que tem no envelope: leva o lote
	if _frames % 10 == 0 and _main._main_button.visible and not _main._main_button.disabled:
		var in_auction: bool = _main._phase == _main.Phase.AUCTION
		if not in_auction:
			_main._on_main_pressed()
			_presses += 1
		elif _main._session.lot_index % 2 == 0:
			# Com 7 lances por lote, o lance mínimo não garante vitória: um lance acima do orçamento de qualquer rival garante.
			_main._player_bid(900000)
			_presses += 1
	if _frames > 30000 or _main._session.day >= 4:
		print("Quadros: %d | botões apertados: %d | oficina usada: %d | dia: %d | dinheiro: %d | fases vistas: %s" % [
			_frames, _presses, _workshop_uses, _main._session.day, _main._session.money, str(_phases_seen.keys())])
		var ok: bool = _main._session.day >= 4 and _main._session.travel.current == "bangkok"
		for phase in [_main.Phase.OPENING, _main.Phase.WORKSHOP, _main.Phase.SHOP, _main.Phase.DAY_END,
				_main.Phase.NIGHT, _main.Phase.BACK_ROOM, _main.Phase.SEALED]:
			ok = ok and _phases_seen.has(phase)
		ok = ok and _workshop_uses > 0
		print("FUMAÇA: " + ("OK" if ok else "FALHOU"))
		quit(0 if ok else 1)
	return false
