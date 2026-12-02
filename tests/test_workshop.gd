extends "res://tests/test_base.gd"
## Testes da oficina: estado de conservação, restauração e horas de bancada.

const JsonData := preload("res://scripts/core/json_data.gd")
const Workshop := preload("res://scripts/core/workshop.gd")


func _make():
	return Workshop.new(JsonData.read("res://data/workshop.json"))


func _entry(condition: String, base_value: int = 100) -> Dictionary:
	return {"uid": 1, "item": {"name": "Teste", "rarity": "rare", "base_value": base_value},
		"condition": condition, "price": base_value, "on_display": false, "polish_tried": false}


func test_condition_changes_value() -> void:
	var w = _make()
	var values: Array = []
	for c in ["broken", "dirty", "good", "mint"]:
		values.append(w.market_value(_entry(c, 1000)))
	for i in range(1, values.size()):
		check(values[i] > values[i - 1], "Estado melhor deve valer mais: %s" % str(values))
	check_eq(w.market_value(_entry("good", 1000)), 1000, "Em bom estado vale o valor de mercado")


func test_every_condition_has_a_way_up() -> void:
	var w = _make()
	for c in ["broken", "dirty", "good"]:
		check(not w.actions_for(_entry(c)).is_empty(), "Item %s deve ter alguma restauração" % c)
	check(w.actions_for(_entry("mint")).is_empty(), "Item impecável não tem o que restaurar")


func test_clean_raises_value_and_uses_hours() -> void:
	var w = _make()
	var rng := RandomNumberGenerator.new()
	var e := _entry("dirty", 500)
	var hours: int = w.hours_left
	var r: Dictionary = w.apply(e, "clean", 0, rng)
	check(r["ok"] and r["success"], "Limpar deve dar certo")
	check_eq(e["condition"], "good", "Limpo, o item fica em bom estado")
	check(r["value_after"] > r["value_before"], "Limpar deve valorizar")
	check_eq(w.hours_left, hours - int(w.action_info("clean")["hours"]), "Limpar gasta horas de bancada")


func test_repair_needs_money() -> void:
	var w = _make()
	var rng := RandomNumberGenerator.new()
	var e := _entry("broken", 1000)
	var cost: int = w.action_cost(e, "repair")
	check(cost > 0, "Consertar deve custar material")
	var r: Dictionary = w.apply(e, "repair", cost - 1, rng)
	check(not r["ok"], "Sem dinheiro para o material, não conserta")
	check_eq(e["condition"], "broken", "O item não muda se não deu para consertar")
	r = w.apply(e, "repair", cost, rng)
	check(r["ok"] and e["condition"] == "good", "Com dinheiro, conserta")


func test_hours_run_out() -> void:
	var w = _make()
	var rng := RandomNumberGenerator.new()
	var done := 0
	for i in 50:
		if w.apply(_entry("dirty"), "clean", 0, rng)["ok"]:
			done += 1
	check_eq(done, int(w.config["hours_per_day"]) / int(w.action_info("clean")["hours"]), "As horas do dia limitam a oficina")
	w.reset_day()
	check(w.apply(_entry("dirty"), "clean", 0, rng)["ok"], "No dia seguinte a bancada volta")


func test_polish_is_one_try() -> void:
	var w = _make()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var successes := 0
	for i in 200:
		w.reset_day()
		var e := _entry("good")
		var r: Dictionary = w.apply(e, "polish", 100000, rng)
		check(r["ok"], "Restaurar deve ser possível num item bom")
		if r["success"]:
			successes += 1
			check_eq(e["condition"], "mint", "Restauração que deu certo deixa impecável")
		else:
			check_eq(e["condition"], "good", "Restauração que falhou não estraga o item")
			check(w.actions_for(e).is_empty(), "Só uma tentativa de restauração por item")
	var chance := float(w.action_info("polish")["chance"])
	check(absf(successes / 200.0 - chance) < 0.12, "Taxa de acerto da restauração fora do esperado: %d/200" % successes)


func test_conditions_roll_deterministic() -> void:
	var w = _make()
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	var seen := {}
	for i in 500:
		var ca: String = w.roll_condition(a)
		check_eq(ca, w.roll_condition(b), "Mesma semente, mesmo estado")
		seen[ca] = true
	check_eq(seen.size(), 4, "Todos os estados devem aparecer")
