# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-07)

- v0.12.0 publicada: `main` em `3a9193f`, tag `v0.12.0`.
- Ciclo C (deriva do layout, [plano](dogfood/PLANO-v0.13.0.md)) parou na
  fase 2. A fase 1 passou (juiz final APROVADO, 54 suítes verdes, revisão
  R1–R5 sem bloqueio) e está na `dev` em `41ac614`, sem push. A fase 2
  (`tools/measure-layout.sh`) reprovou no gate 3 nos três ciclos. Cada
  ciclo achou uma lacuna nova na resolução de caminhos, que a
  especificação não definia. Evidência: `~/projects/loop-enginner-audit/v0.13.0-7bbbdec`
  (logs, estado e prompts em `worktree-runtime/`). Worktree e branch do
  ciclo removidos depois do arquivamento.
- Defeitos de produto achados no ciclo C:
  - o supervisor retoma às cegas a fase esgotada pelos gates, até 3 vezes
    com 3 ciclos cada. O operador interrompeu a retomada 1/3. Agora o
    `ciclo.sh` passa `LOOP_ENGINNER_MAX_RECOVERIES=0`;
  - o painel mostra sempre `proc 0 · heartbeat parado`, porque
    `watch_process_count` exige `META[pid_start]`, que o loop nunca grava
    (desde `49da058`; também na v0.12.0 publicada).
- Revisão automática de segurança (2026-12-07), sobre código anterior a C:
  - com `--isolate` e teste via Sail, o preflight executa no host o
    `vendor/bin/sail` do worktree. Vai para a fase 3 do ciclo
    `v0.13.0-debug`;
  - sockets UNIX abstratos: risco residual já documentado, por decisão
    do humano.

## Próxima ação

1. Ciclo `v0.13.0-debug` ([plano](dogfood/PLANO-v0.13.0-debug.md)):
   - rodada de Debug Sistemático no limite de ciclos;
   - lições curadas pelo usuário (`loop-enginner lessons`);
   - Sail recusado sob `--isolate`.

   Depois da validação e do ok de cota do humano, ele roda o
   `prepara.sh`; o operador dispara o `ciclo.sh` (`vars.sh` já aponta para
   `v0.13.0-debug`).
2. Refazer a fase 2 do ciclo C, com o runner novo (3 ciclos + 1 rodada).
   O plano precisa da tabela completa de resolução de caminhos:
   - absoluto, como está;
   - `*at` relativo, contra o próprio `AT_FDCWD</d>` ou `N</d>`;
   - sem `at`, contra o último diretório conhecido, por `chdir` absoluto,
     relativo a partir de um conhecido ou `fchdir(N</d>)`;
   - normalização léxica;
   - o que não resolve vira linha `indeterminado`, saída 3.

   Trace com `strace -ff -y --seccomp-bpf -qq -e trace=%file,fchdir`. As
   linhas reais de fixture estão em
   `~/projects/loop-enginner-audit/v0.13.0-7bbbdec/fixtures-strace-y.txt`.
   Nos ciclos que já rodam com a rodada, arquive
   `.loop-enginner/state/lessons.tsv` do worktree antes do `uninstall`
   (que apaga o `state/`): é a entrada da curadoria do humano. Com o
   supervisor novo, o `ciclo.sh` passa de `MAX_RECOVERIES=0` para `1`
   (só a trava é retomada, uma vez); o ok de cota precisa contar isso.
3. Release v0.13.0 (minor) com C e a rodada de debug: medição dos quatro
   providers com `tools/measure-layout.sh` (pede o ok de cota do humano),
   `doctor`, CI, `main`, tag.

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
- `strace` instalado no sistema (6.8) para as medições de layout.
