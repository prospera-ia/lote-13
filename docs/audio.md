# Áudio do Lote 13

Identidade sonora completa e proposta de produção: doc [Lote 13: identidade sonora](https://claude.ai/artifact/MWgkYHrre2dkuVnpZ7Ug9B); sons provisórios para ouvir: [Sons do Lote 13](https://claude.ai/artifact/Q6td6yjZ2snupSdExJBfLu) e a seção "Trilha sonora e áudio" do design. Este arquivo explica **como o áudio funciona no código**.

## Peças

| Arquivo | O que faz |
| --- | --- |
| `data/audio.json` | Tudo que é número ou nome: barramentos, música de cada momento, camadas, som de cada raridade, efeitos e variações |
| `scripts/core/audio_rules.gd` | Regras puras (testáveis): calor do leilão, volume das camadas, plano da revelação, variação sem repetir, validação |
| `scripts/audio/bus_setup.gd` | Cria os barramentos a partir dos dados, com a música abaixando sozinha (sidechain) e limitador no Master |
| `scripts/audio/audio_director.gd` | Nó que toca: troca de música com fade, camadas, efeitos, revelação, volumes salvos em `user://audio.cfg` |
| `tests/test_audio.gd` | 10 testes das regras acima |
| `tools/gerar_sons_provisorios.py` | Gera os sons provisórios por síntese (sem amostras de terceiros) |
| `assets/audio/provisorio/` | Sons provisórios. **Nenhum vai para o lançamento.** |

## Barramentos

```
Master (limitador -1 dB)
├── Music (compressor com sidechain do Reveal: abaixa sozinha quando a raridade toca)
│   └── Radio (rádio do caminhão, futuro)
├── Ambience
└── SFX
    ├── Reveal (sons de raridade e rufar de suspense)
    └── UI
```

## Como a cena usa

```gdscript
_audio.set_mood("auction")        # menu, peek, auction, sold, opening, workshop, shop, night, day_end
_audio.set_heat(0.7)              # 0 = calmo, 1 = quente; as camadas acompanham
_audio.play("rival_bid")          # efeito de data/audio.json (variação sem repetir)
_audio.reveal("epic", 1.6)        # dentro da pausa de suspense: abaixa música, rufar, som da raridade
_audio.stop_music(true)           # corte seco ("vendido!")
_audio.set_bus_volume("Music", 0.5)
```

Oficina e loja: basta chamar `_audio.set_mood("workshop")` ou `"shop"`; a música provisória já existe.

## Regras (conferidas pelos testes)

- Toda raridade tem som de revelação; quanto mais rara, mais a música abre espaço.
- O lendário tem meio segundo de silêncio **dentro** da pausa: o som cai junto com o item, sem atrasar.
- O rufar e o silêncio nunca passam da pausa de suspense de `data/rarities.json`.
- Camadas da mesma faixa têm o mesmo tamanho (senão saem do compasso no laço).
- Efeito com variações nunca repete a mesma duas vezes seguidas.
- A bateria do leilão só entra quando o preço esquenta, e sobe sem pular (mistura em amplitude, não em dB).

## Para trocar um som provisório pelo final

Coloque o arquivo novo com o mesmo nome em outra pasta (ex.: `assets/audio/final/`), mude `music_dir`/`sfx_dir` em `data/audio.json` e rode os testes. Faixas em camadas precisam ser entregues pelo compositor como stems do mesmo tamanho, em OGG.

## Pendência conhecida

No teste de fumaça (Godot sem placa de som), o Godot avisa que alguns sons ficaram na memória ao fechar, porque o jogo fecha no meio da música. Não afeta o resultado do teste nem o jogo normal.
