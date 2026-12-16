# Plano v0.13.6 — modelo e esforço do AGY conferidos no preflight

Decisão do humano (2026-12-16): reduzir a v0.13.6 à correção do AGY, que não
gasta cota, e depois usar o loop numa tarefa real de um projeto dele, que
mostra o que falta melhor do que mais testes em laboratório. Publicação só
com o ok do humano.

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

## Item único

O preflight confirma com a CLI do AGY o modelo e o esforço do impl e do verify,
antes de qualquer sessão. Prova: mock, vermelho antes e verde depois, e as
combinações reais com `/model`. Nenhuma sessão gera.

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

## Depois da versão: tarefa real

Sai do laboratório e vira observação, sem cenário montado:

- rodada de Debug Sistemático sobre um vermelho natural;
- verify do Claude, sem shell, diante de uma task que peça a saída de um
  comando. A regra atual ("Na dúvida, INCOMPLETE") fica como está;
- aceitação pelo servidor do esforço pedido no Codex, no AGY ou no OpenCode.

O que não aparecer na tarefa continua em "Não provado" no STATUS. Os cenários
plantados e o A/B do prompt, com 8 a 20 sessões, saíram do plano; o desenho está
no commit `0c9e9c3`.

## Fora desta versão

- Remedição do layout do Claude Code (2.1.348 instalado, 2.1.346 medido): só
  importa se a tarefa real usar o Claude com `--isolate`, e gasta 2 sessões.
- Bypass do AGY (`BypassSandbox=true`): decisão pendente do humano.
- Trocar a lista de modelos do assistente do `config`: o item já barra a
  combinação errada.

## Release

`VERSION` 0.13.6, CHANGELOG, STATUS, suíte completa com `CI_REQUIRE_BWRAP=1`,
`doctor` e CI. Push, `main` e tag só com o ok do humano.
