# Mahjong Solitaire

Mahjong Solitaire clássico para Android, feito em [Godot 4.5](https://godotengine.org). Todo tabuleiro gerado tem solução.

## Como testar

Cada push na `main` gera um APK novo em **[Releases](../../releases/latest)**. No celular Android, baixe o `.apk` e abra para instalar.

## O que já tem

- Tabuleiro em 3D com iluminação, sombras e peças com bordas arredondadas
- 9 layouts: Tartaruga, Pirâmide, Fortaleza, Cruz, Duas Colinas, Diamante, Torres, Escada e Borboleta
- Gerador que só cria tabuleiros solucionáveis (todos os layouts testados no CI)
- Desafio do dia (alterna Clássico e Peças Douradas) com sequência de dias
- 100 níveis com dificuldade crescente: cada nível escolhe o tabuleiro pela taxa de vitória em jogadas aleatórias
- Voltar no tempo: barra para desfazer e refazer até qualquer ponto da partida
- Efeitos de brilho, texto de combo e confete na vitória
- Gráficos automáticos: se o aparelho não aguentar, desliga sombras, usa peças mais leves e resolução 3D menor
- Dica, Desfazer e Embaralhar (3 por partida, mantendo a solução)
- 3 conjuntos de peças (marfim e jade, osso, madeira) e 3 mesas (feltro, noite, terracota)
- Números nas peças opcional, cronômetro opcional, sons e música ambiente gerados por código
- Tutorial na primeira partida, partida salva automaticamente, zoom com dois dedos

## Estrutura

| Pasta | Conteúdo |
| --- | --- |
| `scripts/board.gd` | Regras, gerador, dica, embaralhar. Sem dependência de UI |
| `scripts/layouts.gd` | Posições dos 5 layouts |
| `scripts/themes.gd` | Conjuntos de peças e mesas |
| `scripts/settings.gd`, `scripts/stats.gd` | Ajustes, estatísticas, níveis e desafio do dia |
| `scripts/sfx.gd` | Sons e música sintetizados |
| `scripts/tile_mesh.gd` | Malha 3D da peça |
| `scripts/tiles.gd` | Tipos de peça e regras de par |
| `scripts/tile_painter.gd` | Desenho das faces |
| `scripts/board_view_3d.gd` | Tabuleiro 3D, câmera, toque, zoom |
| `scripts/game.gd` | Tela da partida, HUD, salvar |
| `tests/` | Testes da lógica e script de screenshots |

## Ícone e tela de abertura

Gerados com as peças 3D do próprio jogo:

```bash
xvfb-run godot --path . --rendering-driver opengl3 -s tools/render_brand.gd
```

## Desempenho

`tests/perf.gd` mede o tempo de quadro nas qualidades alta e baixa.

## Rodando localmente

```bash
godot --headless --path . --import
godot --headless --path . -s tests/test_board.gd -- 1000
```

## Assinatura

`android/test.keystore` é uma chave **apenas para testes**. Antes da Play Store, o build passa a usar uma chave real guardada em GitHub Secrets.

A fonte das peças é um subconjunto da Noto Serif CJK (licença SIL OFL).
