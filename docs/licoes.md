# Lições aprendidas

Cada erro corrigido entra aqui, para a IA e as pessoas não repetirem. Formato:

- **Data, o que quebrou:** causa. **Regra:** o que fazer daqui em diante.

## Registro

- **2026-12-02, configuração inicial:** os testes rodam com `-s`, sem o editor importar o projeto, então `class_name` pode não ser reconhecido. **Regra:** referenciar scripts com `preload("res://...")`.
- **2026-12-02, abertura mostrava o melhor item primeiro:** a regra "o melhor nunca sai primeiro" comparava posições, mas o mesmo item pode vir repetido no lote; ao trocar o primeiro de lugar, às vezes entrava uma cópia igual. **Regra:** regras sobre "o melhor item" comparam pontuação (raridade e valor), nunca posição ou identidade, e os testes cobrem empates.
- **2026-12-02, itens repetidos demais nos lotes:** cada perfil tinha só 1 item comum próprio e os genéricos não tinham épico, então o sorteio caía sempre nos mesmos itens e o épico de genérico virava raro. **Regra:** todo perfil precisa de pelo menos 5 comuns próprios e 1 épico (teste `test_every_profile_has_variety`); ao criar perfil novo, crie os itens junto.
- **2026-12-02, teste de fumaça falhou no GitHub:** o robô do teste só dava lance até US$ 1.500 e a cena usa uma semente diferente a cada execução; com o leiloeiro mais lento e lotes mais valiosos, ele às vezes não ganhava nenhum lote e nunca abria um depósito. **Regra:** testes automáticos não podem depender da sorte da semente; o robô agora tem dinheiro de sobra e dá lance nos lotes pares e deixa os ímpares para os rivais.
