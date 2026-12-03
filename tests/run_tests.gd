extends SceneTree
## Executor de testes sem dependências externas.
## Uso: godot --headless --path . -s tests/run_tests.gd
## Roda todas as funções que começam com "test_" nos arquivos listados em TEST_FILES.
## Sai com código 0 se tudo passou e 1 se algo falhou (o GitHub Actions usa isso).

const TEST_FILES := [
	"res://tests/test_lot_generator.gd",
	"res://tests/test_auction.gd",
	"res://tests/test_reveal.gd",
	"res://tests/test_session.gd",
	"res://tests/test_workshop.gd",
	"res://tests/test_shop.gd",
	"res://tests/test_debt.gd",
	"res://tests/test_travel.gd",
	"res://tests/test_back_room.gd",
	"res://tests/test_economy.gd",
]


func _initialize() -> void:
	var passed := 0
	var failed := 0
	for path in TEST_FILES:
		var script = load(path)
		# Erro de sintaxe num arquivo de teste: conta como falha e segue (senão o executor trava sem sair).
		if script == null or not script.can_instantiate():
			printerr("[ERRO] Não foi possível carregar %s" % path)
			failed += 1
			continue
		var suite = script.new()
		for method in suite.get_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			suite.failures.clear()
			suite.call(name)
			if suite.failures.is_empty():
				passed += 1
				print("[OK]    %s :: %s" % [path.get_file(), name])
			else:
				failed += 1
				for msg in suite.failures:
					printerr("[FALHA] %s :: %s -> %s" % [path.get_file(), name, msg])
	print("\nResultado: %d passaram, %d falharam" % [passed, failed])
	quit(0 if failed == 0 else 1)
