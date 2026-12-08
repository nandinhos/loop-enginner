# Plano v0.13.0 — Deriva do layout de estado

Roteiro do operador. As fases estão em `PHASES-v0.13.0.md` (autorizações em
`AUTHORIZATIONS-v0.13.0.tsv`); o protocolo está no
[README do dogfood](README.md). Fecha o ciclo C da sequência por domínios.

## Objetivo

Saber, sem adivinhar, se o layout de estado de cada provider ainda vale
para a versão instalada e, quando não vale, onde mudou. A checagem acontece
em três momentos: no `doctor`, antes de rodar; no gate 0, quando a sessão
isolada cai; e na medição, a cada release. Cada release registra as versões
verificadas, que são o nível de compatibilidade.

## Evidência (2026-12-06 e 2026-12-07)

Pasta: `~/projects/loop-enginner-audit/ciclo-c-medicao-20261207`
(`SHA256SUMS`, `NOTAS.md`, scripts que geraram cada registro).

- Run real `--isolate` sob `strace -ff`, tarefa feita pelo terminal, com o
  layout do próprio adapter (`run-terminal/`): os quatro concluíram com
  commit. Dentro dos diretórios de estado, zero recusas em AGY, Claude e
  OpenCode; no Codex, a remoção de snapshots antigos em
  `~/.codex/shell_snapshots` (não declarado).
- Fora deles, recusas do ambiente do usuário, nenhuma fatal: configuração
  do AGY em `~/.gemini/config`, `~/.claude.json` por temporário (Claude),
  cache do npm (OpenCode), arquivos do shell com o nome da máquina e um hook
  de telemetria do harness do AGY gravando em outro projeto. São pessoais e
  não vão para o repo.
- `strace -f` num arquivo só parte as chamadas (15 mil `<unfinished>` no
  AGY) e erra a contagem; `-ff` não parte.
- Custo: sob `strace -ff`, o run levou de 7 a 14 min por provider (contra
  menos de 2 min sem). Com `--seccomp-bpf`, `test-isolate-claude.sh` caiu
  de 318 s para 46 s, com a mesma recusa encontrada.
- O Claude instalou quatro versões em cinco dias: o aviso de versão é
  informativo.
- `--version` e `codex login status` sob `strace`: só o codex grava, e só
  em `~/.codex/tmp`. O `doctor` lendo `--version` manteve verdes as 7
  suítes consolidadas que o chamam. O `run` não lê versão: os mocks das
  suítes de isolamento executam o corpo para qualquer argumento.
- Logs auditados: Codex, Claude e AGY deixam `Read-only file system`,
  `EROFS` ou `os error 30` no fim do log quando a recusa derruba a sessão;
  o OpenCode não deixa sinal.
- As sondas que chamam o sandbox direto deixaram em `/tmp` a raiz privada
  com cópias das credenciais. Foram apagadas, e os scripts do operador
  agora a apagam na saída. O run do loop limpa a dele.

## Decisões (validadas pelo humano em 2026-12-07)

- A checagem de versão fica no `doctor` e no gate 0 vermelho, não no
  `run`.
- O aviso do gate 0 fica: o run autônomo explica a própria queda. É
  informativo e não muda veredito, causa, ciclos nem eventos do hook.
- Política de versão: patch quando só `layout_version` muda (o provider
  atualizou e o layout segue valendo); minor quando um layout muda ou
  entra provider novo. Toda release lista no `CHANGELOG` as versões
  verificadas.
- Cota da medição: neste ciclo, coberta pela pré-autorização da
  sequência (como o `verifica-real` no ciclo B). Nas releases seguintes,
  os quatro runs de medição pedem o ok do humano a cada release: não há
  autorização permanente.
- O `prepara.sh` segue como a única etapa do humano (o selo pede
  `sudo chattr`).

## Fases

1. `layout_version` nos adapters (com `shell_snapshots` no Codex), linha de
   versão no `doctor`, aviso de deriva no gate 0 sob `--isolate`, testes e
   documentação.
2. `tools/measure-layout.sh` (run real sob `strace -ff --seccomp-bpf`, com
   cota; modo de análise para os testes), política de compatibilidade no
   README, `strace` no CI para o modo real do teste.

