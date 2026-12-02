# Lições aprendidas

Cada erro corrigido entra aqui, para a IA e as pessoas não repetirem. Formato:

- **Data, o que quebrou:** causa. **Regra:** o que fazer daqui em diante.

## Registro

- **2026-12-02, configuração inicial:** os testes rodam com `-s`, sem o editor importar o projeto, então `class_name` pode não ser reconhecido. **Regra:** referenciar scripts com `preload("res://...")`.
- **2026-12-02, abertura mostrava o melhor item primeiro:** a regra "o melhor nunca sai primeiro" comparava posições, mas o mesmo item pode vir repetido no lote; ao trocar o primeiro de lugar, às vezes entrava uma cópia igual. **Regra:** regras sobre "o melhor item" comparam pontuação (raridade e valor), nunca posição ou identidade, e os testes cobrem empates.
- **2026-12-02, itens repetidos demais nos lotes:** cada perfil tinha só 1 item comum próprio e os genéricos não tinham épico, então o sorteio caía sempre nos mesmos itens e o épico de genérico virava raro. **Regra:** todo perfil precisa de pelo menos 5 comuns próprios e 1 épico (teste `test_every_profile_has_variety`); ao criar perfil novo, crie os itens junto.
- **2026-12-02, teste de fumaça falhou no GitHub:** o robô do teste só dava lance até US$ 1.500 e a cena usa uma semente diferente a cada execução; com o leiloeiro mais lento e lotes mais valiosos, ele às vezes não ganhava nenhum lote e nunca abria um depósito. **Regra:** testes automáticos não podem depender da sorte da semente; o robô agora tem dinheiro de sobra e dá lance nos lotes pares e deixa os ímpares para os rivais.
- **2026-12-02, executor de testes travou em vez de falhar:** um arquivo de teste com erro de sintaxe fazia `load()` devolver um script que não pode ser instanciado; a chamada `new()` dava erro, `quit()` nunca era chamado e o Godot ficava rodando para sempre (no GitHub, até o limite de horas). O mesmo acontecia no teste de fumaça se `main.gd` não compilasse. **Regra:** os executores conferem `can_instantiate()` / `has_method()` antes de usar o script e saem com erro; ao rodar testes localmente, use `timeout`.
- **2026-12-02, dívida com bola de neve:** na primeira versão a parcela era paga "tudo ou nada" e, depois, "tudo o que tiver"; o simulador mostrou que um atraso tirava o dinheiro dos lances e o jogador nunca mais se recuperava. **Regra:** cobranças automáticas sempre deixam o dinheiro mínimo para jogar (`keep_cash` em `data/debt.json`) e toda regra de dinheiro nova passa pela campanha simulada em `test_economy.gd`.
