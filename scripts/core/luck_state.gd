extends RefCounted
## Proteção contra azar ("pena").
## Cada lote sem nada raro aumenta um pouco a chance de raridade no próximo.
## Quando sai algo raro ou melhor, a proteção volta a zero.

const PITY_STEP := 0.02  # quanto a chance de raro+ sobe a cada lote sem sorte
const PITY_MAX := 0.15   # teto da proteção

var pity_bonus: float = 0.0
var dry_streak: int = 0


func register_lot(had_rare_or_better: bool) -> void:
	if had_rare_or_better:
		pity_bonus = 0.0
		dry_streak = 0
	else:
		dry_streak += 1
		pity_bonus = min(PITY_MAX, pity_bonus + PITY_STEP)
