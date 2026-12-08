# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-07)

- v0.12.0 publicada: `main` em `3a9193f`, tag `v0.12.0`.
- `dev` publicada em `8d82de4`, com o CI verde (run `47963404165`). Desde a
  v0.12.0, ela tem:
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
- Lições do operador (L1–L4): o humano decidiu manter todas. Estão na
  memória do operador e, as de protocolo, em
  [Lições acumuladas](dogfood/README.md#lições-acumuladas).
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

1. Humano: `bash ~/projects/loop-enginner-audit/operador/prepara.sh`. O
   `vars.sh` já aponta para o ciclo `v0.13.0-medicao`, o refazer da fase 2
   do ciclo C ([roteiro](dogfood/PLANO-v0.13.0.md#refazer-da-fase-2-ciclo-v0130-medicao)).
   O "pronto" dele é o ok de cota. Teto:
   - 3 ciclos e 1 rodada de debug, ou seja, até 4 sessões de implementação
     e 4 de verificação;
   - mais 1 retomada, só por trava ou interrupção.
2. Operador: `bash ~/projects/loop-enginner-audit/operador/ciclo.sh`. O
   juiz final agora grava `juiz-final.log` enquanto roda, para acompanhar
   com `tail -f`. Antes do `uninstall`, arquivar
   `.loop-enginner/state/lessons.tsv` se a rodada rodar. Com
   `VEREDITO: APROVADO` e R1–R5 sem bloqueio, integrar na `dev`.
3. Release v0.13.0 (minor) com C e a rodada de debug: medição dos quatro
   providers com `tools/measure-layout.sh` (cota), `doctor`, CI, `main` e
   tag. O humano autorizou os próximos passos em 2026-12-07; a medição e a
   publicação seguem os critérios do plano.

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
