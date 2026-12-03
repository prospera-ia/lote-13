extends Control
## Protótipo da fase 1: espiar o depósito, leilão às cegas e abertura das caixas.
## Visual provisório (caixas coloridas e texto). As regras ficam em scripts/core/;
## esta cena só mostra o estado e repassa os comandos do jogador.
## Controles: Espaço = ação principal (lance, abrir, continuar); Esc = desistir do leilão.

const ItemDB := preload("res://scripts/core/item_db.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")
const Auction := preload("res://scripts/core/auction.gd")

enum Phase { PEEK, AUCTION, SOLD, OPENING, DAY_END, BROKE }

const TICK_SECONDS_SKIP := 0.12 ## depois que o jogador desiste (o ritmo normal vem de data/auction.json)
const DOOR_SECONDS := 1.8       ## tempo da porta de enrolar subindo
const CALLS := ["Dou-lhe uma...", "Dou-lhe duas...", "Dou-lhe três..."]
const BOX_CLOSED := Color("#6b5a45")
const BOX_LIT := Color("#a08a66")

var _session
var _rarities: Dictionary
var _phase: Phase = Phase.PEEK
var _peek_left := 0.0
var _tick_left := 0.0
var _player_out := false
var _steps: Array = []
var _step_index := 0
var _revealing := false
var _found_value := 0
var _door_opening := false

var _status: Label
var _title: Label
var _big: Label
var _info: RichTextLabel
var _grid: GridContainer
var _main_button: Button
var _second_button: Button
var _flash: ColorRect
var _door: ColorRect
var _bid_row: HBoxContainer
var _quick_buttons: Array = []  ## botões +10%, +25%, +50%
var _custom_button: Button
var _custom_row: HBoxContainer
var _bid_box: SpinBox
var _custom_label: Label
var _custom_open := false
var _custom_left := 0.0
var _bids_label: Label
var _table_label: Label  ## caixa e lances restantes de cada um na mesa, para o jogador ver que é justo
var _token_button: Button


func _ready() -> void:
	var db = ItemDB.new()
	db.load_from()
	_rarities = JsonData.read("res://data/rarities.json")
	_session = GameSession.new(db, JsonData.read("res://data/auction.json"), JsonData.read("res://data/rivals.json"),
		_rarities, int(Time.get_unix_time_from_system()))
	_build_ui()
	_start_peek()


# ---------- montagem da tela ----------

func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	var bg := ColorRect.new()
	bg.color = Color("#1d1a17")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 48
	root.offset_top = 32
	root.offset_right = -48
	root.offset_bottom = -32
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	_status = _label(26, Color("#c9b99a"))
	root.add_child(_status)
	_title = _label(44, Color("#f3e6c8"))
	root.add_child(_title)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 32)
	root.add_child(middle)

	var unit := PanelContainer.new()
	unit.custom_minimum_size = Vector2(900, 0)
	unit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var unit_style := StyleBoxFlat.new()
	unit_style.bg_color = Color("#2b2621")
	unit_style.set_border_width_all(4)
	unit_style.border_color = Color("#4a4038")
	unit_style.set_content_margin_all(20)
	unit.add_theme_stylebox_override("panel", unit_style)
	middle.add_child(unit)
	# Palco simples (não é container) para a porta poder deslizar por cima das caixas.
	var stage := Control.new()
	stage.clip_contents = true
	unit.add_child(stage)
	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	_grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_grid)
	_door = _make_door()
	stage.add_child(_door)

	_info = RichTextLabel.new()
	_info.bbcode_enabled = true
	_info.scroll_following = true
	_info.custom_minimum_size = Vector2(760, 0)
	_info.add_theme_font_size_override("normal_font_size", 26)
	_info.add_theme_font_size_override("bold_font_size", 26)
	_info.add_theme_font_size_override("italics_font_size", 24)
	middle.add_child(_info)

	_big = _label(52, Color("#ffffff"))
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.custom_minimum_size = Vector2(0, 80)
	root.add_child(_big)

	_build_bid_row(root)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	root.add_child(buttons)
	_main_button = _button(buttons, _on_main_pressed)
	_second_button = _button(buttons, _on_second_pressed)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)


