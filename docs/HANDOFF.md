# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.4 está publicada: `main`, `origin/main` e a tag anotada `v0.13.4`
  em `f4cf1a3`, com a suíte em 71 de 71 local e no CI da `dev`, da `main` e
  da tag (runs no STATUS). A `dev` segue a `main` só com docs: o registro
  de pós-publicação (`d1286ff`, enviado, CI verde) e esta atualização, que
  está só local.
- O plano da versão foi para `docs/arquivo/PLANO-v0.13.4.md`.
- O `doctor` mostra `ok` nos quatro providers: Codex 0.172.0, Claude Code
  2.1.346, AGY 1.5.31 e OpenCode 1.18.33. Os providers se atualizam
  sozinhos; uma deriva nova pede remedição, com cota e ok do humano.
- Evidências da onda: `~/projects/loop-enginner-audit/v0.13.4-modelo-observado/`
  e `~/projects/loop-enginner-audit/v0.13.4-derived-from/`.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- Os descartáveis da v0.13.3 e da v0.13.4 foram apagados em 2026-12-16, com
  o ok do humano. Restam no `/tmp` sobras de ondas anteriores, de
  2026-11-21 a 2026-12-10, cerca de 430 MB, sem conferência contra a
  auditoria: cinco `medicao-layout.*` (`0lbM0Sg4`, `40N7toco`, `IXkHvzmJ`,
  `TxHFEHrE`, `knFRvDsX`), `le-verifica/{agy,claude,codex,fallback,r2}`,
  `le-real.*`, `le-sonda-*`, `le-audit-*`, `le-preflight.*`,
  `le-juiz-base.*` e logs `le-*.log`. Apagar só com o ok do humano.

## Próxima ação

Nenhuma em andamento. O humano vai alinhar a próxima sequência numa sessão
nova, a partir das candidatas abaixo. Cada uma pede plano e, se usar engine
real, ok de cota. A recomendação é começar pela 1: é a pendência de
segurança que a revisão automática apontou na v0.13.4, e se testa com mock.

Candidatas:

1. Variáveis da sessão do Claude Code herdadas pelo gate 2, pelo hook e
   pelas sessões do Codex, do AGY e do OpenCode. Sem `--isolate`, entre elas
   vão o endereço e o token da caixa de mensagens de quem lançou, e o gate 2
   consegue conectar (mock com socket vivo). Sob `--isolate`, o endereço não
   passa e o socket fica inacessível; só o token passa. Tirar no núcleo, uma
   vez só, com a lista num lugar comum.
2. Esforço do Codex, do AGY e do OpenCode provado com engine real.
3. Rodada de Debug Sistemático sobre um vermelho natural (não plantado), e
   a rodada nos outros providers.
4. Prompt do gate 3 comum aos quatro providers: permite comandos rápidos,
   mas o verify do Claude não tem mais shell (STATUS, "Não provado").
5. Rótulo "read-only" da ajuda do `run` e do painel: alinhar à barreira
   por provider, com os snapshots.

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
