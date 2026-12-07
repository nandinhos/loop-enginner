# Plano v0.13.0-debug — Rodada de Debug Sistemático e curadoria de lições

Roteiro do operador. As fases estão em `PHASES-v0.13.0-debug.md`
(autorizações em `AUTHORIZATIONS-v0.13.0-debug.tsv`); o protocolo está no
[README do dogfood](README.md). Entra antes de refazer a fase 2 do ciclo C
([plano](PLANO-v0.13.0.md)); as duas coisas saem juntas na v0.13.0.

## Objetivo

Quando uma fase esgota os ciclos, o loop segue sozinho com uma rodada de
debug dirigida, em vez de parar ou de repetir às cegas. A rodada isola o
erro, testa hipóteses, consulta a documentação oficial (Context7 quando
houver), acha a causa raiz, corrige, testa e, se os gates passarem,
continua para a próxima fase. A lição da rodada vai para o relatório final,
e o usuário decide no fim se cada uma vira memória ou é descartada.

## Evidência (ciclo C, 2026-12-07)

Pasta: `~/projects/loop-enginner-audit/v0.13.0-7bbbdec` (`run.log`,
`events.tsv`, `ciclo.out`, `juiz-final.txt`, `worktree-runtime/` com logs,
estado e prompts, e `worktree-runtime.sha256`).

- A Phase 1 passou (juiz final APROVADO, 54 suítes verdes) e foi
  integrada na `dev` (41ac614).
- A Phase 2 reprovou no gate 3 nos três ciclos, cada vez por uma lacuna
  diferente da mesma classe. c1: caminho relativo sob a HOME e `..`; c2:
  diretório herdado ainda não visto no trace; c3: `chdir` relativo. O
  prompt do ciclo 3 já mostrava as duas causas anteriores, mas pedia para
  corrigir "APENAS o que falta" com uma hipótese, e cada correção tapou o
  caso apontado. A causa raiz estava na especificação, que não definia a
  resolução de caminhos.
- Depois do terceiro ciclo, o supervisor começou a retomada 1/3, com mais
  três ciclos do mesmo prompt. O operador o interrompeu, porque o
  `ciclo.sh` não limitava as retomadas.
- O prompt de correção já trazia um bloco de Debug Sistemático (Context7,
  memória, uma hipótese). As "lições" gravadas em `state/recovery/` eram só
  o começo da causa e o patch de cada tentativa, sem causa raiz.

## Primeiro run, abortado (2026-12-07, base `9cb8b94`)

Pasta: `~/projects/loop-enginner-audit/v0.13.0-debug-9cb8b94`.

- No ciclo 1 da fase 1, o gate 0 reprovou em 1,5 min. O codex imprimiu
  um trecho de `lib/loop.sh` com o código do leitor do stream. A linha
  `*'"name":"TaskUpdate"'*)` casou no próprio leitor, que abortou com
  `lib/loop.sh: line 1363: idx_of: bad array subscript`, um erro que só
  aparece no `run.log`. Com o `pipefail`, o `tee` e o engine perderam o
  pipe. O log do ciclo ficou truncado, e a causa entregue ao ciclo 2 não
  citava o erro.
- O operador interrompeu o run no ciclo 2: a fase lê essa região de
  `lib/loop.sh` o tempo todo. A correção está na `dev`, antes da nova
  base: guardas no leitor e falha dele contida, com
  `tests/test-stream-watch-safety.sh` vermelho em `9cb8b94` nas três
  seções.
- O juiz final, sobre o trabalho parcial do ciclo 2, reprovou o J4 em
  `test-snapshots.sh`. A linha nova no cabeçalho de `lib/loop.sh` muda a
  ajuda do `run`, congelada em `tests/snapshots/run-help.txt`, que é
  consolidado e não estava autorizado. A fase 2 tem o mesmo caso com
  `help.txt`. Fases e autorizações foram corrigidas. Medido: com a linha
  nova e o intervalo da ajuda em `2,90p`, o único snapshot que muda é
  `run-help.txt`, com uma linha.

## Decisões (propostas; validar com o humano)

