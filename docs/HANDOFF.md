# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-16)

- A v0.13.5 está publicada: `main`, `origin/main` e a tag anotada `v0.13.5`
  em `27aee55`. A suíte deu 72 de 72 local, e o CI da `dev` fechou verde
  antes do fast-forward. O CI da `main` (`49730818600`) e o da tag
  (`49730821142`) ainda rodavam neste registro: confira com
  `gh run view <id>` e anote o resultado no STATUS.
- A `dev` está à frente de `origin/dev` só com docs: o plano da v0.13.6 e
  este registro. Sem push, à espera do ok.
- O trabalho parou a pedido do humano, que está em outro projeto. Nenhum
  código da v0.13.6 foi escrito, e nenhuma sessão real foi gasta.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- O Claude Code se atualizou sozinho para 2.1.348, e o layout foi medido na
  2.1.346: o `doctor` avisa. Os outros três estão `ok`.
- Restam no `/tmp` sobras de ondas anteriores, de 2026-11-21 a 2026-12-10,
  cerca de 430 MB, sem conferência contra a auditoria: cinco
  `medicao-layout.*` (`0lbM0Sg4`, `40N7toco`, `IXkHvzmJ`, `TxHFEHrE`,
  `knFRvDsX`), `le-verifica/{agy,claude,codex,fallback,r2}`, `le-real.*`,
  `le-sonda-*`, `le-audit-*`, `le-preflight.*`, `le-juiz-base.*` e logs
  `le-*.log`. Apagar só com o ok do humano.

## Próxima ação

Executar o [PLANO-v0.13.6](PLANO-v0.13.6.md), depois das respostas do humano
às três perguntas abaixo. Os fatos sem cota já estão levantados no plano. O
primeiro passo é o item 1, que não gasta cota: teste vermelho do preflight do
AGY, com mock.

Antes de gastar cota, confira de novo os saldos e as versões das CLIs: os do
plano são de 2026-12-16 e mudam sozinhos.

## Decisões pendentes do humano

- **Ok de cota da v0.13.6, por conta:** Claude 2 sessões (teto 4), ChatGPT 4
  (teto 8, Codex e OpenCode na mesma conta) e AGY 2 (teto 4). O AGY só depois
  de 2026-12-19 às 20:48, quando a cota semanal renova (restavam 8%).
- **Regra do gate 3 no Claude sem shell** (plano, "Decisão do humano"):
  quando a task pede a saída de um comando que o gate 2 não rodou, a)
  reprovar, recomendado e sem cota; ou b) aceitar a dedução pela leitura,
  com 6 a 12 sessões a mais do Claude.
- **Push dos commits de docs da `dev`.**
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
