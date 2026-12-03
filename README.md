# Lote 13

Simulador de leilão de depósitos em primeira pessoa, com mistério e terror leve, para PC na Steam. Feito em Godot 4.7.

> Compre depósitos abandonados sem saber o que tem dentro, revenda o que achar e descubra por que os donos sumiram.

## Como abrir

1. Instale o [Godot 4.7](https://godotengine.org/download) (versão padrão, não a .NET).
2. No Godot, clique em **Importar** e escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** para rodar.

## Como jogar o protótipo

Visual provisório, com caixas coloridas no lugar da arte. De manhã há 4 depósitos:

1. **Espiar:** a porta sobe e você tem 60 segundos para olhar de fora. Veja as pistas do dono, os 2 itens que a lanterna mostra, quantos volumes há e como cada rival reage.
   Na primeira semana os rivais têm no máximo o mesmo dinheiro que você (US$ 2.000 por dia). Eles ficam mais ricos semana a semana.
2. **Leilão:** cada um (você e os rivais) tem **7 lances por lote**. Dê lance sem digitar: **Espaço** dá o lance mínimo e as teclas **1**, **2** e **3** sobem +10%, +25% e +50%. Para um valor exato, aperte **4** (ou "Outro valor"): o leilão pausa por 6 segundos enquanto você digita, e **Enter** confirma. **Esc** desiste. Às vezes você acha uma rara **ficha de lance extra** ao abrir um depósito: ela vale um lance a mais quando os seus acabarem.
3. **Abertura:** se ganhou, **Espaço** abre cada caixa. Quanto mais raro o item, mais longo o suspense e mais forte o brilho. Cada item vem num estado (quebrado, sujo, bom ou impecável), que muda o valor. Se um rival levou, você vê o que tinha dentro.
4. **Galpão (tarde):** com 6 horas de bancada por dia, limpe (sujo vira bom), conserte (quebrado vira bom, paga material) ou restaure (bom vira impecável, 50% de chance, uma tentativa). Ajuste o preço com − e +, escolha os 10 itens da vitrine, venda na hora no penhor (metade do valor) ou leve as tralhas comuns ao ferro-velho.
5. **Loja:** 10 clientes por dia. Cada um olha a vitrine e compra, faz uma contraproposta (**Espaço** aceita, **Esc** recusa) ou acha caro e vai embora. A colecionadora paga mais por raros; o pechincheiro quer desconto; o turista paga bem por lembrancinhas.
6. **Fechamento:** contas do dia. Todo domingo vence uma parcela da dívida do tio Ray (começa em US$ 1.000 e sobe toda semana). Sem dinheiro, você paga o que der, o resto atrasa com juros, mas o jogo continua.
7. **Noite:** a partir do dia 2, o **Porão** (nos fundos da lavanderia) vende vantagens para o dia seguinte: lance extra, espiada longa, ficha de um rival, catálogo dos depósitos de amanhã, convite para leilão privado, passagem com desconto e boatos. Só dinheiro do jogo, e o preço sobe conforme você enriquece. No **mapa**, Rio de Janeiro e Bangkok aparecem desde o começo com o preço da passagem (ida e volta) e do hotel; viaje quando juntar o dinheiro. No Rio o leilão é mais rápido; em Bangkok é silencioso, com um único lance em envelope. Itens valem 30% mais longe da cidade de onde vieram.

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
| `scripts/core/` | Regras do jogo, sem depender da cena (lotes, sorte, leilão, oficina, loja, dívida) |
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
