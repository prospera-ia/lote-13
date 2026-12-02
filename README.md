# Lote 13

Simulador de leilão de depósitos em primeira pessoa, com mistério e terror leve, para PC na Steam. Feito em Godot 4.7.

> Compre depósitos abandonados sem saber o que tem dentro, revenda o que achar e descubra por que os donos sumiram.

## Como abrir

1. Instale o [Godot 4.7](https://godotengine.org/download) (versão padrão, não a .NET).
2. No Godot, clique em **Importar** e escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** para rodar. A cena provisória mostra um lote gerado; aperte **Espaço** para abrir outro.

## Como rodar os testes

```
godot --headless --path . -s tests/run_tests.gd
```

Os testes também rodam sozinhos no GitHub a cada mudança (aba **Actions**).

## Organização

| Pasta | O que tem |
| --- | --- |
| `scripts/core/` | Regras do jogo, sem depender da cena (lotes, sorte, economia) |
| `data/` | Itens, perfis de dono e outros dados em JSON |
| `scenes/` | Cenas do Godot |
| `tests/` | Testes automáticos e simulador de economia |
| `docs/` | Design do jogo e lições aprendidas |

## Frentes de desenvolvimento

1. Fundação técnica
2. Sistemas de jogo
3. Conteúdo
4. História e noite
5. Arte e interface
6. Trilha e áudio
7. Steam e divulgação

Detalhes em `docs/design.md`.
