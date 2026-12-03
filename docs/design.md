# Lote 13: resumo do design

O documento completo e atualizado fica no Claude Docs: https://claude.ai/artifact/5426TPvfNkEnSwQDDD4sNb

## Pilares

1. **Cada caixa é uma aposta que vale a pena abrir.** A emoção de achar algo raro é o centro do jogo.
2. **Sorte com lógica.** O conteúdo de um depósito combina com o dono; o jogador lê as pistas antes do lance.
3. **Um mistério que puxa para a próxima semana.** Campanha de 10 semanas (12 a 15 horas), dois finais, modo livre depois.
4. **Caprichado e confiável.** Sem bugs graves no lançamento, sem conteúdo cortado para DLC, offline.

## Ciclo de um dia (15 a 20 minutos)

1. **Leilão:** espiar o depósito por 60 segundos; rivais com orçamento real, especialidade e sinais que dá para ler; blefe.
2. **Abertura:** revelação por raridade (comum, incomum, raro, épico, lendário) com som e luz proporcionais.
3. **Avaliação e oficina:** autenticidade, estado de conservação, restauração em minijogos, coleções.
4. **Loja:** preços, vitrines, clientes que negociam, funcionários que automatizam.
5. **Noite:** diários e pistas, objetos marcados, terror leve.

## Sorte justa (implementada em `scripts/core/`)

- Todo lote tem pelo menos um item que vale o mínimo definido.
- Proteção contra azar: +2% de chance de raro+ por lote sem sorte, até 15%; zera quando sai algo raro.
- Mesma semente, mesmo lote (base do "Lote do dia").

## Oficina, loja e dívida (protótipo, em `scripts/core/`)

- Cada item achado tem um estado (quebrado, sujo, bom, impecável) que multiplica o valor; a bancada tem 6 horas por dia para limpar, consertar ou restaurar (`data/workshop.json`).
- A loja tem 10 lugares na vitrine e 10 clientes por dia, de 4 tipos, que compram, pechincham ou desistem conforme o preço (`data/shop.json`). Penhor e ferro-velho pagam metade do valor na hora.
- A dívida do tio Ray vence todo domingo, em parcelas que crescem de US$ 1.000 a US$ 15.000 em 10 semanas; atrasar dá juros, nunca fim de jogo (`data/debt.json`).
- O simulador joga a campanha inteira: quem joga bem paga tudo; quem ignora a oficina paga, mas no limite; quem não compra nada fica para trás.

## Noite: o Porão e as viagens (protótipo, em `scripts/core/`)

- **Dinheiro acumula** entre os dias e as semanas. Não existe compra com dinheiro real.
- **O Porão** (`back_room.gd`, `data/back_room.json`): loja clandestina nos fundos de uma lavanderia, só à noite e só na cidade inicial. Vende lance extra, espiada longa, ficha do rival (até quanto ele paga em cada lote; o caixa dele já aparece na tela), catálogo antecipado, convite para leilão privado, passagem com desconto e boatos (às vezes falsos). Tudo vale para o dia seguinte. O preço sobe 25% a cada US$ 5.000 no caixa (até 3 vezes), cada item tem limite por semana e **nada vale no leilão do dia** (`daily_mode`). No protótipo abre no dia 2, para dar para testar; no jogo final, na semana 2, depois do bilhete achado num lote. Ainda faltam o kit de fechaduras (depende do chaveiro) e os favores da história.
- **Viagens** (`travel.gd`, `data/cities.json`): Rio de Janeiro e Bangkok aparecem no mapa desde o primeiro dia, com o preço. O jogador joga na cidade inicial e viaja quando juntar o dinheiro (decisão do Daniel em 2026-12-03). A passagem de ida e volta custa US$ 15.000 (Rio) ou US$ 20.000 (Bangkok), paga ao sair de casa; cada noite fora cobra hotel (US$ 250 ou US$ 200). Viaja-se à noite e o dia seguinte começa na outra cidade; o estoque vai junto; de fora, só se volta para casa. O simulador confirma que nem o robô que sabe o valor real viaja na primeira semana, e que um jogador comum leva umas 2 semanas.
- **Cada cidade** tem perfis de dono, itens (31 por cidade no protótipo, meta de 60) e 2 rivais próprios. Itens valem 30% mais longe da cidade de origem, o que cria rotas de comércio.
- **Rio de Janeiro:** leilão falado mais rápido. Donos: o torcedor e a sambista. Rivais: Tânia (dona de sebo) e Jorge (camelô de antiguidades).
- **Bangkok:** leilão silencioso (`sealed_auction.gd`): cada um escreve um único lance num envelope; o maior leva e paga o que escreveu; empate fica com quem entregou antes (o rival). Os envelopes abrem do menor para o maior. Donos: o fotógrafo de estúdio e a casa de seda e cerâmica. Rivais: Somchai (relojoeiro) e Malee (decoradora). Por respeito, o protótipo ainda não tem amuletos nem imagens religiosas; quando entrarem, não podem ser revendidos fora da Tailândia.

## Escopo do lançamento

Cidade inicial mais Rio de Janeiro e Bangkok (cerca de 60 itens, 6 perfis de dono e 2 rivais em cada cidade de fora), cerca de 250 itens na cidade inicial, 20 perfis de dono, 6 rivais, 15 coleções, 6 minijogos, 15 a 20 faixas de música, inglês e português.

## Fases

| Fase | Período | Meta |
| --- | --- | --- |
| 1. Protótipo | Dez/2026 a jan/2027 | Leilão e abertura funcionando, já divertido mesmo feio |
| 2. Fatia vertical | Fev a mar/2027 | Uma semana completa com arte e som; página da Steam no ar |
| 3. Demo | Abr a mai/2027 | Demo para o Steam Next Fest de meados de 2027 |
| 4. Conteúdo completo | Jun a set/2027 | Campanha, itens e trilha completos |
| 5. Lançamento | Out/2027 a jan/2028 | Testes, desempenho, traduções e lançamento (as duas cidades somam uns 2 meses) |
