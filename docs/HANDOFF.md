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

## Próxima ação — plano para a v0.13.2 (cota autorizada pelo humano em 2026-12-09)

Ordem: A (debug real no `spadaer`), B (remedir Claude e AGY), C (release
patch). Parar e reportar na primeira falha que não seja a esperada.

**A. Rodada de Debug Sistemático com engine real no `spadaer`**
(`~/projects/spadaer`, branch `dev` limpa em `9d2f7df`).
- Fatos levantados: Laravel 12 + Livewire 4 com Sail (`vendor/bin/sail`)
  e MySQL no Docker (`DB_HOST=mysql`). Os testes de `tests/Unit/Services`
  usam banco, então o gate 2 roda via Sail (`detect_sail`, lib/loop.sh),
  com os containers de pé. Como o `--isolate` recusa Sail, o run é sem
  `--isolate`.
- A0. Antes de desenhar, ler o gatilho exato da rodada (lib/loop.sh,
  `DEBUG_ROUNDS`; `tests/test-debug-round.sh`) e o fluxo `LOOP-LESSON`.
- A1. Preparar: `vendor/bin/sail up -d`, conferir que
  `vendor/bin/sail test --testsuite Unit` fica verde, e criar a branch
  descartável `loop/debug-real` a partir da `dev`.
- A2. Defeito semeado num commit da branch descartável: um bug sutil num
  service (`BoxService` ou `CommissionService`) com teste que falha. A task
  descreve só o sintoma, de forma que o remendo óbvio não passe no gate 2.
- A3. `loop-enginner install`; run com
  `--engine codex --max-cycles 1 --debug-rounds 1 --test-cmd '<o teste>'`.
  Entregar ao humano o comando do `watch`.
- A4. Critério: a rodada abriu (estado `debug_round`, `causes.md` e
  `last-cause.txt`) e houve lição pendente. Um resultado final verde ou
  `gates_exhausted` vale como prova, desde que registrado. Se a rodada não
  abrir porque o ciclo 1 passou, endurecer o defeito e repetir.
- A5. Evidência em `~/projects/loop-enginner-audit/debug-real-spadaer/`.
  Depois: `loop-enginner uninstall`, voltar para a `dev` e apagar a branch
  descartável. O `git status` do `spadaer` tem que ficar igual ao de antes.

**B. Remedir Claude e AGY**
- `~/projects/loop-enginner-audit/operador/mede.sh r5 claude agy`. Os
  dois têm que sair 0, sem `dentro` e com credencial `ok`, e o
  `confere-cred.sh` tem que dar 0 nos dois.
- O novo `layout_version` é a versão de cada um no `stdout.txt` da
  medição (podem já ter mudado de novo). Atualizar
  `tests/test-provider-version.sh` e a nota em `medicao-NOTAS.md`.

**C. Release v0.13.2**
- STATUS: tirar "Não provado" da rodada de debug e citar a prova do passo
  A; registrar o layout remedido. CHANGELOG, `VERSION`, suíte completa,
  push da `dev`, CI, `main` por fast-forward e tag. O humano já autorizou
  publicar ao fim deste plano.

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
