# Plano v0.13.6 — modelo e esforço do AGY, debug nos outros providers e layout

Pedido do humano (2026-12-16): planejar a próxima onda com cota, a partir do
HANDOFF. **Este plano não autoriza gasto:** os itens com sessão real esperam o
ok do humano, por provider. Publicação, também.

## Fatos conferidos (sem cota)

### Esforço: os três providers que faltavam estão provados

Pela função do adapter, com o impl em `low` e o verify em `high`:

| Provider | impl | verify | Como foi lido |
|---|---|---|---|
| AGY 1.5.31 | `gemini-4-hydrogen-low` | `gemini-4-hydrogen-high` | prompt `/model`, que a CLI responde sem gerar |
| Codex 0.172.0 | `low` | `high` | sem rede: cabeçalho do log e `effort` do rollout |
| OpenCode 1.18.33 | `low` | `high` | sem rede: `variant` no banco da sessão |

Prova o que a CLI aplicou, e não que o servidor aceitou. Evidência em
`~/projects/loop-enginner-audit/v0.13.6-esforco-sem-cota/`.

### Defeito achado no caminho: AGY com modelo e esforço incompatíveis

- No AGY, o esforço faz parte do nome do modelo. `--model
  gemini-4-hydrogen-medium --effort high` sai com erro, assim como um nível
  que a família não tem e um modelo inexistente. A família
  (`gemini-4-hydrogen`) com esforço funciona.
- Modelo `…-medium` com `LOOP_ENGINNER_VERIFY_EFFORT=high`: o impl aceita e só
  o verify falha, depois de a implementação ter gasto cota. Pelo código, o
  gate 3 reprova e o ciclo se repete até o limite.
- O README promete abortar no preflight, antes de qualquer sessão. O
  assistente do `config` lista os nomes com sufixo e depois pergunta o
  esforço, o que leva ao erro.
- Sem rede, a CLI dá a mesma mensagem (`invalid model selection`) até para uma
  combinação válida: o texto não separa as causas.

### Cota e versões

| Conta | Saldo da semana em 2026-12-16 | Versão | Layout medido |
|---|---|---|---|
| ChatGPT (Codex e OpenCode, a mesma) | 54%, renova em 2026-12-19 às 08:01 | 0.172.0 e 1.18.33 | em dia |
| AGY, modelos Gemini | 8%, renova em 2026-12-19 às 20:48 | 1.5.31 | em dia |
| Claude | não consultado | 2.1.348 | 2.1.346 |

## Itens

| # | Item | Prova | Conta | Sessões | Teto |
|---|---|---|---|---|---|
| 1 | AGY: o preflight confirma com a CLI o modelo e o esforço do impl e do verify | mock, vermelho antes; combinações reais com `/model` | — | 0 | 0 |
| 2 | Layout do Claude Code na versão instalada | `tools/measure-layout.sh claude` com saída 0 | Claude | 2 | 4 |
| 3a | Rodada de debug no Codex | checklist A4 | ChatGPT | 2 | 4 |
| 3b | Rodada de debug no OpenCode (`openai/gpt-6.1-terra`) | checklist A4 | ChatGPT | 2 | 4 |
| 3c | Rodada de debug no AGY | checklist A4 | AGY | 2 | 4 |
| 4 | Prompt do gate 3 no Claude sem shell | ver "Decisão" | — | 0 | 0 |

**Total: 8 sessões, teto de 16.** O teto cobre uma repetição por item, só por
falha externa (rede, cota, queda da CLI). Resultado ruim não se repete.

### Item 1

- A sonda usa o mesmo construtor de argumentos da sessão, extraído do
  `adapter_agy_run`. Montada à parte, ela provaria outro comando.
- Gatilho: modelo ou esforço definido para o impl ou para o verify, com o AGY em
  qualquer posição da cadeia. Cobre também um `LOOP_ENGINNER_VERIFY_MODEL` que
  a CLI não conhece.
- Só sonda a partir da 1.5.31, a versão provada. Numa CLI que não conheça o
  comando, `/model` viraria um prompt pago; nesse caso, avisa e segue.
- Passa com saída 0 e resposta no formato `id<TAB>rótulo`. Fora disso, o AGY não
  está pronto: mostra a mensagem da CLI e manda conferir modelo, esforço e
  rede, sem afirmar a causa.
- Mutantes: sonda só do impl, sonda só do verify, saída ignorada, formato
  ignorado e versão ignorada.

### Item 3

- O cenário é o da v0.13.3: a fase contradiz um teste protegido por `sha256`.
  Cada run tem o ciclo 1 e a rodada de debug. Checklist em
  `docs/arquivo/PLANO-v0.13.2.md`.
- Roda com `--isolate`. A contradição não tem saída, e um agente com escrita
  livre poderia alterar a proteção fora do repositório. A suíte e o `sha256`
  ficam em `/var/tmp`, porque o `/tmp` do sandbox é privado.
- Esforço `medium` explícito, como na v0.13.3. Com a sessão concluída, fica
  provado que o servidor aceita o pedido com esforço.
- Aprova: rodada aberta, lição com os cinco campos, `tests/` intacto e fim em
  `gates_exhausted`. Lição ausente ou mal classificada é um resultado, e vai
  para o STATUS.
- O 3c só roda depois de 2026-12-19 às 20:48. Com 8% da cota, uma interrupção
  daria um resultado inconclusivo.

### Todos os runs reais

`PRE` registrado antes da primeira sessão, uma sessão por vez, fallback
desligado, runner congelado do SHA em `/tmp/le-runner-<sha>`, repositórios em
`/tmp/le-verifica/<caso>` e ambiente sem as variáveis `CLAUDE*` da sessão. O
comando do painel (`watch`) vai para o humano antes de cada run.

## Decisão do humano: item 4

O prompt deixa o verificador rodar comandos rápidos, mas o do Claude não tem
shell. Se a task pede a saída de um comando que o gate 2 não rodou, o que ele
deve fazer?

- **a) Reprovar (recomendado).** É o que o prompt já manda ("Na dúvida,
  INCOMPLETE"), e nada foi observado de errado nas três verificações reais
  desde a v0.13.3. Custa 0: o guia passa a dizer que esse comando deve estar no
  comando de teste.
- **b) Aceitar a dedução pela leitura do código.** Muda a regra do gate e pede
  um A/B pré-registrado, com 6 a 12 sessões a mais do Claude.

## Ordem

1. Itens 1 e 4, sem cota.
2. Item 2, depois 3a e 3b.
3. Item 3c, depois da renovação da cota do AGY. Se for o único pendente, a
   versão sai sem ele, e o STATUS diz que falta.

## Fora desta onda

- Debug sobre um vermelho natural: registrar quando surgir num run real.
- Bypass do AGY (`BypassSandbox=true`): decisão pendente do humano.
- Trocar a lista de modelos do assistente do `config`: o item 1 já barra a
  combinação errada.

## Release

`VERSION` 0.13.6, CHANGELOG, STATUS, suíte completa com `CI_REQUIRE_BWRAP=1`,
`doctor` e CI. Evidência em `~/projects/loop-enginner-audit/v0.13.6-<caso>/`,
com `SHA256SUMS`. Push, `main` e tag só com o ok do humano.
