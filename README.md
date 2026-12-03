# Lote 13

Simulador de leilão de depósitos em primeira pessoa, com mistério e terror leve, para PC na Steam. Feito em Godot 4.7.

> Compre depósitos abandonados sem saber o que tem dentro, revenda o que achar e descubra por que os donos sumiram.

## Como abrir

1. Instale o [Godot 4.7](https://godotengine.org/download) (versão padrão, não a .NET).
2. No Godot, clique em **Importar** e escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** para rodar.

## Como jogar o protótipo (fase 1)

Visual provisório, com caixas coloridas no lugar da arte. Cada dia tem 4 depósitos:

1. **Espiar:** a porta sobe e você tem 60 segundos para olhar de fora. Veja as pistas do dono, os 2 itens que a lanterna mostra, quantos volumes há e como cada rival reage.
   Na primeira semana os rivais têm no máximo o mesmo dinheiro que você (US$ 2.000 por dia). Eles ficam mais ricos semana a semana.
2. **Leilão:** cada um (você e os rivais) tem **7 lances por lote**. Dê lance sem digitar: **Espaço** dá o lance mínimo e as teclas **1**, **2** e **3** sobem +10%, +25% e +50%. Para um valor exato, aperte **4** (ou "Outro valor"): o leilão pausa por 6 segundos enquanto você digita, e **Enter** confirma. **Esc** desiste. Às vezes você acha uma rara **ficha de lance extra** ao abrir um depósito: ela vale um lance a mais quando os seus acabarem.
3. **Abertura:** se ganhou, **Espaço** abre cada caixa. Quanto mais raro o item, mais longo o suspense e mais forte o brilho. Se um rival levou, você vê o que tinha dentro.
4. **Fim do dia:** resumo de quem comprou o quê, por quanto, e quanto valia.

Rivais: Earl paga caro por coisas de músico; Vic sempre faz cena, mas desiste cedo; Rosa só entra quando o lote é bom; Duke entende de mecânica.

## Como rodar os testes

```
godot --headless --path . -s tests/run_tests.gd
godot --headless --path . -s tests/smoke_scene.gd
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
