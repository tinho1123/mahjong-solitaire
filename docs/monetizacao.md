# Monetização

O código fica em `scripts/shop.gd`. O modo é definido em `project.godot`:

```
[jade]
monetization/mode="preview"
```

| Modo | O que acontece |
|---|---|
| `off` | Sem loja e sem anúncios. Dicas ilimitadas. |
| `preview` | Tudo funciona com anúncios e compras de teste. Nada é cobrado e nenhum SDK é chamado. É o modo das APKs do GitHub. |
| `live` | AdMob e Google Play Billing reais. Só para a versão da Play Store. |

## Regras para não perder jogadores

- 3 dicas e 3 embaralhamentos grátis por partida. Depois disso, o jogador usa os guardados, assiste a um anúncio ou compra um pacote.
- Anúncios com recompensa só quando o jogador toca no botão:
  - +2 dicas
  - embaralhar grátis quando trava
  - +2 minutos no desafio contra o tempo
  - dobrar as estrelas ganhas
- Limite de 15 anúncios com recompensa por dia.
- Tela cheia só ao avançar depois de uma vitória ou partida terminada. Nunca no primeiro dia, nunca antes de 5 vitórias, no máximo 1 a cada 3 partidas e a cada 4 minutos, e nunca nos 2 minutos depois de um anúncio com recompensa. Voltar para o início nunca mostra anúncio.
- Desafios diários, níveis e temas por estrelas continuam grátis.

## Produtos (criar com estes IDs na Play Console)

| ID | Tipo | Preço sugerido | O que dá |
|---|---|---|---|
| `lantern_pass` | Assinatura mensal | R$ 9,90 | Sem tela cheia, +5 dicas e +2 embaralhamentos por dia, peças Lanterna |
| `remove_ads` | Não consumível | R$ 14,90 | Sem tela cheia para sempre |
| `pack_small` | Consumível | R$ 4,90 | 15 dicas + 5 embaralhamentos |
| `pack_big` | Consumível | R$ 12,90 | 60 dicas + 20 embaralhamentos |
| `theme_imperial` | Não consumível | R$ 7,90 | Peças e cenário Imperial |
| `theme_sakura` | Não consumível | R$ 7,90 | Peças e cenário Sakura |

## Para ligar na versão da loja

1. Criar a conta de desenvolvedor Google Play (US$ 25) e o app.
2. Criar a conta AdMob, o app e dois blocos de anúncio: um com recompensa e um intersticial.
3. Criar os produtos acima na Play Console.
4. Passar o CI para "Gradle build" e instalar os plugins do Godot:
   - Google Play Billing (oficial)
   - AdMob com UMP para o consentimento
5. Preencher `_live_ad` e `_live_purchase` em `scripts/shop.gd`. Também entram aqui a consulta de compras ao abrir, a confirmação das compras e o botão "Opções de privacidade" do UMP.
6. Gerar o AAB com `monetization/mode="live"` e publicar. As APKs do GitHub continuam em `preview`.
7. Política de privacidade: `docs/privacidade.md`. O endereço vai na ficha da loja.