## Linhas do leilão. Os botões de lance rápido são a forma principal de dar lance (não exigem digitar);
## "Outro valor" abre um campo e pausa o leilão por alguns segundos para o jogador digitar com calma.
func _build_bid_row(root: Control) -> void:
	_table_label = _label(22, Color("#cdbb98"))
	_table_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_table_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_table_label.visible = false
	root.add_child(_table_label)
	_bid_row = HBoxContainer.new()
	_bid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bid_row.add_theme_constant_override("separation", 16)
	_bid_row.visible = false
	root.add_child(_bid_row)
	_bids_label = _label(26, Color("#f3e6c8"))
	_bids_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bid_row.add_child(_bids_label)
	var raises: Array = _session.config.get("quick_bid_raises", [0.1, 0.25, 0.5])
	for i in raises.size():
		var b := _bid_button(_bid_row, 250)
		b.pressed.connect(_on_quick_bid.bind(float(raises[i])))
		_quick_buttons.append(b)
	_custom_button = _bid_button(_bid_row, 230)
	_custom_button.pressed.connect(_open_custom_bid)
	_token_button = _bid_button(_bid_row, 330)
	_token_button.pressed.connect(_on_token_pressed)

	_custom_row = HBoxContainer.new()
	_custom_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_custom_row.add_theme_constant_override("separation", 16)
	_custom_row.visible = false
	root.add_child(_custom_row)
	var label := _label(28, Color("#c9b99a"))
	label.text = "Seu lance:"
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_custom_row.add_child(label)
	_bid_box = SpinBox.new()
	_bid_box.prefix = "US$"
	_bid_box.custom_minimum_size = Vector2(260, 60)
	_bid_box.get_line_edit().add_theme_font_size_override("font_size", 30)
	_bid_box.get_line_edit().text_submitted.connect(func(_t: String) -> void: _confirm_custom_bid())
	_custom_row.add_child(_bid_box)
	var ok := _bid_button(_custom_row, 260)
	ok.text = "Confirmar  [Enter]"
	ok.pressed.connect(_confirm_custom_bid)
	var cancel := _bid_button(_custom_row, 220)
	cancel.text = "Cancelar  [Esc]"
	cancel.pressed.connect(_close_custom_bid)
	_custom_label = _label(26, Color("#f2b01e"))
	_custom_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_custom_row.add_child(_custom_label)


func _bid_button(parent: Control, width: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(width, 60)
	b.add_theme_font_size_override("font_size", 24)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


## Porta de enrolar de metal: faixas horizontais e o número do box.
func _make_door() -> ColorRect:
	var door := ColorRect.new()
	door.color = Color("#7d8288")
	door.clip_contents = true
	door.set_anchors_preset(Control.PRESET_FULL_RECT)
	var slats := VBoxContainer.new()
	slats.set_anchors_preset(Control.PRESET_FULL_RECT)
	slats.add_theme_constant_override("separation", 22)
	door.add_child(slats)
	for i in 40:
		var slat := ColorRect.new()
		slat.color = Color("#5f6469")
		slat.custom_minimum_size = Vector2(0, 4)
		slats.add_child(slat)
	var number := _label(40, Color("#f2e9d8"))
	number.name = "Number"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	number.set_anchors_preset(Control.PRESET_FULL_RECT)
	door.add_child(number)
	return door


## Fecha a porta e a faz subir; a contagem para espiar só começa quando ela termina de abrir.
func _open_door() -> void:
	_door_opening = true
	_door.position.y = 0.0
	_door.visible = true
	var height: float = _door.get_parent().size.y
	if height <= 0.0:
		await get_tree().process_frame  # no primeiro lote a tela ainda não tem tamanho
		height = _door.get_parent().size.y
	var tween := create_tween()
	tween.tween_interval(0.5)
	tween.tween_property(_door, "position:y", -height * 0.12, 0.25).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_door, "position:y", -height * 0.08, 0.15)
	tween.tween_property(_door, "position:y", -height, DOOR_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void:
		_door.visible = false
		_door_opening = false)


func _skip_door() -> void:
	_door.visible = false
	_door_opening = false