- A rodada entra só quando os ciclos esgotam pelos gates. Nunca depois de
  alerta de isolamento (3), limite do provider (4), falha de commit ou
  pausa. Default de 1 rodada (`--debug-rounds`, 0 desliga).
- A rodada passa pelos mesmos gates 0–3, com as mesmas funções, e mantém
  1 commit por fase. O prompt traz a trilha de todas as causas e o
  protocolo por extenso. Ele não depende da skill: sob `--isolate`, a
  skill pode não estar visível, e ela pede responsável, prazo e uma
  pergunta final, que não cabem numa sessão sem humano. Se a skill
  existir na sessão, o prompt manda segui-la sem essas partes.
- O supervisor deixa de retomar fase reprovada pelos gates: a rodada toma
  o lugar da retomada cega. Trava silenciosa e interrupção continuam
  retomando. Teto por fase: 3 ciclos + 1 rodada = 4 sessões impl (antes,
  até 12).
- As lições ficam pendentes em `.loop-enginner/state/lessons.tsv`, com
  seção própria no relatório. `loop-enginner lessons keep|discard` decide
  cada uma. "Manter" grava em `.loop-enginner/lessons.md`, que o
  `uninstall` preserva e que as rodadas seguintes leem. O loop não grava
  na memória de nenhum harness: copiar para lá é decisão do usuário.
- Uma lição só é validada quando a fase passa na mesma rodada. Senão, é
  um diagnóstico não confirmado, e a fase reprova como hoje (fail-closed).
- A rodada não cura uma especificação ambígua sozinha. Ela adota a
  leitura conservadora e registra a decisão na lição. Por isso o refazer
  da fase 2 do ciclo C ainda leva a tabela de resolução de caminhos.

## Fases

1. Rodada de debug no limite de ciclos: opção e variável, trilha de
   causas, prompt da rodada, supervisor que não retoma fase reprovada
   pelos gates, painel e evento `debug_start`, testes e documentação.
2. Lições da rodada e curadoria: extração das linhas `LOOP-LESSON`,
   `lessons.tsv`, seção do relatório, comando `loop-enginner lessons`,
   lições mantidas no prompt da rodada seguinte, testes e documentação.
3. Sail recusado sob `--isolate`: achado da revisão de segurança de
   2026-12-07, anterior a este ciclo (vem do primeiro commit). O preflight
   executava no host o `vendor/bin/sail` do worktree, que uma sessão
   isolada pode ter reescrito. Entra aqui para não sair na v0.13.0.

Os sockets UNIX abstratos, apontados pela mesma revisão, já são risco
residual documentado (README e STATUS), por decisão do humano no ciclo A.
Ficam fora deste ciclo.

## Etapas

| Etapa | Quem | Comando | Cota |
|---|---|---|---|
| Preparar | humano | `bash ~/projects/loop-enginner-audit/operador/prepara.sh` | não |
| Run e auditoria mecânica | operador | `bash ~/projects/loop-enginner-audit/operador/ciclo.sh` | sim |
| Painel | humano, opcional | `loop-enginner watch ~/projects/loop-enginner-dogfood` | não |

O runner deste ciclo é a `dev` atual, que ainda tem a retomada cega: o
`ciclo.sh` roda com `LOOP_ENGINNER_MAX_RECOVERIES=0`, e o teto continua
sendo de 3 ciclos por fase. Depois de integrado, o ciclo C refeito já roda
com a rodada (teto de 3 ciclos + 1 rodada).

## Critérios de integração

- `ciclo.sh` com `VEREDITO: APROVADO`; revisão R1–R5 sem bloqueio; suíte
  local verde.
- Integração na `dev` sem release: a v0.13.0 sai depois do ciclo C
  refeito, com as duas mudanças no `CHANGELOG`.

## Fora deste ciclo

- Gravar lição em memória de harness (Claude, Codex, hub): só por decisão
  do usuário, fora do loop.
- Rodada de debug depois de falha de commit ou de preflight.
- Mostrar a trilha de causas nos ciclos de correção comuns: a rodada
  resolve o caso medido sem mexer nos prompts existentes.
