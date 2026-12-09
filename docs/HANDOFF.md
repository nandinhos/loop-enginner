# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-09)

- v0.13.1 publicada em 2026-12-09: `main` e `origin/main` em `4dde301`,
  tag anotada `v0.13.1`. CI verde na `dev` (run `48238593575`, 63 de 63)
  e na `main` (run `48239819330`). Ela corrige quatro defeitos da v0.13.0: o
  painel com `heartbeat parado`, as tasks movidas por texto impresso, os
  tokens contados de texto impresso e o verificador que reprovava task
  escrita como ação. Provas no [STATUS](STATUS.md); evidência em
  `~/projects/loop-enginner-audit/defeitos-v0.13.1`.
- A v0.13.0 saiu no mesmo dia (`80a87aa`, tag `v0.13.0`), com os quatro
  providers medidos sob `--isolate`.
- A `dev` é a `main` mais este registro. Branches: só `dev` e `main`, no
  local e no remoto; nenhuma worktree.
- Implementação do ciclo encerrada por decisão do humano: nada obrigatório
  em aberto.

## Próxima ação

Nenhuma obrigatória. Opcionais, cada uma com o ok do humano:

1. Remedir Claude e AGY nas versões instaladas (2.1.340 e 1.5.27; layouts
   verificados em 2.1.339 e 1.5.26, o `doctor` avisa a deriva):
   `~/projects/loop-enginner-audit/operador/mede.sh r5 claude agy` e
   atualizar os `layout_version` (patch). Consome cota.
2. Exercitar a rodada de Debug Sistemático com engine real (até hoje só
   com mock): um plano descartável cuja fase esgote os ciclos. Consome
   cota.

## Decisões pendentes do humano

- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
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
- `strace` instalado no sistema (6.8) para as medições de layout.