func _label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(parent: Control, callback: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(520, 72)
	b.add_theme_font_size_override("font_size", 28)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _set_buttons(main_text: String, second_text: String = "") -> void:
	_main_button.text = main_text
	_main_button.visible = main_text != ""
	_main_button.disabled = false
	_second_button.text = second_text
	_second_button.visible = second_text != ""
	_bid_row.visible = _phase == Phase.AUCTION and not _player_out and not _custom_open
	_table_label.visible = _phase == Phase.AUCTION
	_custom_row.visible = _phase == Phase.AUCTION and _custom_open


func _update_status() -> void:
	var s = _session
	_status.text = "Dia %d   ·   Lote %d de %d   ·   Dinheiro: %s   ·   Proteção contra azar: +%d%%   ·   Fichas de lance extra: %d" % [
		s.day, mini(s.lot_index + 1, int(s.config["lots_per_day"])), int(s.config["lots_per_day"]),
		_money(s.money), int(s.luck.pity_bonus * 100), s.extra_bid_tokens]


## Desenha uma caixa por item do lote. visible_names: itens que a lanterna mostra.
func _draw_boxes(count: int, visible_names: Array = []) -> void:
	for child in _grid.get_children():
		child.queue_free()
	for i in count:
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(160, 120)
		var style := StyleBoxFlat.new()
		style.bg_color = BOX_LIT if i < visible_names.size() else BOX_CLOSED
		style.set_corner_radius_all(6)
		style.set_content_margin_all(8)
		box.add_theme_stylebox_override("panel", style)
		var text := _label(18, Color("#1d1a17"))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.text = visible_names[i] if i < visible_names.size() else "?"
		box.add_child(text)
		_grid.add_child(box)


# ---------- fases ----------

func _start_peek() -> void:
	if _session.money < int(_session.config["start_price"]):
		_show_broke()
		return
	_phase = Phase.PEEK
	_player_out = false
	var lot: Dictionary = _session.prepare_lot()
	_peek_left = float(_session.config["peek_seconds"])
	_update_status()
	_title.text = "A porta está subindo... Você pode olhar de fora, sem entrar."
	_door.get_node("Number").text = "BOX %d" % (100 + _session.day * 10 + _session.lot_index + 3)
	_open_door()
	var names: Array = []
	for item in lot["visible_items"]:
		names.append(item["name"])
	_draw_boxes(lot["items"].size(), names)
	var lines: Array = ["[b]O que dá para ver do dono:[/b]"]
	for hint in lot["hints"]:
		lines.append("  • %s" % hint)
	lines.append("")
	lines.append("[b]A lanterna mostra:[/b] %s" % ", ".join(PackedStringArray(names)))
	lines.append("[b]Volumes no depósito:[/b] %d" % lot["items"].size())
	lines.append("")
	lines.append("[b]Os rivais:[/b]")
	for t in lot["tells"]:
		lines.append("  • %s" % t["text"])
	_info.text = "\n".join(PackedStringArray(lines))
	_big.text = ""
	_set_buttons("Ir para o leilão  [Espaço]")


func _start_auction() -> void:
	_skip_door()
	_phase = Phase.AUCTION
	_session.start_auction()
	_tick_left = _tick_seconds()
	_title.text = "Leilão! Lance inicial: %s" % _money(int(_session.config["start_price"]))
	_info.text = "[b]Leiloeiro:[/b] Quem dá %s por este depósito?" % _money(_session.auction.next_bid())
	_refresh_auction()


## "Você: US$ 1.200 · 5 lances  |  Earl: US$ 2.000 · 7 lances ..." — o dinheiro que cada um ainda
## pode gastar hoje e os lances que restam neste lote. Todos seguem as mesmas regras, e o jogador vê isso.
func _table_text() -> String:
	var a = _session.auction
	var parts: Array = ["Você: %s · restam %d lances" % [_money(_session.money), a.bids_left(Auction.PLAYER)]]
	for r in _session.rivals:
		var first: String = r.display_name().split(",")[0]
		parts.append("%s: %s · restam %d" % [first, _money(maxi(r.budget_left, 0)), a.bids_left(r.id())])
	return "   |   ".join(parts)


func _refresh_auction() -> void:
	var a = _session.auction
	if a.leader == "":
		_big.text = "Sem lances ainda"
	else:
		_big.text = "%s  —  %s" % [_money(a.price), _session.rival_name(a.leader)]
	if _player_out:
		_set_buttons("Você desistiu deste lote...")
		_main_button.disabled = true
		return
	var can_quit: bool = a.leader != Auction.PLAYER
	var minimum: int = a.next_bid()
	_set_buttons("Lance mínimo: %s  [Espaço]" % _money(minimum), "Desistir  [Esc]" if can_quit else "")
	var left: int = a.bids_left(Auction.PLAYER)
	var can_bid: bool = a.player_can_bid(_session.money)
	_main_button.disabled = not can_bid
	if a.leader == Auction.PLAYER:
		_main_button.text = "Você está na frente"
	elif left == 0:
		_main_button.text = "Seus lances acabaram"
	elif minimum > _session.money:
		_main_button.text = "Dinheiro insuficiente"
	_bids_label.text = "Restam %d de %d lances" % [left, a.max_bids() + a.player_extra_bids]
	_table_label.text = _table_text()
	var raises: Array = _session.config.get("quick_bid_raises", [0.1, 0.25, 0.5])
	for i in _quick_buttons.size():
		var amount: int = a.quick_bid_amount(float(raises[i]))
		_quick_buttons[i].text = "+%d%%: %s  [%d]" % [roundi(float(raises[i]) * 100), _money(amount), i + 1]
		_quick_buttons[i].disabled = not a.player_can_bid(_session.money, amount)
	_custom_button.text = "Outro valor  [%d]" % (_quick_buttons.size() + 1)
	_custom_button.disabled = not can_bid
	_token_button.text = "Usar ficha: +1 lance (%d)" % _session.extra_bid_tokens
	_token_button.visible = left == 0 and _session.extra_bid_tokens > 0 and a.leader != Auction.PLAYER
	if _custom_open:  # enquanto digita, só valem Confirmar e Cancelar
		_main_button.visible = false
		_second_button.visible = false


func _on_quick_bid(raise: float) -> void:
	if _phase == Phase.AUCTION and not _player_out and not _custom_open:
		_player_bid(_session.auction.quick_bid_amount(raise))


## Abre o campo de valor livre e pausa o leilão (rivais e "dou-lhe uma" esperam).
func _open_custom_bid() -> void:
	var a = _session.auction
	if _phase != Phase.AUCTION or _player_out or _custom_open or not a.player_can_bid(_session.money):
		return
	_custom_open = true
	_custom_left = float(_session.config.get("custom_bid_seconds", 6))
	var minimum: int = a.next_bid()
	_bid_box.step = 1
	_bid_box.min_value = minimum
	_bid_box.max_value = maxi(minimum, _session.money)
	_bid_box.value = a.quick_bid_amount(0.1)
	_refresh_auction()
	var edit: LineEdit = _bid_box.get_line_edit()
	edit.grab_focus()
	edit.select_all()


func _confirm_custom_bid() -> void:
	if not _custom_open:
		return
	_bid_box.apply()
	var amount := int(_bid_box.value)
	_close_custom_bid()
	_player_bid(amount)


func _close_custom_bid() -> void:
	if not _custom_open:
		return
	_custom_open = false
	_bid_box.get_line_edit().release_focus()  # devolve o teclado para os atalhos do leilão
	_tick_left = maxf(_tick_left, 1.0)  # o leiloeiro respira antes de voltar a contar
	_refresh_auction()


func _on_token_pressed() -> void:
	if _session.use_extra_bid_token():
		_info.append_text("\n[color=#f2b01e][i]Você usou uma ficha de lance extra.[/i][/color]")
		_update_status()
		_refresh_auction()


func _process(delta: float) -> void:
	match _phase:
		Phase.PEEK:
			if _door_opening:
				return
			_title.text = "A porta subiu. Você pode olhar de fora, sem entrar."
			_peek_left -= delta
			_big.text = "Tempo para espiar: %d s" % ceili(maxf(_peek_left, 0.0))
			if _peek_left <= 0.0:
				_start_auction()
		Phase.AUCTION:
			if _custom_open:
				_custom_left -= delta
				_custom_label.text = "Leilão pausado: %d s" % ceili(maxf(_custom_left, 0.0))
				if _custom_left <= 0.0:
					_close_custom_bid()
				return
			_tick_left -= delta
			if _tick_left <= 0.0:
				_auction_tick()


func _auction_tick() -> void:
	var a = _session.auction
	var event: Dictionary = a.tick()
	match event.get("type", ""):
		"bid":
			_info.append_text("\n%s: %s!  [color=#8f8370](lance %d)[/color]" % [_session.rival_name(event["who"]),
				_money(event["amount"]), int(a.bids_used.get(event["who"], 0))])
		"call":
			_info.append_text("\n[i]%s[/i]" % CALLS[event["count"] - 1])
	if _player_out:
		_tick_left = TICK_SECONDS_SKIP
	else:
		_tick_left = _tick_seconds()
	if a.finished:
		_end_auction()
	else:
		_refresh_auction()


## Ritmo do leiloeiro (data/auction.json): acelera quando o lance esquenta.
func _tick_seconds() -> float:
	var cfg: Dictionary = _session.config
	var hot: bool = _session.auction != null and _session.auction.price >= int(cfg["hot_price"])
	return float(cfg["tick_seconds_hot"] if hot else cfg["tick_seconds"])


## amount < 0 = lance mínimo.
func _player_bid(amount: int = -1) -> void:
	var a = _session.auction
	if a.player_bid(_session.money, amount):
		_info.append_text("\n[color=#f2d16b][b]Você: %s![/b][/color]" % _money(a.price))
		_tick_left = _tick_seconds()
		_refresh_auction()


func _end_auction() -> void:
	_phase = Phase.SOLD
	var a = _session.auction
	_session.settle_auction()
	_update_status()
	var lot: Dictionary = _session.lot
	if _session.player_won():
		_title.text = "VENDIDO! O depósito é seu."
		_big.text = "Você pagou %s" % _money(a.price)
		_set_buttons("Abrir o depósito  [Espaço]")
		return
	if a.leader == "":
		_title.text = "Ninguém deu lance."
		_big.text = ""
	else:
		_title.text = "VENDIDO para %s, por %s" % [_session.rival_name(a.leader), _money(a.price)]
		_big.text = "Valor real do que tinha dentro: %s" % _money(int(lot["total_value"]))
	# Mostrar o que o rival levou ensina o jogador a ler as pistas.
	var lines: Array = ["\n\n[b]O dono era: %s. Dentro tinha:[/b]" % lot["profile_name"]]
	for item in lot["items"]:
		lines.append("  • [color=%s]%s[/color] %s" % [_color_of(item), item["name"], _money(int(item["base_value"]))])
	_info.append_text("\n".join(PackedStringArray(lines)))
	_set_buttons("Próximo lote  [Espaço]")


func _start_opening() -> void:
	_phase = Phase.OPENING
	_steps = _session.open_lot()
	_step_index = 0
	_found_value = 0
	_revealing = false
	_update_status()
	_title.text = "No galpão. Hora de abrir tudo. (O dono era: %s)" % _session.lot["profile_name"]
	_draw_boxes(_steps.size())
	_info.text = ""
	_update_opening_tally()
	_set_buttons("Abrir a próxima  [Espaço]")


func _update_opening_tally() -> void:
	var paid: int = _session.auction.price
	var profit := _found_value - paid
	var sign := "+" if profit >= 0 else "−"
	_big.text = "Pago: %s   ·   Achado: %s   ·   Lucro: %s%s" % [_money(paid), _money(_found_value), sign, _money(absi(profit))]


## Revela um item: suspense proporcional à raridade, depois cor, brilho e nome.
func _reveal_next() -> void:
	if _revealing or _step_index >= _steps.size():
		return
	_revealing = true
	_main_button.disabled = true
	var step: Dictionary = _steps[_step_index]
	var box: PanelContainer = _grid.get_child(_step_index)
	var text: Label = box.get_child(0)
	text.text = "abrindo..."
	_title.text = "Abrindo: %s..." % step["container"]
	var shake := create_tween().set_loops(int(step["pause"] / 0.1))
	shake.tween_property(box, "rotation", 0.06, 0.05)
	shake.tween_property(box, "rotation", -0.06, 0.05)
	await get_tree().create_timer(step["pause"]).timeout
	shake.kill()
	box.rotation = 0.0

	var color := Color(step["color"])
	var style: StyleBoxFlat = box.get_theme_stylebox("panel").duplicate()
	style.bg_color = color
	box.add_theme_stylebox_override("panel", style)
	text.text = "%s\n%s" % [step["item"]["name"], _money(int(step["item"]["base_value"]))]
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(1.25, 1.25)
	create_tween().tween_property(box, "scale", Vector2.ONE, 0.3)
	_flash_screen(color, float(step["pause"]))

	_found_value += int(step["item"]["base_value"])
	_title.text = "%s!  %s" % [str(step["label"]).to_upper(), step["item"]["name"]]
	_info.append_text("[color=%s][b]%s[/b][/color]  %s  %s\n" % [step["color"], step["label"], step["item"]["name"], _money(int(step["item"]["base_value"]))])
	_update_opening_tally()
	_step_index += 1
	_revealing = false
	if _step_index >= _steps.size():
		_finish_opening()
	else:
		_main_button.disabled = false


## Brilho na tela: quanto mais longa a pausa (mais raro), mais forte e mais demorado.
func _flash_screen(color: Color, pause: float) -> void:
	var strength := clampf(pause / 3.0, 0.08, 0.7)
	_flash.color = Color(color.r, color.g, color.b, strength)
	create_tween().tween_property(_flash, "color:a", 0.0, 0.3 + pause * 0.4)


func _finish_opening() -> void:
	var profit: int = _found_value - _session.auction.price
	_title.text = "Lote fechado com %s de %s." % ["lucro" if profit >= 0 else "prejuízo", _money(absi(profit))]
	_info.append_text("\n[i]Provisório: tudo é vendido na hora pelo valor de mercado. A loja vem depois.[/i]")
	if _session.roll_extra_bid_token():
		_info.append_text("\n[color=#f2b01e][b]No fundo de uma gaveta: uma FICHA DE LANCE EXTRA![/b] Use quando seus lances acabarem.[/color]")
		_update_status()
	_set_buttons("Próximo lote  [Espaço]")


func _next_lot() -> void:
	_session.advance_lot()
	if _session.is_day_over():
		_show_day_end()
	else:
		_start_peek()


func _show_day_end() -> void:
	_phase = Phase.DAY_END
	_update_status()
	_title.text = "Fim do dia %d" % _session.day
	_draw_boxes(0)
	var lines: Array = []
	var n := 1
	for entry in _session.day_log:
		var who: String = _session.rival_name(entry["winner"])
		if entry["winner"] == "":
			lines.append("Lote %d (%s): ninguém comprou. Valia %s." % [n, entry["profile_name"], _money(entry["value"])])
		else:
			lines.append("Lote %d (%s): %s pagou %s. Valia %s." % [n, entry["profile_name"], who, _money(entry["price"]), _money(entry["value"])])
		n += 1
	_info.text = "\n".join(PackedStringArray(lines))
	_big.text = "Dinheiro no fim do dia: %s" % _money(_session.money)
	_set_buttons("Começar o dia %d  [Espaço]" % (_session.day + 1))


func _show_broke() -> void:
	_phase = Phase.BROKE
	_title.text = "Sem dinheiro nem para o lance inicial."
	_big.text = "Fim da partida no dia %d" % _session.day
	_set_buttons("Recomeçar  [Espaço]")


# ---------- comandos ----------

func _on_main_pressed() -> void:
	match _phase:
		Phase.PEEK:
			_start_auction()
		Phase.AUCTION:
			if not _player_out:
				_player_bid()
		Phase.SOLD:
			if _session.player_won():
				_start_opening()
			else:
				_next_lot()
		Phase.OPENING:
			if _step_index >= _steps.size():
				_next_lot()
			else:
				_reveal_next()
		Phase.DAY_END:
			_session.start_next_day()
			_start_peek()
		Phase.BROKE:
			get_tree().reload_current_scene()


func _on_second_pressed() -> void:
	if _phase == Phase.AUCTION and not _player_out:
		_player_out = true
		_info.append_text("\n[i]Você desistiu. O leilão segue sem você.[/i]")
		_tick_left = TICK_SECONDS_SKIP
		_refresh_auction()


## Esc no campo de valor livre cancela (o campo de texto ficaria com a tecla).
func _input(event: InputEvent) -> void:
	if _custom_open and event.is_action_pressed("ui_cancel"):
		_close_custom_bid()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _phase == Phase.AUCTION and not _custom_open and event is InputEventKey and event.pressed and not event.echo:
		var n: int = event.keycode - KEY_1
		if n >= 0 and n < _quick_buttons.size():
			if not _quick_buttons[n].disabled:
				_quick_buttons[n].emit_signal("pressed")
			return
		if n == _quick_buttons.size():
			_open_custom_bid()
			get_viewport().set_input_as_handled()  # o "4" não vai parar dentro do campo
			return
	if _custom_open:
		return
	if event.is_action_pressed("ui_accept") and _main_button.visible and not _main_button.disabled:
		_on_main_pressed()
	elif event.is_action_pressed("ui_cancel") and _second_button.visible:
		_on_second_pressed()


# ---------- formatação ----------

func _money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return "%sUS$ %s%s" % ["-" if value < 0 else "", digits, out]


func _color_of(item: Dictionary) -> String:
	return _rarities["rarities"].get(item["rarity"], {}).get("color", "#ffffff")
