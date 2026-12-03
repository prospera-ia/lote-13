extends Control
## Protótipo: o ciclo do dia inteiro. Manhã: espiar, leilão às cegas e abertura das caixas.
## Tarde: galpão (oficina e vitrine). Depois: loja com clientes. Fechamento: resumo e, no domingo, a dívida.
## Noite: o Porão (loja clandestina) e o mapa para viajar ao Rio de Janeiro ou a Bangkok.
## Visual provisório (caixas coloridas e texto). As regras ficam em scripts/core/;
## esta cena só mostra o estado e repassa os comandos do jogador.
## Controles: Espaço = ação principal (lance, abrir, continuar, aceitar); Esc = desistir do leilão ou recusar oferta.

const ItemDB := preload("res://scripts/core/item_db.gd")
const JsonData := preload("res://scripts/core/json_data.gd")
const GameSession := preload("res://scripts/core/game_session.gd")
const Auction := preload("res://scripts/core/auction.gd")

enum Phase { PEEK, AUCTION, SOLD, OPENING, WORKSHOP, SHOP, DAY_END, BROKE, NIGHT, BACK_ROOM, SEALED }

const TICK_SECONDS_SKIP := 0.12 ## depois que o jogador desiste (o ritmo normal vem de data/auction.json)
const DOOR_SECONDS := 1.8       ## tempo da porta de enrolar subindo
const CALLS := ["Dou-lhe uma...", "Dou-lhe duas...", "Dou-lhe três..."]
const BOX_CLOSED := Color("#6b5a45")
const BOX_LIT := Color("#a08a66")
const SHOP_TICK_SECONDS := 1.6  ## tempo entre um cliente e outro na loja
const ENVELOPE_SECONDS := 1.1   ## tempo entre a abertura de um envelope e outro (Bangkok)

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
var _shop_left := 0.0
var _auction_note := ""  ## aviso da manhã que aparece no galpão (por exemplo, sem dinheiro para leilão)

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
var _unit: PanelContainer
var _list_scroll: ScrollContainer
var _list: VBoxContainer
var _bg: ColorRect
var _sealed_row: HBoxContainer
var _sealed_box: SpinBox
var _night_note := ""  ## o que aconteceu no Porão ou no mapa, mostrado no alto da lista da noite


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
	_bg = bg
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
	_unit = unit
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

	# Lista do galpão (estoque com oficina, preço e vitrine). Só aparece à tarde.
	_list_scroll = ScrollContainer.new()
	_list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.visible = false
	middle.add_child(_list_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_list_scroll.add_child(_list)

	_big = _label(52, Color("#ffffff"))
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.custom_minimum_size = Vector2(0, 80)
	root.add_child(_big)

	_build_bid_row(root)
	_build_sealed_row(root)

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


## Linha do leilão de envelope (Bangkok): sem relógio, então dá para digitar com calma.
func _build_sealed_row(root: Control) -> void:
	_sealed_row = HBoxContainer.new()
	_sealed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_sealed_row.add_theme_constant_override("separation", 16)
	_sealed_row.visible = false
	root.add_child(_sealed_row)
	var label := _label(28, Color("#c9b99a"))
	label.text = "Valor no envelope:"
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_sealed_row.add_child(label)
	for step in [-100, -10]:
		var b := _bid_button(_sealed_row, 90)
		b.text = str(step)
		b.pressed.connect(func() -> void: _sealed_box.value += step)
	_sealed_box = SpinBox.new()
	_sealed_box.prefix = "US$"
	_sealed_box.step = 10
	_sealed_box.custom_minimum_size = Vector2(260, 60)
	_sealed_box.get_line_edit().add_theme_font_size_override("font_size", 30)
	# Enter no campo confirma o valor e devolve o teclado (Espaço entrega o envelope).
	_sealed_box.get_line_edit().text_submitted.connect(func(_t: String) -> void:
		_sealed_box.apply()
		_sealed_box.get_line_edit().release_focus())
	_sealed_row.add_child(_sealed_box)
	for step in [10, 100]:
		var b := _bid_button(_sealed_row, 90)
		b.text = "+%d" % step
		b.pressed.connect(func() -> void: _sealed_box.value += step)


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
	_sealed_row.visible = _phase == Phase.SEALED and _session.auction != null and not _session.auction.finished
	_table_label.visible = _phase == Phase.AUCTION
	_custom_row.visible = _phase == Phase.AUCTION and _custom_open


func _update_status() -> void:
	var s = _session
	var lots: int = s.lots_today()
	var moment := "Lote %d de %d" % [mini(s.lot_index + 1, lots), lots]
	if s.is_private_lot():
		moment = "Leilão privado"
	if _phase == Phase.WORKSHOP:
		moment = "Tarde no galpão"
	elif _phase == Phase.SHOP:
		moment = "Loja aberta"
	elif _phase == Phase.DAY_END:
		moment = "Fechamento"
	elif _phase in [Phase.NIGHT, Phase.BACK_ROOM]:
		moment = "Noite"
	var debt_text := "Dívida quitada!"
	if s.debt.remaining > 0:
		var days_left: int = s.debt.days_until_due(s.day)
		debt_text = "Parcela de domingo: %s (%s)" % [_money(s.debt.amount_due()),
			"vence hoje" if days_left == 0 else "faltam %d dias" % days_left]
	var city: Dictionary = s.travel.city()
	_status.text = "%s   ·   %s, dia %d   ·   %s   ·   Dinheiro: %s   ·   %s   ·   Azar: +%d%%   ·   Fichas: %d" % [
		city["name"], s.debt.weekday_name(s.day), s.day, moment, _money(s.money), debt_text, int(s.luck.pity_bonus * 100), s.extra_bid_tokens]
	# Placeholder da arte: cada cidade tinge o fundo com a sua cor.
	_bg.color = Color("#1d1a17").lerp(Color(city.get("color", "#1d1a17")), 0.18)


## Alterna o meio da tela entre o depósito (caixas + texto) e a lista do galpão.
func _show_list(on: bool) -> void:
	_unit.visible = not on
	_info.visible = not on
	_list_scroll.visible = on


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
	if _session.is_broke():
		_show_broke()
		return
	if _session.money < int(_session.config["start_price"]):
		_session.skip_rest_of_auctions()
		_auction_note = "Sem dinheiro nem para o lance inicial: hoje não deu para ir aos leilões. Venda alguma coisa!"
		_start_workshop()
		return
	_show_list(false)
	_phase = Phase.PEEK
	_player_out = false
	var lot: Dictionary = _session.prepare_lot()
	_peek_left = _session.peek_seconds()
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
	for r in _session.rivals:
		var file: Dictionary = _session.rival_file(r.id())
		if not file.is_empty():
			var ceiling := int(file["ceiling"])
			var pays := "não quer este lote" if ceiling <= 0 else "paga até %s por este lote" % _money(ceiling)
			lines.append("  [color=#b48ae0]Ficha do Porão: %s %s e entende de %s.[/color]" % [
				file["name"], pays, ", ".join(PackedStringArray(file["specialties"])) if not file["specialties"].is_empty() else "um pouco de tudo"])
	if lot.get("private", false):
		lines.insert(0, "[color=#b48ae0][b]Leilão privado (convite do Porão):[/b] mais chance de coisa rara, e os rivais vieram com todo o caixa.[/color]\n")
	if _session.travel.is_sealed():
		lines.append("")
		lines.append("[i]Aqui o leilão é silencioso: cada um escreve um único lance num envelope. Quem escreveu mais leva e paga o que escreveu.[/i]")
	_info.text = "\n".join(PackedStringArray(lines))
	_big.text = ""
	_set_buttons("Ir para o leilão  [Espaço]")


func _start_auction() -> void:
	_skip_door()
	_session.start_auction()
	if _session.auction.is_sealed():
		_start_sealed()
		return
	_phase = Phase.AUCTION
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
		Phase.SHOP:
			if not _session.shop.pending_offer.is_empty() or not _session.shop_has_customers():
				return
			_shop_left -= delta
			if _shop_left <= 0.0:
				_shop_tick()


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
	var cfg: Dictionary = _session.auction.config if _session.auction != null else _session.config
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
	var entry: Dictionary = step["entry"]
	var value: int = _session.value_of(entry)
	text.text = "%s\n%s · %s" % [step["item"]["name"], _session.workshop.condition_label(entry["condition"]), _money(value)]
	box.pivot_offset = box.size / 2.0
	box.scale = Vector2(1.25, 1.25)
	create_tween().tween_property(box, "scale", Vector2.ONE, 0.3)
	_flash_screen(color, float(step["pause"]))

	_found_value += value
	_title.text = "%s!  %s" % [str(step["label"]).to_upper(), step["item"]["name"]]
	_info.append_text("[color=%s][b]%s[/b][/color]  %s  (%s)  %s\n" % [step["color"], step["label"], step["item"]["name"],
		_session.workshop.condition_label(entry["condition"]), _money(value)])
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
	_title.text = "Achou %s num lote de %s (%s de %s, se vender pelo valor)." % [_money(_found_value),
		_money(_session.auction.price), "lucro" if profit >= 0 else "prejuízo", _money(absi(profit))]
	_info.append_text("\n[i]Tudo foi para o galpão. À tarde você limpa, conserta, põe preço e monta a vitrine.[/i]")
	if _session.roll_extra_bid_token():
		_info.append_text("\n[color=#f2b01e][b]No fundo de uma gaveta: uma FICHA DE LANCE EXTRA![/b] Use quando seus lances acabarem.[/color]")
		_update_status()
	_set_buttons("Próximo lote  [Espaço]")


func _next_lot() -> void:
	_session.advance_lot()
	if _session.is_day_over():
		_start_workshop()
	else:
		_start_peek()


# ---------- tarde: galpão (oficina e vitrine) ----------

func _start_workshop() -> void:
	_phase = Phase.WORKSHOP
	_skip_door()
	_session.fill_display()
	_show_list(true)
	_title.text = "Tarde no galpão: conserte, ponha preço e monte a vitrine."
	_refresh_workshop()


## Redesenha a lista do estoque. Chamada depois de cada ação do jogador.
func _refresh_workshop() -> void:
	_update_status()
	var s = _session
	for child in _list.get_children():
		child.queue_free()
	var head := _label(24, Color("#c9b99a"))
	head.text = "Bancada: %d h livres hoje   ·   Vitrine: %d de %d lugares   ·   Estoque: %d itens" % [
		s.workshop.hours_left, s.displayed().size(), int(s.shop.config["display_slots"]), s.inventory.size()]
	if _auction_note != "":
		head.text = _auction_note + "\n" + head.text
	_list.add_child(head)
	if s.inventory.is_empty():
		var empty := _label(26, Color("#f3e6c8"))
		empty.text = "O galpão está vazio. Ganhe um leilão amanhã para ter o que vender."
		_list.add_child(empty)
	# Vitrine primeiro, depois o resto; dentro de cada grupo, os mais valiosos no alto.
	var items: Array = s.inventory.duplicate()
	items.sort_custom(func(a, b):
		if a["on_display"] != b["on_display"]:
			return a["on_display"]
		return s.value_of(a) > s.value_of(b))
	for entry in items:
		_list.add_child(_workshop_row(entry))
	var junk: Array = s.inventory.filter(func(e): return not e["on_display"] and e["item"]["rarity"] == "common")
	var junk_total := 0
	for e in junk:
		junk_total += s.shop.pawn_price(s.value_of(e))
	_big.text = "Valor do que está na vitrine: %s" % _money(_shelf_value())
	_set_buttons("Abrir a loja  [Espaço]",
		"Ferro-velho: %d tralhas por %s" % [junk.size(), _money(junk_total)] if not junk.is_empty() else "")


func _shelf_value() -> int:
	var total := 0
	for e in _session.displayed():
		total += int(e["price"])
	return total


## Uma linha do estoque: nome, estado, valor, etiqueta e os botões de cada ação.
func _workshop_row(entry: Dictionary) -> Control:
	var s = _session
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var desc := _label(20, Color(_color_of(entry["item"])))
	desc.custom_minimum_size = Vector2(560, 0)
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.text = "%s%s  ·  %s  ·  vale %s  ·  etiqueta %s" % ["[VITRINE] " if entry["on_display"] else "",
		entry["item"]["name"], s.workshop.condition_label(entry["condition"]), _money(s.value_of(entry)), _money(int(entry["price"]))]
	row.add_child(desc)
	for action_id in s.workshop.actions_for(entry):
		var info: Dictionary = s.workshop.action_info(action_id)
		var cost: int = s.workshop.action_cost(entry, action_id)
		var text := "%s (%dh" % [info["label"], int(info["hours"])]
		if cost > 0:
			text += ", " + _money(cost)
		if float(info["chance"]) < 1.0:
			text += ", %d%% de chance" % roundi(float(info["chance"]) * 100)
		var b := _small_button(row, text + ")", func() -> void: _do_workshop(entry, action_id))
		b.disabled = not s.workshop.can_apply(entry, action_id, s.money)
	_small_button(row, "−", func() -> void:
		s.change_price(entry, -1)
		_refresh_workshop())
	_small_button(row, "+", func() -> void:
		s.change_price(entry, 1)
		_refresh_workshop())
	var shelf_text := "Tirar da vitrine" if entry["on_display"] else "Pôr na vitrine"
	var shelf := _small_button(row, shelf_text, func() -> void:
		s.set_on_display(entry, not entry["on_display"])
		_refresh_workshop())
	shelf.disabled = not entry["on_display"] and s.display_free_slots() <= 0
	_small_button(row, "Penhor %s" % _money(s.shop.pawn_price(s.value_of(entry))), func() -> void:
		s.pawn(entry)
		_refresh_workshop())
	return row


func _small_button(parent: Control, text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(44, 44)
	b.add_theme_font_size_override("font_size", 18)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _do_workshop(entry: Dictionary, action_id: String) -> void:
	var r: Dictionary = _session.workshop_apply(entry, action_id)
	if r["ok"]:
		if r["success"]:
			_auction_note = "%s: %s ficou %s. Agora vale %s." % [_session.workshop.action_info(action_id)["label"],
				entry["item"]["name"], _session.workshop.condition_label(entry["condition"]).to_lower(), _money(r["value_after"])]
			_flash_screen(Color("#4caf50"), 0.6)
		else:
			_auction_note = "Não deu certo: %s continua %s. Só dá para tentar uma vez." % [entry["item"]["name"],
				_session.workshop.condition_label(entry["condition"]).to_lower()]
	_refresh_workshop()


# ---------- loja ----------

func _start_shop() -> void:
	_phase = Phase.SHOP
	_auction_note = ""
	_show_list(false)
	_session.open_shop()
	_shop_left = 0.5
	_title.text = "Loja aberta! Os clientes estão chegando."
	_draw_shelf()
	_info.text = "[b]Balcão:[/b]"
	_refresh_shop()


## Mostra a vitrine nas caixas do palco: nome e preço de cada item exposto.
func _draw_shelf() -> void:
	for child in _grid.get_children():
		child.queue_free()
	for entry in _session.displayed():
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(160, 120)
		var style := StyleBoxFlat.new()
		style.bg_color = Color(_color_of(entry["item"])).darkened(0.25)
		style.set_corner_radius_all(6)
		style.set_content_margin_all(8)
		box.add_theme_stylebox_override("panel", style)
		var text := _label(17, Color("#ffffff"))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.text = "%s\n%s" % [entry["item"]["name"], _money(int(entry["price"]))]
		box.add_child(text)
		_grid.add_child(box)


func _refresh_shop() -> void:
	_update_status()
	var s = _session
	var waiting: int = s.shop.customers_left()
	_big.text = "Clientes que ainda vão entrar: %d   ·   Vendido hoje: %s" % [waiting, _money(int(s.day_stats["sales"]))]
	if not s.shop.pending_offer.is_empty():
		_set_buttons("Aceitar %s  [Espaço]" % _money(int(s.shop.pending_offer["offer"])), "Recusar  [Esc]")
	elif waiting > 0:
		_set_buttons("Atendendo...")
		_main_button.disabled = true
	else:
		_title.text = "O movimento acabou por hoje."
		_set_buttons("Fechar a loja  [Espaço]")


func _shop_tick() -> void:
	var ev: Dictionary = _session.shop_next()
	var who: String = ev["customer"]["label"]
	match ev.get("type", ""):
		"sale":
			_info.append_text("\n[color=#7fd17f]%s levou [b]%s[/b] por %s.[/color]" % [who, ev["entry"]["item"]["name"], _money(int(ev["price"]))])
			_flash_screen(Color("#4caf50"), 0.5)
			_draw_shelf()
		"offer":
			var line: String = ev["customer"]["offer_line"] % _money(int(ev["offer"]))
			_title.text = "Contraproposta pelo %s (etiqueta: %s)" % [ev["entry"]["item"]["name"], _money(int(ev["price"]))]
			_info.append_text("\n%s, sobre o [b]%s[/b]: %s" % [who, ev["entry"]["item"]["name"], line])
		"leave":
			_info.append_text("\n[i]%s olhou %s (%s) e achou caro.[/i]" % [who, ev["entry"]["item"]["name"], _money(int(ev["price"]))])
		"empty":
			_info.append_text("\n[i]%s olhou a vitrine vazia e foi embora.[/i]" % who)
	_shop_left = SHOP_TICK_SECONDS
	_refresh_shop()


func _answer_offer(accept: bool) -> void:
	var ev: Dictionary = _session.shop_answer_offer(accept)
	if accept:
		_info.append_text("\n[color=#7fd17f]Fechado: %s por %s.[/color]" % [ev["entry"]["item"]["name"], _money(int(ev["offer"]))])
		_draw_shelf()
	else:
		_info.append_text("\n[i]Você recusou. O cliente foi embora.[/i]")
	_title.text = "Loja aberta."
	_shop_left = SHOP_TICK_SECONDS
	_refresh_shop()


# ---------- fechamento ----------

func _show_day_end() -> void:
	_phase = Phase.DAY_END
	var summary: Dictionary = _session.close_day()
	_update_status()
	_show_list(false)
	_title.text = "Fim do dia %d (%s)" % [_session.day, _session.debt.weekday_name(_session.day)]
	_draw_boxes(0)
	var lines: Array = ["[b]Leilões:[/b]"]
	var n := 1
	for entry in _session.day_log:
		var who: String = _session.rival_name(entry["winner"])
		if entry["winner"] == "":
			lines.append("  Lote %d (%s): ninguém comprou. Valia %s." % [n, entry["profile_name"], _money(entry["value"])])
		else:
			lines.append("  Lote %d (%s): %s pagou %s. Valia %s." % [n, entry["profile_name"], who, _money(entry["price"]), _money(entry["value"])])
		n += 1
	if _session.day_log.is_empty():
		lines.append("  Hoje você não foi a nenhum leilão.")
	lines.append("")
	lines.append("[b]Contas do dia:[/b]")
	lines.append("  Pago em leilões: %s" % _money(int(summary["spent_auctions"])))
	lines.append("  Material da oficina: %s" % _money(int(summary["spent_workshop"])))
	lines.append("  Vendas (loja, penhor e ferro-velho): %s" % _money(int(summary["sales"])))
	if int(summary["back_room"]) > 0:
		lines.append("  Gasto no Porão: %s" % _money(int(summary["back_room"])))
	if int(summary["travel"]) > 0:
		lines.append("  Passagem: %s" % _money(int(summary["travel"])))
	if int(summary["lodging"]) > 0:
		lines.append("  Hospedagem em %s: %s" % [_session.travel.city()["name"], _money(int(summary["lodging"]))])
	lines.append("  No galpão: %d itens, valendo %s" % [int(summary["stock_count"]), _money(int(summary["stock_value"]))])
	var debt: Dictionary = summary["debt"]
	if not debt.is_empty():
		lines.append("")
		if not debt["missed"]:
			lines.append("[color=#7fd17f][b]Domingo: parcela de %s paga.[/b][/color] Falta %s da dívida do tio Ray." % [
				_money(int(debt["paid"])), _money(int(debt["remaining"]))])
		else:
			lines.append("[color=#e07b6a][b]Domingo: a parcela atrasou.[/b][/color] Você pagou %s de %s. Juros de %s." % [
				_money(int(debt["paid"])), _money(int(debt["due"])), _money(int(debt["interest"]))])
			lines.append("[i]À noite, um homem de terno do dono da rede de depósitos passou devagar na frente da loja. Não disse nada. Só anotou alguma coisa.[/i]")
		if int(debt["remaining"]) == 0:
			lines.append("[color=#f2d16b][b]A dívida do tio Ray está quitada![/b][/color]")
	_info.text = "\n".join(PackedStringArray(lines))
	_big.text = "Dinheiro no fim do dia: %s" % _money(_session.money)
	_set_buttons("Cair a noite  [Espaço]")


func _show_broke() -> void:
	_phase = Phase.BROKE
	_show_list(false)
	_title.text = "Sem dinheiro nem para o lance inicial."
	_big.text = "Fim da partida no dia %d" % _session.day
	_set_buttons("Recomeçar  [Espaço]")


# ---------- leilão de envelope (Bangkok) ----------

func _start_sealed() -> void:
	_phase = Phase.SEALED
	var a = _session.auction
	_title.text = "Leilão silencioso. Escreva um único lance e entregue o envelope."
	_info.text = "[b]Leiloeira:[/b] Os envelopes abrem todos juntos. Quem escreveu mais leva e paga o que escreveu. Empate fica com quem entregou antes.\n"
	_sealed_box.min_value = a.min_bid()
	_sealed_box.max_value = maxi(a.min_bid(), _session.money)
	_sealed_box.value = a.min_bid()
	_big.text = "Mínimo: %s   ·   Seu dinheiro: %s" % [_money(a.min_bid()), _money(_session.money)]
	_set_buttons("Entregar envelope  [Espaço]", "Não participar  [Esc]")
	_main_button.disabled = _session.money < a.min_bid()


## Entrega o envelope (0 = não participa) e abre um por um, do menor para o maior.
func _submit_envelope(amount: int) -> void:
	var a = _session.auction
	if a.finished or not a.player_submit(_session.money, amount):
		return
	_set_buttons("Abrindo os envelopes...")
	_main_button.disabled = true
	_info.append_text("\n[i]%s[/i]" % ("Você entregou o seu envelope." if amount > 0 else "Você não participou deste lote."))
	for env in a.envelopes:
		await get_tree().create_timer(ENVELOPE_SECONDS).timeout
		var mine: bool = env["who"] == a.PLAYER
		_info.append_text("\n%s%s: %s%s" % ["[color=#f2d16b][b]" if mine else "", _session.rival_name(env["who"]),
			_money(int(env["amount"])), "[/b][/color]" if mine else ""])
		_big.text = "Maior envelope até agora: %s" % _money(int(env["amount"]))
	if a.envelopes.is_empty():
		await get_tree().create_timer(ENVELOPE_SECONDS).timeout
	_end_auction()


# ---------- noite: o Porão e o mapa ----------

func _start_night() -> void:
	_phase = Phase.NIGHT
	_show_list(true)
	_title.text = "Noite. A cidade fecha; algumas portas abrem."
	_refresh_night()


func _refresh_night() -> void:
	_update_status()
	var s = _session
	for child in _list.get_children():
		child.queue_free()
	if _night_note != "":
		var note := _label(24, Color("#f2d16b"))
		note.text = _night_note
		_list.add_child(note)
	_list.add_child(_heading("O Porão"))
	var room := HBoxContainer.new()
	room.add_theme_constant_override("separation", 12)
	var line := _label(22, Color("#f3e6c8"))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_child(line)
	if not s.travel.is_home():
		line.text = "O Porão fica em Dry Hollow, nos fundos da lavanderia. Daqui não dá para ir."
	elif s.back_room_open():
		line.text = "Nos fundos da lavanderia, uma luz acesa atrás da porta sem placa."
		_small_button(room, "Descer ao Porão", _start_back_room)
	else:
		line.text = s.back_room.config["lines"]["closed"]
	_list.add_child(room)
	_list.add_child(_heading("Mapa"))
	for c in s.travel.cities():
		_list.add_child(_city_row(c))
	_big.text = ""
	_set_buttons("Dormir e começar o dia %d  [Espaço]" % (s.day + 1))


func _heading(text: String) -> Label:
	var h := _label(30, Color("#c9b99a"))
	h.text = text
	return h


## Uma cidade do mapa: aparece desde o primeiro dia, com o preço; viaja quando couber no bolso.
func _city_row(c: Dictionary) -> Control:
	var s = _session
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var swatch := ColorRect.new()
	swatch.color = Color(c["color"])
	swatch.custom_minimum_size = Vector2(28, 28)
	row.add_child(swatch)
	var desc := _label(22, Color("#f3e6c8"))
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var id: String = c["id"]
	var here: bool = id == s.travel.current
	var price: int = s.ticket_price(id)
	var cost_text := ""
	if id != s.travel.home_id():
		cost_text = "  ·  Passagem de ida e volta: %s, hotel: %s por noite" % [_money(price), _money(int(c["lodging_per_day"]))]
	desc.text = "%s (%s)%s%s\n%s" % [c["name"], c["country"], "  ·  VOCÊ ESTÁ AQUI" if here else "", cost_text, c["blurb"]]
	row.add_child(desc)
	if not here:
		var reason: String = s.travel_block_reason(id)
		var text := "Voltar para casa" if id == s.travel.home_id() else "Viajar"
		if reason == "falta dinheiro":
			text = "Faltam %s" % _money(price - s.money)
		elif reason != "":
			text = _cap(reason)
		var b := _small_button(row, text, func() -> void: _travel(id))
		b.disabled = reason != ""
	return row


func _travel(city_id: String) -> void:
	var price: int = _session.ticket_price(city_id)
	if _session.travel_to(city_id):
		var c: Dictionary = _session.travel.city()
		if price > 0:
			_night_note = "Malas prontas. Amanhã cedo você acorda em %s. Passagem: %s." % [c["name"], _money(price)]
		else:
			_night_note = "De volta para casa. Amanhã cedo, %s." % c["name"]
		_flash_screen(Color(c["color"]), 0.8)
	_refresh_night()


func _start_back_room() -> void:
	_phase = Phase.BACK_ROOM
	_title.text = "O Porão"
	_night_note = ""
	_refresh_back_room()


func _refresh_back_room() -> void:
	_update_status()
	_bg.color = Color("#221a24")  # placeholder: o Porão tem luz arroxeada
	var s = _session
	for child in _list.get_children():
		child.queue_free()
	var welcome := _label(24, Color("#d8c7f0"))
	welcome.text = s.back_room.config["lines"]["welcome"]
	_list.add_child(welcome)
	if _night_note != "":
		var note := _label(22, Color("#f2d16b"))
		note.text = _night_note
		_list.add_child(note)
	var hint := _label(18, Color("#8f8370"))
	hint.text = "Só dinheiro do jogo. Os preços sobem conforme você enriquece. Nada daqui vale no leilão do dia."
	_list.add_child(hint)
	for g in s.back_room.goods():
		if g["effect"] == "rival_file":
			for r in s.rivals:
				_list.add_child(_good_row(g, r.id(), "%s: %s" % [g["name"], r.display_name()]))
		else:
			_list.add_child(_good_row(g, "", g["name"]))
	_big.text = ""
	_set_buttons("Subir de volta  [Espaço]")


func _good_row(g: Dictionary, target: String, title: String) -> Control:
	var s = _session
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var desc := _label(20, Color("#f3e6c8"))
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var id: String = g["id"]
	desc.text = "%s  ·  %s  ·  restam %d esta semana\n%s" % [title, _money(s.back_room_price(id)),
		maxi(s.back_room.left_this_week(id, s.week()), 0), g["desc"]]
	row.add_child(desc)
	var reason: String = s.back_room_block_reason(id)
	var b := _small_button(row, "Comprar" if reason == "" else _cap(reason), func() -> void: _buy(id, target, title))
	b.disabled = reason != ""
	return row


func _buy(good_id: String, target: String, title: String) -> void:
	var r: Dictionary = _session.back_room_buy(good_id, target)
	if not r["ok"]:
		return
	_night_note = "Comprado: %s, por %s." % [title, _money(int(r["price"]))]
	if r.has("rumor"):
		_night_note = "A Corretora baixa a voz: %s" % r["rumor"]["text"]
	if r.has("catalog"):
		var names: Array = []
		for i in r["catalog"].size():
			names.append("lote %d: %s" % [i + 1, r["catalog"][i]])
		_night_note = "Catálogo de amanhã (%s): %s." % [_session.travel.city()["name"], "; ".join(PackedStringArray(names))]
	_flash_screen(Color("#a64de6"), 0.4)
	_refresh_back_room()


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
		Phase.WORKSHOP:
			_start_shop()
		Phase.SHOP:
			if not _session.shop.pending_offer.is_empty():
				_answer_offer(true)
			elif not _session.shop_has_customers():
				_show_day_end()
		Phase.DAY_END:
			_start_night()
		Phase.NIGHT:
			_session.start_next_day()
			_auction_note = ""
			_night_note = ""
			_start_peek()
		Phase.BACK_ROOM:
			_start_night()
		Phase.SEALED:
			var edit: LineEdit = _sealed_box.get_line_edit()
			if edit.has_focus():  # valor digitado: confirma o texto antes de ler
				_sealed_box.apply()
				edit.release_focus()
			_submit_envelope(int(_sealed_box.value))
		Phase.BROKE:
			get_tree().reload_current_scene()


func _on_second_pressed() -> void:
	if _phase == Phase.WORKSHOP:
		var r: Dictionary = _session.sell_junk()
		_auction_note = "O ferro-velho levou %d tralhas por %s." % [r["count"], _money(r["total"])]
		_refresh_workshop()
		return
	if _phase == Phase.SHOP and not _session.shop.pending_offer.is_empty():
		_answer_offer(false)
		return
	if _phase == Phase.SEALED:
		_submit_envelope(0)
		return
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
	elif event.is_action_pressed("ui_cancel") and _second_button.visible and _phase in [Phase.AUCTION, Phase.SHOP, Phase.SEALED]:
		_on_second_pressed()


# ---------- formatação ----------

func _money(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "." + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return "%sUS$ %s%s" % ["-" if value < 0 else "", digits, out]


func _cap(text: String) -> String:
	return text.substr(0, 1).to_upper() + text.substr(1)


func _color_of(item: Dictionary) -> String:
	return _rarities["rarities"].get(item["rarity"], {}).get("color", "#ffffff")
