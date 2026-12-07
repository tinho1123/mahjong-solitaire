# Jade Lantern: Mahjong Solitaire

Mahjong Solitaire clássico em 3D para Android, feito em [Godot 4.5](https://godotengine.org). Todo tabuleiro gerado tem solução.

## Como testar

Cada push na `main` gera um APK novo em **[Releases](../../releases/latest)**. No celular Android, baixe o `jade-lantern.apk` e abra para instalar.

## O que já tem

- Visual "Festival das Lanternas": céu noturno com lanternas subindo, botões laranja brilhantes, painéis de vidro, peças com brilho e tela de vitória com medalhão
- Tabuleiro 3D desenhado com MultiMesh (3 chamadas de desenho), iluminação, sombras e peças arredondadas
- 20 layouts, todos validados no CI para sempre terem solução
- 3 desafios por dia (Clássico, Peças Douradas, Contra o tempo, Sem ajuda) e calendário com medalhas mensais
- 100 níveis com dificuldade crescente
- 16 conquistas e recompensas: conjuntos de peças e cenários liberados por estrelas
- 7 conjuntos de peças (incluindo alto contraste) e 6 cenários animados (vaga-lumes, pétalas, lanternas)
- Português, inglês e espanhol
- Acessibilidade: alto contraste, números nas peças, peças grandes, texto grande, vibração
- Música de cordas dedilhadas e sons gerados por código
- Voltar no tempo, entrada animada das peças, combo com tremor de câmera, confete e câmera girando na vitória
- Backup do progresso por código (sem servidor)
- Modo Zen, presente diário, lembrete diário (notificação local, perguntado depois da primeira vitória) e relatório de erros no aparelho
- Monetização sem forçar ninguém: anúncios com recompensa opcionais, tela cheia com limites, Remover anúncios, pacotes de dicas, temas premium e Passe da Lanterna (nas APKs do GitHub, tudo em modo teste, sem cobrança). Detalhes em `docs/monetizacao.md`
- Gráficos automáticos para aparelhos fracos

## Estrutura

| Pasta | Conteúdo |
| --- | --- |
| `scripts/board.gd` | Regras, gerador, dica, embaralhar. Sem dependência de UI |
| `scripts/layouts.gd` | Posições dos 5 layouts |
| `scripts/themes.gd` | Conjuntos de peças e mesas |
| `scripts/settings.gd`, `scripts/stats.gd` | Ajustes, estatísticas, níveis e desafio do dia |
| `scripts/sfx.gd` | Sons e música sintetizados |
| `scripts/i18n.gd` | Textos em português, inglês e espanhol |
| `assets/layouts.json`, `tools/gen_layouts.py` | Layouts extras e o gerador que os valida |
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

Com os secrets `ANDROID_KEYSTORE_BASE64` e `ANDROID_KEYSTORE_PASSWORD` (e opcionalmente `ANDROID_KEY_ALIAS`, padrão `mahjong`), o APK é assinado com a chave definitiva. Sem eles, usa `android/test.keystore`, que é **apenas para testes**.

A fonte das peças é um subconjunto da Noto Serif CJK (licença SIL OFL).
