extends RefCounted
## Dívida do tio Ray: uma parcela vence no fim de todo domingo.
## Sem dinheiro, paga o que der; o resto atrasa, entra na próxima com juros, e o cobrador aparece.
## Atrasar nunca encerra o jogo (regra do design). Números em data/debt.json.

var config: Dictionary
var remaining: int = 0  ## quanto ainda falta pagar no total (inclui juros de atraso)
var overdue: int = 0    ## parcelas atrasadas, já com juros
var missed: int = 0     ## quantas vezes atrasou
var week: int = 0       ## semanas já fechadas (define a parcela da vez)


func _init(debt_config: Dictionary) -> void:
	config = debt_config
	for value in config["installments"]:
		remaining += int(value)


func days_per_week() -> int:
	return int(config["days_per_week"])


func is_due(day: int) -> bool:
	return remaining > 0 and day % days_per_week() == 0


func weekday_name(day: int) -> String:
	var names: Array = config["weekdays"]
	return names[(day - 1) % names.size()]


func days_until_due(day: int) -> int:
	return (days_per_week() - day % days_per_week()) % days_per_week()


## Parcela desta semana (a lista cresce; depois do fim dela, repete a última).
func installment() -> int:
	var list: Array = config["installments"]
	return int(list[mini(week, list.size() - 1)])


## Quanto vence no próximo domingo: a parcela mais o que está atrasado (sem passar do total).
func amount_due() -> int:
	return mini(installment() + overdue, remaining)


## Fecha a semana. Retorna {paid, missed, due, interest, remaining}.
## Sem dinheiro para tudo, paga o que der mas guarda keep_cash, para o jogador ainda poder
## dar lance na segunda (sem isso, um atraso viraria uma bola de neve sem saída).
## O que ficou faltando atrasa e ganha juros de late_interest.
func settle(money: int) -> Dictionary:
	var due := amount_due()
	if due <= 0:
		return {"paid": 0, "missed": false, "due": 0, "interest": 0, "remaining": remaining}
	var paid := clampi(money, 0, due)
	if paid < due:
		paid = clampi(money - int(config["keep_cash"]), 0, due)
	remaining -= paid
	var unpaid := due - paid
	var interest := roundi(unpaid * float(config["late_interest"]))
	remaining += interest
	overdue = unpaid + interest if unpaid > 0 else 0
	if unpaid > 0:
		missed += 1
	week += 1
	return {"paid": paid, "missed": unpaid > 0, "due": due, "interest": interest, "remaining": remaining}
