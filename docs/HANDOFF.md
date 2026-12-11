# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- A v0.13.3 está pronta na `dev` local, no commit de release
  `chore (release): ...` logo depois de `8102927`, com a suíte em 68 de 68
  local. Ainda não foi publicada: a `origin/dev` está em `91bbc09`, e a
  `main` e a `origin/main` seguem em `51416ab` (tag `v0.13.2`).
- A onda [PLANO-v0.13.3](PLANO-v0.13.3.md) cumpriu os itens M e 1 a 5, com
  o ok de cota do humano ("execute, não tem problema o uso de cotas"):
  - M: medição do ambiente do Claude;
  - 1: verify do Claude com `--tools "Read,Glob,Grep"` e o arquivo de
    mudanças da fase no prompt do gate 3;
  - 2: `--effort` do Claude protegido de `CLAUDE_CODE_EFFORT_LEVEL`;
  - 3: relatório com os logs do Codex em texto;
  - 4: A4 com engine real, cenário **plantado**, `gates_exhausted` com o
    checklist completo;
  - 5: OpenCode com `openai/gpt-6.1-terra`, verde, com o modelo lido do
    banco do próprio OpenCode.

  A medição M e os runs reais usaram o Claude Code 2.1.345, que se
  atualizou sozinho depois da release v0.13.2 (campo `version` dos
  registros de sessão), e os runs reais usaram o runner congelado
  `/tmp/le-runner-8102927`. Por isso, o layout do Claude foi remedido
  (`r7`), fora dos itens do plano, com o ok amplo de cota, e o
  `layout_version` passou para 2.1.345. Provas e pastas de evidência no
  [STATUS](STATUS.md).
- A ajuda do `run` e o painel seguem dizendo "read-only" no gate 3, por
  decisão desta onda, o que desvia do item 1 do HANDOFF anterior (mudá-los
  junto, com os snapshots). A barreira continua por provider, como no
  README: o verify da AGY libera terminal e se apoia no `--sandbox`, cuja
  sonda de bypass ficou inconclusiva, e o agente `plan` do OpenCode não
  tem prova de somente leitura.
- Descartáveis desta onda, com a evidência já copiada para a auditoria:
  `/tmp/le-runner-8102927`, `/tmp/le-verifica/{claude-tools,a4,opencode}`,
  `/tmp/le-verifica/a4-suite.sh`, `/tmp/le-verifica/a4-protecao.sha256` e o
  DIR da `r7` `/tmp/medicao-layout.FdPWSacG`, além dos registros de sessão
  do Claude Code em `~/.claude/projects/-tmp-le-verifica-claude-tools` e
  `~/.claude/projects/-tmp-le-verifica-a4` (copiados para a auditoria).
  Apagar só com o ok do humano.

## Próxima ação

Publicar a v0.13.3, com o ok do humano numa linha:

1. `git push origin dev` e esperar o CI verde na `dev`.
2. `git checkout main && git merge --ff-only dev`, tag anotada `v0.13.3`,
   `git push origin main v0.13.3` e esperar o CI da `main` e da tag.
3. Commit pós-publicação na `dev`: mover `docs/PLANO-v0.13.3.md` para
   `docs/arquivo/`, registrar os runs do CI no STATUS e reescrever este
   arquivo.

Candidatas à v0.13.4, a decidir pelo humano:

1. Modelo observado no painel e no relatório: o OpenCode em modo texto dá
   `Observado: n/d nos logs`, embora o banco dele registre o modelo.
2. Esforço do Codex, do AGY e do OpenCode provado com engine real.
3. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
4. `CLAUDE_CODE_SESSION_ID` herdado: a sessão filha grava `derived-from`
   com o id da sessão de quem lançou o loop. Hoje só está documentado.
5. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
6. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
   por provider, com os snapshots.

## Decisões pendentes do humano

- `./install-global.sh`: a CLI não está no PATH.
- Repetir a sonda de bypass do AGY. Exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Tags históricas `v0.1.0`–`v0.6.0` (candidatos no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md)).

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
- Todo run real lançado de dentro do Claude Code (`ciclo.sh`, run 4,
  `mede.sh`) sai sem as variáveis da sessão, calculadas na hora do
  lançamento, e não por uma lista fixa:
  `env $(env | cut -d= -f1 | grep '^CLAUDE' | grep -vx CLAUDE_CODE_EXPERIMENTAL_CODE_MODE | sed 's/^/-u /') <comando>`. Fica só a `CLAUDE_CODE_EXPERIMENTAL_CODE_MODE`,
  que vem do `.zshrc` do humano.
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
