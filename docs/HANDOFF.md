# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-09)

- v0.13.0 publicada em 2026-12-09: `main` e `origin/main` em `80a87aa`,
  com a tag anotada `v0.13.0`. O CI ficou verde na `dev` (run
  `48230860582`, 59 de 59, com o modo real de `test-measure-layout`) e na
  `main` (run `48231982844`). O conteúdo está no
  [CHANGELOG](../CHANGELOG.md); a medição dos quatro providers e os
  defeitos conhecidos, no [STATUS](STATUS.md).
- A `dev` é a `main` mais este registro de pós-publicação.
- As branches remotas integradas (`feat/isolamento`,
  `fix/isolamento-sockets` e `fix/isolate-sockets`) foram apagadas no push
  da release, depois de conferir que eram ancestrais da `origin/main`. No
  remoto ficaram só `dev` e `main`.
- O Claude e o AGY se atualizaram sozinhos depois da medição: estão
  instalados o 2.1.340 e o 1.5.27, e os layouts foram verificados em
  2.1.339 e 1.5.26. O `doctor` mostra o aviso de deriva para os dois.
- Correções para a v0.13.1 prontas na branch local `fix/v0.13.1` (base
  `236d970`, sem push):
  - `be412c2`, `32b2eab`: o verificador confere o estado de task escrita
    como ação (`test-verify-prompt`; A/B com o Codex em
    `~/projects/loop-enginner-audit/ab-prompt-verify-7bd9355`);
  - `ea653ce`: tokens do relatório só pelo formato de cada provider
    (`test-report-tokens`);
  - `0b7b621`: o painel só move tasks com o que o agente diz
    (`test-stream-markers`);
  - `661886b`: `pid_start` gravado, painel com `processo ativo`
    (`test-watch-heartbeat`);
  - `0a5ab8e`, `f05cf53`: README da verificação do Codex e limite
    conhecido dos marcadores no STATUS.

  Os detectores falham contra a `dev`. A evidência está em
  `~/projects/loop-enginner-audit/defeitos-v0.13.1`. Na ponta da branch
  (`f05cf53`), a suíte com `CI_REQUIRE_BWRAP=1` deu 63 de 63.
- A rodada de debug ainda não foi exercitada com engine real: nenhuma fase
  esgotou os ciclos.
- Sockets UNIX abstratos continuam como risco residual documentado, por
  decisão do humano.

## Próxima ação

1. v0.13.1: rebase da `fix/v0.13.1` sobre a `dev`. São esperados
   conflitos em dois arquivos:
   - `CHANGELOG.md`: os bullets da branch estão no "Não lançado" antigo,
     que virou a v0.13.0. Eles vão para o novo "Não lançado".
   - `docs/STATUS.md`: na linha da suíte e em "Não provado", os defeitos
     corrigidos saem da lista de defeitos conhecidos.

   Em seguida: suíte (63 ou mais), push da `dev` com o ok do humano, CI,
   `main` e tag `v0.13.1`.
2. Opcional, com ok de cota: remedir Claude e AGY nas versões instaladas
   (`~/projects/loop-enginner-audit/operador/mede.sh r5 claude agy`) e
   atualizar os `layout_version` (patch).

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