## Etapas

| Etapa | Quem | Comando | Cota |
|---|---|---|---|
| Preparar | humano | `bash ~/projects/loop-enginner-audit/operador/prepara.sh` | não |
| Run e auditoria mecânica | operador | `bash ~/projects/loop-enginner-audit/operador/ciclo.sh` | sim |
| Painel | humano, opcional | `loop-enginner watch ~/projects/loop-enginner-dogfood` | não |
| Medição dos quatro | operador | `tools/measure-layout.sh P` (sobre o resultado integrado) | sim |
| `doctor` real | operador | `loop-enginner doctor` | não |

A saída 0 da ferramenta cobre o que o `verifica-real.sh isolate` conferia
(commit, sem `isolate.alert`, credencial preservada) e acrescenta as
recusas: ela substitui o `verifica-real` neste ciclo e nas releases.

## Critérios de publicação

- `ciclo.sh` com `VEREDITO: APROVADO`; revisão R1–R5 sem bloqueio; suíte
  local verde.
- `tools/measure-layout.sh` com saída 0 nos quatro. Se um provider tiver
  atualizado, o `layout_version` dele é atualizado no commit de release (o
  primeiro uso do fluxo de patch). Saída 3 ou 4: parar e notificar.
- `doctor` real com uma linha `ok` de versão por provider.
- CI verde, sem órfãos, com as três suítes novas executadas e o modo
  real de `test-measure-layout` sem `PULADO` (se aparecer `PULADO`, o
  STATUS diz que essa parte é provada só localmente). O `CHANGELOG`
  da v0.13.0 lista as versões verificadas. A mudança de layout do Codex faz
  desta release uma minor.

## Refazer da fase 2 (ciclo `v0.13.0-medicao`)

O primeiro run (base `7bbbdec`, evidência em
`~/projects/loop-enginner-audit/v0.13.0-7bbbdec`) integrou a fase 1 e
esgotou os 3 ciclos na fase 2. A cada ciclo, o verificador achou uma
lacuna nova na resolução de caminhos do trace:
- caminho relativo e `..`;
- diretório de trabalho herdado;
- `chdir` relativo.

E também a precedência entre as saídas 3 e 4. Causa: a fase não definia o
modelo inteiro (lição em [Lições acumuladas](README.md#lições-acumuladas)).

O refazer é um ciclo próprio, com uma fase só:
- fases em `PHASES-v0.13.0-medicao.md`;
- autorizações em `AUTHORIZATIONS-v0.13.0-medicao.tsv`, vazio: a fase não
  muda arquivo consolidado nem snapshot.

O que muda em relação à fase original:
- tabela completa de resolução, provada pelo operador contra um trace real
  de `strace -ff -y`. O que ela não cobre vira `indeterminado` (saída 3),
  nunca um palpite;
- trace com `-y` e `fchdir`;
- precedência das saídas: 2 > 4 > 3 > 0;
- formato de saída fixo: ordem da máscara, `LC_ALL=C sort` e saída 2 para
  HOME fora do ASCII.

Conferência sem cota: `tests/test-isolate-run.sh`, com mock, sob
`strace -ff -y --seccomp-bpf`. Foram 69 mil arquivos de processo, nenhum
caminho `indeterminado` e nenhuma chamada partida. As 23 recusas resolvidas
foram as que a suíte provoca de propósito.

Teto de cota:
- 3 ciclos e 1 rodada de debug;
- até 4 sessões de implementação e 4 de verificação;
- mais uma retomada, só por trava silenciosa ou interrupção:
  `ciclo.sh` com `MAX_RECOVERIES=1`. O supervisor do runner novo não
  reabre fase reprovada pelos gates.

Antes do `uninstall`, arquivar `.loop-enginner/state/lessons.tsv`, se a
rodada rodar: é a entrada da curadoria.

## Fora deste ciclo

- Tipo somente leitura explícito no layout: só se uma medição mostrar
  recusa intencional dentro de um diretório de estado.
- Versão observada no relatório: só o Claude a informa no log.
- Medir o Claude com `CLAUDE_CONFIG_DIR`.
