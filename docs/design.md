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

## Escopo do lançamento

1 cidade, cerca de 250 itens, 20 perfis de dono, 6 rivais, 15 coleções, 6 minijogos, 15 a 20 faixas de música, inglês e português.

## Fases

| Fase | Período | Meta |
| --- | --- | --- |
| 1. Protótipo | Dez/2026 a jan/2027 | Leilão e abertura funcionando, já divertido mesmo feio |
| 2. Fatia vertical | Fev a mar/2027 | Uma semana completa com arte e som; página da Steam no ar |
| 3. Demo | Abr a mai/2027 | Demo para o Steam Next Fest de meados de 2027 |
| 4. Conteúdo completo | Jun a set/2027 | Campanha, itens e trilha completos |
| 5. Lançamento | Out a nov/2027 | Testes, desempenho, traduções e lançamento |
