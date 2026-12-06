# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-06)

- v0.10.6 publicada: CI verde na `dev` (run `47662382706`), `main` em
  `9e4504b` por `--ff-only`, tag `v0.10.6`. As três pendências pequenas
  saíram pelo dogfood (runner lacrado `bdb2de7`, juiz final APROVADO, 49
  suítes) e o log do CI não tem mais `Terminate orphan process`.
- Antes do run, a linha de base do juiz reprovou duas vezes: o
  `test-config-wizard` ficava parado por SIGTTOU quando o juiz rodava do
  terminal (corrigido em `bdb2de7`).
- Sobras locais do ciclo: runner `/tmp/le-runner-fb564cf` e pasta de
  auditoria vazia `v0.10.6-fb564cf` (arquivos com `chattr`; apagar pede
  `sudo chattr -a/-i`).

## Próxima ação

- Sequência por domínios decidida em 2026-12-06: A fronteira de IPC
  (opção 1 enxuta) → B Claude e OpenCode no `--isolate` → C aviso de
  deriva de layout. Cota e publicação pré-autorizadas com critérios; o
  humano roda o `prepara.sh` de cada ciclo.
- Ciclo A: [plano](dogfood/PLANO-v0.11.0.md). Próximo passo do humano:
  `bash ~/projects/loop-enginner-audit/operador/prepara.sh`. Depois, o
  operador roda `ciclo.sh` (run sem terminal e auditoria mecânica).

## Decisões pendentes do humano

- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Apagar as branches já integradas (`feat/isolamento`, `integra/v0.8.0`,
  `dev-fase-*`, `fix/isolamento-sockets`).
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
- `strace` instalado no sistema (6.8) para as medições do ciclo B.
