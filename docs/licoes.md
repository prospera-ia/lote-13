# Lições aprendidas

Cada erro corrigido entra aqui, para a IA e as pessoas não repetirem. Formato:

- **Data, o que quebrou:** causa. **Regra:** o que fazer daqui em diante.

## Registro

- **2026-12-02, configuração inicial:** os testes rodam com `-s`, sem o editor importar o projeto, então `class_name` pode não ser reconhecido. **Regra:** referenciar scripts com `preload("res://...")`.
- **2026-12-02, abertura mostrava o melhor item primeiro:** a regra "o melhor nunca sai primeiro" comparava posições, mas o mesmo item pode vir repetido no lote; ao trocar o primeiro de lugar, às vezes entrava uma cópia igual. **Regra:** regras sobre "o melhor item" comparam pontuação (raridade e valor), nunca posição ou identidade, e os testes cobrem empates.
- **2026-12-02, itens repetidos demais nos lotes:** cada perfil tinha só 1 item comum próprio e os genéricos não tinham épico, então o sorteio caía sempre nos mesmos itens e o épico de genérico virava raro. **Regra:** todo perfil precisa de pelo menos 5 comuns próprios e 1 épico (teste `test_every_profile_has_variety`); ao criar perfil novo, crie os itens junto.
- **2026-12-02, teste de fumaça falhou no GitHub:** o robô do teste só dava lance até US$ 1.500 e a cena usa uma semente diferente a cada execução; com o leiloeiro mais lento e lotes mais valiosos, ele às vezes não ganhava nenhum lote e nunca abria um depósito. **Regra:** testes automáticos não podem depender da sorte da semente; o robô agora tem dinheiro de sobra e dá lance nos lotes pares e deixa os ímpares para os rivais.
- **2026-12-03, lance digitado inviável:** com o leilão correndo, o tempo de digitar o valor era maior que o intervalo entre lances, e o preço subia antes de o jogador confirmar. **Regra:** nada que exija digitar pode correr contra o relógio. O jeito principal de dar lance são botões e teclas (mínimo, +10%, +25%, +50%), e o valor livre pausa o leilão por `custom_bid_seconds`.
- **2026-12-03, teste de fumaça instável com limite de lances:** o robô ainda dava só o lance mínimo e às vezes não ganhava nenhum lote em 7 lances. **Regra:** robôs de teste que precisam ganhar dão um lance acima do orçamento de qualquer rival.
- **2026-12-03, jogador sem chance no começo:** o jogador começa com US$ 2.000 no total, mas cada rival tinha de US$ 2.000 a US$ 5.000 por dia, e os lotes bons passavam do que ele podia pagar. **Regra:** o começo precisa ser disputável. Nas primeiras semanas os rivais têm um teto de dinheiro por dia (`rival_budget_cap_by_week`, que começa igual a `start_money`), e o teste `test_rivals_start_with_player_money` garante que nenhum lote da semana 1 sai acima do dinheiro inicial.
