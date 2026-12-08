# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-08)

- v0.12.0 publicada: `main` em `3a9193f`, tag `v0.12.0`.
- `dev` local à frente da `origin/dev` (`8d82de4`, CI verde no
  run `47963404165`), sem push. Desde a v0.12.0, ela tem:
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
  - ciclo `v0.13.0-medicao`: `6079d46`, `tools/measure-layout.sh`,
    `VEREDITO: APROVADO` no 1º ciclo, juiz final 59/59, R1–R5 sem bloqueio
    (`~/projects/loop-enginner-audit/v0.13.0-medicao-3a8e436`).
- Release v0.13.0 em medição: Claude e AGY saíram 0 (medidos com
  `6079d46`, reanalisados com `8cbe6a2`) e o Codex saiu 0 na remedição
  `r3` (reanalisada com a correção da thread encerrada). O OpenCode saiu 4
  no `r3` porque o limite do plano do provider acabou na primeira sessão.
  Isso não é defeito, mas a medição não vale (`medicao-NOTAS.md` na pasta
  acima). O Codex tinha saído 4 duas vezes: o
  verificador leu a task, escrita como comando de escrita, como ordem
  para ele e recusou (corrigido no plano descartável em `5decb2a`).
- Os três defeitos da ferramenta achados na medição estão corrigidos num
  commit do operador, fora do juiz (prova no [STATUS](STATUS.md)): o DIR
  mantém os logs e o estado da sessão, as versões saem sem `<n>` e as
  linhas são agrupadas depois da máscara. A remedição usa
  `~/projects/loop-enginner-audit/operador/mede.sh SUFIXO PROVIDER...`,
  que grava em `medicao-PROVIDER-SUFIXO` sem tocar nas pastas anteriores.
  A prova da correção está em `correcao-8cbe6a2/`, na pasta de evidência.
- A rodada de debug ainda não foi exercitada com engine real: nenhuma fase
  esgotou os ciclos.
- Lições do operador (L1–L4): o humano decidiu manter todas. Estão na
  memória do operador e, as de protocolo, em
  [Lições acumuladas](dogfood/README.md#lições-acumuladas).
- Correções para a v0.13.1 prontas na branch `fix/v0.13.1` (antiga
  `fix/prompt-verify`, rebaseada sobre `236d970`, sem worktree), ainda fora
  da `dev`. Rota: commit do operador, depois da release.
  - `be412c2`, `32b2eab`: o verificador confere o estado de task escrita
    como ação. Detector `test-verify-prompt`; A/B com o Codex: antigo 3/3
    INCOMPLETE, novo 3/3 DONE com `ola.txt`, 3/3 INCOMPLETE sem ele
    (`~/projects/loop-enginner-audit/ab-prompt-verify-7bd9355`).
  - `ea653ce`: tokens do relatório só pelo formato de cada provider
    (`test-report-tokens`).
  - `0b7b621`: o painel só move tasks com o que o agente diz
    (`test-stream-markers`; campos `transcript_agent`/`transcript_other` do
    adapter do Codex).
  - `661886b`: `pid_start` gravado, painel com `processo ativo`
    (`test-watch-heartbeat`).
  - `0a5ab8e`: README com o modelo e o esforço da verificação do Codex.

  Os detectores falham contra a `dev`. A comparação antes/depois nos logs
  reais da auditoria está em `~/projects/loop-enginner-audit/defeitos-v0.13.1`.
  Na ponta da branch, a suíte com `CI_REQUIRE_BWRAP=1` deu 63 de 63, com
  saída 0 e sem `PULADO`.
- Lição do debug salva na memória do operador por decisão do humano:
  quando um remendo trata um caso, generalize a classe e prove com um
  controle negativo.
- Defeitos conhecidos: os três que estavam abertos (heartbeat, marcadores
  impressos e tokens do relatório) estão corrigidos na `fix/v0.13.1`. Até a
  integração, a `dev` ainda tem esses defeitos, e a v0.13.0 sai com eles.
  Limite conhecido da correção dos marcadores: no Codex, uma linha de saída
  de comando que seja exatamente `codex` abre um bloco do agente até a
  próxima linha de papel.
- Sockets UNIX abstratos continuam como risco residual documentado, por
  decisão do humano.

## Próxima ação

1. Remedir o OpenCode quando o limite do plano do provider zerar ou houver
   saldo, por decisão do humano: `mede.sh r4 opencode`, 2 sessões curtas.
   Depois do run, `operador/confere-cred.sh CREDENCIAL DIR` confirma por
   metadado que o DIR não guarda cópia da credencial.
2. Com os quatro em saída 0:
   - atualizar o `layout_version` do Claude (2.1.339) e do AGY (1.5.26),
     junto com as versões fixadas em `tests/test-provider-version.sh`;
   - suíte completa e `doctor` com `ok` nos quatro;
   - commit de release, push, CI verde (modo real de `test-measure-layout`
     sem `PULADO`), `main` e tag `v0.13.0`.
3. Depois da release: rebase de `fix/v0.13.1` sobre a `dev`, com os bullets
   do CHANGELOG no novo "Não lançado". Em seguida, suíte, integração na
   `dev`, CI e v0.13.1.

## Decisões pendentes do humano

- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Branches integradas: as locais foram apagadas em 2026-12-08, com o ok do
  humano. Restam no remoto `feat/isolamento`, `fix/isolamento-sockets` e
  `fix/isolate-sockets`, para apagar junto com o push da release.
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
