# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.5 está preparada na `dev` e não foi publicada: as candidatas 1
  (variáveis da sessão) e 5 (rótulo do gate 3), só com mock. Suíte em 72 de
  72 local. A `dev` está à frente de `origin/dev`, que está em `4898930`.
- A v0.13.4 segue como a versão publicada: `main`, `origin/main` e a tag em
  `f4cf1a3`.
- O plano é o [PLANO-v0.13.5](PLANO-v0.13.5.md). Ele vai para
  `docs/arquivo/` depois da publicação.
- Evidência em `~/projects/loop-enginner-audit/v0.13.5-ambiente-sessao/`.
- O Claude Code se atualizou sozinho para 2.1.348, e o layout foi medido na
  2.1.346: o `doctor` avisa. Os outros três estão `ok`. Remedir gasta cota.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- Restam no `/tmp` sobras de ondas anteriores, de 2026-11-21 a 2026-12-10,
  cerca de 430 MB, sem conferência contra a auditoria: cinco
  `medicao-layout.*` (`0lbM0Sg4`, `40N7toco`, `IXkHvzmJ`, `TxHFEHrE`,
  `knFRvDsX`), `le-verifica/{agy,claude,codex,fallback,r2}`, `le-real.*`,
  `le-sonda-*`, `le-audit-*`, `le-preflight.*`, `le-juiz-base.*` e logs
  `le-*.log`. Apagar só com o ok do humano.

## Próxima ação

Publicar a v0.13.5, com o ok do humano: push da `dev`, CI verde,
`git merge --ff-only dev` na `main`, push e tag `v0.13.5`. Depois, registrar
os runs no STATUS e arquivar o plano.

Em seguida, a onda com cota, que pede plano e ok próprios:

1. Esforço do Codex, do AGY e do OpenCode provado com engine real.
2. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem shell (STATUS, "Não provado"). O mock
   prova o texto, não o efeito.
3. Rodada de Debug Sistemático no Codex, no AGY e no OpenCode, com cenário
   plantado.
4. Remedição do layout do Claude Code na versão instalada.

A rodada de debug sobre um vermelho natural (não plantado) não se agenda:
registrar quando surgir num run real.

## Decisões pendentes do humano

- Bypass do AGY: repetir ou não a sonda. No verify, o AGY roda com o
  sandbox dele, mas um comando com `BypassSandbox=true` saiu do sandbox sem
  pedir aprovação (AGY 1.5.18, 2026-11-28; `curl` com 200). Falta provar que,
  sob `--isolate`, esse comando continua preso no `bwrap`: na sonda de
  2026-11-29 o modelo nem tentou. Repetir gasta cota e exige que o humano
  aprove no AGY ou desligue o hook do CEH. Não contornar. Recomendação:
  deixar como está e usar `--isolate` com o AGY. Detalhes no STATUS.
- Apagar o backup `~/.gemini/antigravity-cli/plugins.bak-agy_iso_home`.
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
