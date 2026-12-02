# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-01)

- v0.9.1 publicada: `main` e tag `v0.9.1` em `ff220a5`. Fecha o furo de
  integridade do `--isolate` (sockets de arquivo do host). CI 41 de 41 e
  verificação real com Codex e AGY aprovada (C1–C7, I1–I5).
- Esteira `dev` → `main` em vigor (ver `AGENTS.md`); a `dev` já contém a
  v0.9.1.
- v0.10.0 em andamento na `dev`. CI verde até `f8c073e` (run
  `46695260535`). Em `38c1983` (repetições eliminadas: `lib/proc.sh`,
  `lib/term.sh`, helpers da CLI) o CI ficou vermelho só no
  `test-cli-args`: o teste novo de `resume --target` dependia de haver
  `codex` instalado (no runner o run parava antes, em "codex CLI nao
  encontrado"). Corrigido em `72c914d` com mocks das engines no PATH;
  passa com e sem engines na máquina. Depois disso, sem push:
  `2074e8b` (aposenta `tools/fork-from-upstream.py`) e `72c914d`. Suíte
  44 de 44 local, `shellcheck -S error` limpo, 74 avisos em
  `shellcheck -S style` sobre bin, lib, adapters e `install-global.sh`
  (não deixar subir), 12 snapshots sem diff.
- Decisões do humano em 2026-12-01: a nova ordem das chaves no
  `config.env` (codex, claude, agy, opencode; modelo antes de esforço)
  fica; o `format_duration` do `loop.sh` (sem zeros à esquerda, vai para
  logs e hooks) fica separado de `fmt_duration`.
- Instabilidades observadas em 2026-12-01, uma vez cada, que passam ao
  repetir: um caso de `test-isolate-run` ("processo do provider sobreviveu
  ao vigia sob o sandbox") com três suítes em paralelo; e
  `test-watch-pty.py`, chamado por `test-observability-safety` ("tecla p
  nao criou pedido de pausa"). Vigiar no CI.

## Próxima ação

- v0.10.0 (simplificação) na `dev`, item a item, conforme o
  [ROADMAP](ROADMAP.md). Feitos: linha de base, funções mortas, helper
  único de duração, caso 7c estável, fatos de provider nos adapters,
  repetições (CLI, kill-tree, painel/relatório, caixas) e aposentadoria do
  `fork-from-upstream`. Pendente: push da `dev` e CI verde. Próximo item:
  enxugar o README; por último, `tests/lib.sh` comum com os mutantes
  conhecidos reaplicados.
- Em todo item: suíte verde, `shellcheck -S error` limpo e
  `bash tests/test-snapshots.sh` sem diff.

## Decisões pendentes do humano

- Medir Claude e OpenCode com strace (consome cota) para liberá-los no
  `--isolate`.
- Abordagem para IPC/keyring, sockets abstratos e rede.
- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Apagar as branches já integradas (`feat/isolamento`, `integra/v0.8.0`,
  `dev-fase-*`).
- Tags históricas `v0.1.0`–`v0.6.0` (candidatos no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md)).
- **Segurança, fora deste repo: resolvido em 2026-12-01.** O humano
  revogou e rotacionou os tokens antigos (Context7 e Nexusyn). A troca
  para `${CONTEXT7_API_KEY}` foi commitada e está na `origin/main` dos
  quatro repos públicos (`aidev-superpowers-v3-1`, `design-system-pro`,
  `personal_fin`, `spadaer`), sem `ctx7sk-` no HEAD remoto. No
  `design-system-pro` foi enviada só a correção (`078ec2b`); a `main` local
  dele segue com 22 commits antigos não publicados mais a correção
  (`013ccde`), que um rebase sobre a `origin/main` descarta como
  duplicada.

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
- `git push`, tags e `./install-global.sh` também só com o ok do humano.
- Commits em pt-BR, sem `Co-Authored-By` (ver `AGENTS.md`).
- Evidência antes de afirmar. Um critério tem que provar que a ação
  aconteceu: ausência de efeito não prova nada.
- Não contornar o hook do CEH nem os bloqueios de segurança.
- Segredo nunca aparece no chat, em log, em commit ou em argumento de
  comando. Conferência só por metadado (caminho, tamanho, modo, igual ou
  diferente). Entrada de segredo só no terminal do humano, sem eco, para um
  arquivo privado referenciado pela configuração.
- Comandos `sudo` vão para o terminal do humano, sem `!` na frente.
- O `strace` temporário fica em `/tmp/loop-strace.HwAVkk` e some num reboot.
