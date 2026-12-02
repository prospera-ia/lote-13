# Lições aprendidas

Cada erro corrigido entra aqui, para a IA e as pessoas não repetirem. Formato:

- **Data, o que quebrou:** causa. **Regra:** o que fazer daqui em diante.

## Registro

- **2026-12-02, configuração inicial:** os testes rodam com `-s`, sem o editor importar o projeto, então `class_name` pode não ser reconhecido. **Regra:** referenciar scripts com `preload("res://...")`.
- **2026-12-02, abertura mostrava o melhor item primeiro:** a regra "o melhor nunca sai primeiro" comparava posições, mas o mesmo item pode vir repetido no lote; ao trocar o primeiro de lugar, às vezes entrava uma cópia igual. **Regra:** regras sobre "o melhor item" comparam pontuação (raridade e valor), nunca posição ou identidade, e os testes cobrem empates.
