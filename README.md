# Mahjong Solitaire

Mahjong Solitaire clássico para Android, feito em [Godot 4.5](https://godotengine.org). Todo tabuleiro gerado tem solução.

## Como testar

Cada push na `main` gera um APK novo em **[Releases](../../releases/latest)**. No celular Android, baixe o `.apk` e abra para instalar.

## O que já tem

- Layout Tartaruga com 144 peças, desenhadas por código
- Gerador que só cria tabuleiros solucionáveis (testado com 10.000 seeds)
- Dica, Desfazer e Embaralhar (3 por partida, mantendo a solução)
- Pontuação com combo, tempo, estrelas e partida salva automaticamente
- Zoom com dois dedos e arrasto, modo retrato e paisagem

## Estrutura

| Pasta | Conteúdo |
| --- | --- |
| `scripts/board.gd` | Regras, gerador, dica, embaralhar. Sem dependência de UI |
| `scripts/layouts.gd` | Posições dos layouts |
| `scripts/tiles.gd` | Tipos de peça e regras de par |
| `scripts/tile_painter.gd` | Desenho das faces |
| `scripts/board_view.gd` | Tabuleiro na tela, toque, zoom |
| `scripts/game.gd` | Tela da partida, HUD, salvar |
| `tests/` | Testes da lógica e script de screenshots |

## Rodando localmente

```bash
godot --headless --path . --import
godot --headless --path . -s tests/test_board.gd -- 1000
```

## Assinatura

`android/test.keystore` é uma chave **apenas para testes**. Antes da Play Store, o build passa a usar uma chave real guardada em GitHub Secrets.

A fonte das peças é um subconjunto da Noto Serif CJK (licença SIL OFL).
