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
var _bid_box: SpinBox
var _bids_label: Label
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


## Linha do leilão: valor do lance (o jogador digita ou usa as setas), lances restantes e ficha extra.
func _build_bid_row(root: Control) -> void:
	_bid_row = HBoxContainer.new()
	_bid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_bid_row.add_theme_constant_override("separation", 24)
	_bid_row.visible = false
	root.add_child(_bid_row)
	var label := _label(28, Color("#c9b99a"))
	label.text = "Seu lance:"
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bid_row.add_child(label)
	_bid_box = SpinBox.new()
	_bid_box.prefix = "US$"
	_bid_box.custom_minimum_size = Vector2(260, 64)
	_bid_box.get_line_edit().add_theme_font_size_override("font_size", 30)
	_bid_box.value_changed.connect(func(_v: float) -> void: _update_bid_button())
	_bid_box.get_line_edit().text_submitted.connect(_on_bid_text_submitted)
	_bid_row.add_child(_bid_box)
	_bids_label = _label(28, Color("#f3e6c8"))
	_bids_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bid_row.add_child(_bids_label)
	_token_button = Button.new()
	_token_button.custom_minimum_size = Vector2(380, 64)
	_token_button.add_theme_font_size_override("font_size", 24)
	_token_button.focus_mode = Control.FOCUS_NONE
	_token_button.pressed.connect(_on_token_pressed)
	_bid_row.add_child(_token_button)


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
	_bid_row.visible = _phase == Phase.AUCTION and not _player_out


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
	_set_buttons("Dar lance  [Espaço]", "Desistir  [Esc]" if can_quit else "")
	# O campo do lance nunca fica abaixo do mínimo atual; acima dele, vale o que o jogador escolheu.
	var minimum: int = a.next_bid()
	_bid_box.step = a.increment_for(minimum)
	_bid_box.min_value = minimum
	_bid_box.max_value = maxi(minimum, _session.money)
	if _bid_box.value < minimum:
		_bid_box.value = minimum
	var left: int = a.bids_left(Auction.PLAYER)
	_bids_label.text = "Lances restantes: %d de %d" % [left, a.max_bids() + a.player_extra_bids]
	_token_button.text = "Usar ficha: +1 lance (%d)" % _session.extra_bid_tokens
	_token_button.visible = left == 0 and _session.extra_bid_tokens > 0 and a.leader != Auction.PLAYER
	_update_bid_button()


## Atualiza o botão principal do leilão com o valor escolhido no campo.
func _update_bid_button() -> void:
	var a = _session.auction
	if _phase != Phase.AUCTION or a == null or _player_out:
		return
	var amount := int(_bid_box.value)
	_main_button.text = "Dar lance: %s  [Espaço]" % _money(amount)
	_main_button.disabled = not a.player_can_bid(_session.money, amount)
	if a.leader == Auction.PLAYER:
		_main_button.text = "Você está na frente"
	elif a.bids_left(Auction.PLAYER) == 0:
		_main_button.text = "Seus lances acabaram"
	elif amount > _session.money:
		_main_button.text = "Dinheiro insuficiente"


func _on_bid_text_submitted(_text: String) -> void:
	_bid_box.apply()
	_bid_box.get_line_edit().release_focus()  # devolve o Espaço para o botão de lance
	if not _main_button.disabled:
		_player_bid()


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


func _player_bid() -> void:
	var a = _session.auction
	if a.player_bid(_session.money, int(_bid_box.value)):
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


func _unhandled_input(event: InputEvent) -> void:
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
