# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-07)

- v0.12.0 publicada: `main` em `3a9193f`, tag `v0.12.0`.
- A `dev` local está à frente da `origin/dev`, sem push. Ela tem:
  - fase 1 do ciclo C, a versão verificada do layout e o aviso de deriva
    (`41ac614`);
  - correção do leitor do stream (`833d447`). Commit do operador, fora do
    juiz; prova: `test-stream-watch-safety` vermelho na base e suíte verde;
  - ciclo `v0.13.0-debug` ([plano](dogfood/PLANO-v0.13.0-debug.md)),
    integrado por fast-forward:
    - `331cbd7`: rodada de debug no limite de ciclos; o supervisor não
      retoma fase reprovada pelos gates;
    - `f200b5d`: lições `LOOP-LESSON` e `loop-enginner lessons`;
    - `5d59d8a`: Sail recusado sob `--isolate`.

    `VEREDITO: APROVADO`, juiz final 58/58, R1–R5 sem bloqueio. Evidência
    em `~/projects/loop-enginner-audit/v0.13.0-debug-482dfff`, com
    `revisao-R1-R5.md`. O primeiro run, abortado por defeito do runner,
    está em `v0.13.0-debug-9cb8b94`.
- A rodada de debug ainda não foi exercitada com engine real: nenhuma fase
  esgotou os ciclos.
- Lições candidatas do operador (L1–L3) aguardam a curadoria do humano, em
  `~/projects/loop-enginner-audit/v0.13.0-debug-9cb8b94/licoes-candidatas.md`.
  Não vão para a memória nem para o repositório sem a escolha dele.
- Defeitos conhecidos, sem correção:
  - o painel mostra sempre `heartbeat parado`, porque `META[pid_start]`
    nunca é gravado (desde `49da058`, também na v0.12.0);
  - código impresso pelo engine com `LOOP-TASK n START` ou `TodoWrite`
    ainda mexe no estado das tasks do painel. É cosmético e não derruba a
    sessão;
  - o `report.md` conta tokens de texto que o engine imprime: no run
    `482dfff`, ele mostrou os números de uma fixture de
    `test-supervisor-report.sh` (`in=1200 · custo=$0.0425`). O total real
    sai da linha final `tokens used` de cada sessão.
- Sockets UNIX abstratos continuam como risco residual documentado, por
  decisão do humano.

## Próxima ação

1. Humano: curadoria das lições candidatas e ok de push da `dev`, sem tag.
   Push só com o ok dele.
2. Refazer a fase 2 do ciclo C sobre a `dev` nova, já com a rodada de
   debug (teto de 3 ciclos + 1 rodada). O plano precisa da tabela completa
   de resolução de caminhos:
   - absoluto, como está;
   - `*at` relativo, contra o próprio `AT_FDCWD</d>` ou `N</d>`;
   - sem `at`, contra o último diretório conhecido, por `chdir` absoluto,
     relativo a partir de um conhecido ou `fchdir(N</d>)`;
   - normalização léxica;
   - o que não resolve vira linha `indeterminado`, saída 3.

   Trace com `strace -ff -y --seccomp-bpf -qq -e trace=%file,fchdir`. As
   linhas reais de fixture estão em
   `~/projects/loop-enginner-audit/v0.13.0-7bbbdec/fixtures-strace-y.txt`.

   Antes do run:
   - listar as saídas visíveis que a fase muda e autorizar os snapshots
     correspondentes;
   - decidir se o `ciclo.sh` passa de `MAX_RECOVERIES=0` para `1` (só a
     trava é retomada, uma vez). O ok de cota precisa contar isso.

   Antes do `uninstall`, arquivar `.loop-enginner/state/lessons.tsv` do
   worktree, que é a entrada da curadoria. Pede `prepara.sh` e ok de cota
   do humano.
3. Release v0.13.0 (minor) com C e a rodada de debug: medição dos quatro
   providers com `tools/measure-layout.sh` (ok de cota do humano),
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
