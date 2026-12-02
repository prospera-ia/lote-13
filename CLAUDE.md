# Regras para a IA neste projeto (Lote 13)

Lote 13 é um simulador de leilão de depósitos em primeira pessoa, com mistério e terror leve, feito em **Godot 4.7** (GDScript) para PC na Steam. O design completo está em `docs/design.md`.

## Como trabalhar

1. **Uma tarefa de cada vez.** Faça a menor mudança que resolve o pedido. Não reorganize código que não foi pedido.
2. **Nada está pronto sem teste.** Antes de dizer que algo funciona, rode:
   `godot --headless --path . -s tests/run_tests.gd`
   e mostre o resultado. Se não puder rodar, diga claramente que não foi testado.
3. **Toda regra de jogo nova ganha um teste** em `tests/`. Toda mudança de números (preços, chances, quantidades) precisa passar pelo simulador de economia (`tests/test_economy.gd`).
4. **Registre cada erro corrigido** em `docs/licoes.md`: o que quebrou, por quê, e a regra para não repetir.
5. **Lógica separada da cena.** Regras de jogo ficam em `scripts/core/` como scripts puros (`RefCounted`), sem depender de nós da cena, para poderem ser testadas sem abrir o jogo.
6. **Dados em JSON, não no código.** Itens, perfis de dono, rivais e preços ficam em `data/`.
7. **Use `preload()` com caminho** para referenciar scripts, em vez de depender de `class_name` (os testes rodam sem o editor ter importado o projeto).

## Regras de design que não podem ser quebradas

- **Sorte justa:** todo lote tem ao menos um item de valor mínimo; a proteção contra azar (`luck_state.gd`) sempre existe; a mesma semente gera sempre o mesmo lote.
- **Sorte com lógica:** o conteúdo de um depósito precisa combinar com o perfil do dono.
- **Offline e transparente:** o jogo não faz nenhuma conexão de rede além das APIs oficiais da Steam declaradas na página.
- **Sem arte final, vozes ou música gerados por IA.** IA pode ajudar com código, ferramentas e rascunhos de referência.
- **Desempenho:** mirar 60 quadros por segundo em PC modesto e no Steam Deck.

## Estilo de código

- GDScript com tipagem estática sempre que possível; tabs para indentação.
- Nomes de arquivos e variáveis em inglês; textos para o jogador e comentários em português.
- Funções curtas, com um comentário `##` explicando o porquê quando não for óbvio.
