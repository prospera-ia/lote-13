extends "res://tests/test_base.gd"
## Testes da dívida semanal do tio Ray.

const JsonData := preload("res://scripts/core/json_data.gd")
const Debt := preload("res://scripts/core/debt.gd")


func _make():
	return Debt.new(JsonData.read("res://data/debt.json"))


func test_due_only_on_sunday() -> void:
	var d = _make()
	for day in range(1, 15):
		check_eq(d.is_due(day), day % 7 == 0, "Vencimento no dia %d" % day)
	check_eq(d.weekday_name(1), "Segunda", "O jogo começa na segunda")
	check_eq(d.weekday_name(7), "Domingo", "Dia 7 é domingo")
	check_eq(d.days_until_due(5), 2, "Da sexta ao domingo faltam 2 dias")


func test_paying_reduces_debt() -> void:
	var d = _make()
	var total: int = d.remaining
	var first: int = d.installment()
	var r: Dictionary = d.settle(1000000)
	check(not r["missed"], "Com dinheiro, paga")
	check_eq(d.remaining, total - first, "A parcela abate a dívida")
	check(d.installment() > first, "As parcelas crescem com as semanas")


func test_late_payment_adds_interest_but_never_ends() -> void:
	var d = _make()
	var installment := d.installment()
	var r: Dictionary = d.settle(0)
	check(r["missed"], "Sem dinheiro, atrasa")
	check(r["interest"] > 0, "Atraso gera juros")
	check_eq(d.amount_due(), d.installment() + installment + int(r["interest"]), "Na semana seguinte vence a parcela nova mais a atrasada com juros")
	r = d.settle(1000000)
	check(not r["missed"], "Dá para pôr em dia depois")
	check_eq(d.overdue, 0, "Em dia, nada atrasado")


func test_debt_can_be_paid_off() -> void:
	var d = _make()
	for week in 100:
		d.settle(1000000)
	check_eq(d.remaining, 0, "A dívida acaba")
	check(not d.is_due(7), "Dívida quitada não vence mais")
	check_eq(d.amount_due(), 0, "Nada a pagar")


func test_partial_payment_keeps_cash_for_monday() -> void:
	var d = _make()
	d.week = 4  # uma semana com parcela maior que o dinheiro guardado
	var installment: int = d.installment()
	var keep := int(d.config["keep_cash"])
	var money := keep + installment / 2
	var r: Dictionary = d.settle(money)
	check(r["missed"], "Sem o valor todo, a parcela atrasa")
	check_eq(r["paid"], installment / 2, "Paga o que der, guardando dinheiro para os lances")
	check_eq(d.overdue, installment - r["paid"] + r["interest"], "Só o que faltou ganha juros")
