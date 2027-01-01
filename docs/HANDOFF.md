# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2027-01-01)

- A v0.15.0 está publicada: `main` e a tag `v0.15.0` em `aae635b`; a `dev` tem a mais só este
  handoff. Provas e
  limites no STATUS.
- O ciclo 4 do `gacpac-ti` terminou (3 runs, 15 fases). A auditoria dos três está
  em `~/projects/loop-enginner-audit/auditoria-desempenho-2026-12-28/`.
- O `config.env` do `gacpac-ti` (fora do Git) tem agora 4 ciclos, limite de
  comando de 14 min e o padrão de falha de ambiente.
- A instabilidade do gate visual de lá vinha da rede espelhada do WSL: a `eth2` perde e
  refaz o endereço sozinha. O navegador passou a rodar em rede isolada.
- O [plano](arquivo/PLANO-v0.13.6.md) foi arquivado. Ele lista o que observar
  na tarefa real.
- Evidência em `~/projects/loop-enginner-audit/v0.13.6-preflight-agy/`.
- Dois providers se atualizaram sozinhos, e o `doctor` avisa: Claude Code
  2.1.358 (layout medido na 2.1.346) e AGY 1.6.3 (medido na 1.5.31). Só
  importa com `--isolate`, e remedir gasta cota. O Codex e o OpenCode estão
  `ok`.
- A CLI está instalada nesta máquina: `~/.local/bin/loop-enginner` aponta
  para este repositório. O comando roda o que estiver em checkout aqui, hoje
  a `dev`.
- As sobras das ondas anteriores no `/tmp` (55 itens, cerca de 430 MB) foram
  apagadas com o ok do humano. As medições tinham cópia idêntica na auditoria.

## Próxima ação

A rodada 2 terminou aprovada e está publicada na `dev`, com CI verde (prova e tempos no
STATUS). Nenhum run em andamento. O worktree `~/projects/loop-enginner-dogfood` fica no
ramo `dogfood/v0.15.0-rodada2`, já integrado; os logs dele estão copiados na auditoria.

1. **Ler uma etiqueta impressa do `gacpac-ti` num celular real** (humano; a câmera exige HTTPS).
   O run de 2027-01-01 corrigiu o leitor: uma fase, um ciclo, 12min34s, US$ 1,25, quatro gates
   verdes. Commit `d25dc5f5`, publicado na `dev` de lá e ainda fora da `main`. Com o código
   novo, as 901 etiquetas foram lidas em 4 combinações de orientação e tamanho, sem texto
   errado. Em aparelho lento, a etiqueta parada pode repetir o aviso de já registrada.
   Evidência em `~/projects/loop-enginner-audit/leitor-qr-2027-01-01/`.
2. O ciclo 4 do `gacpac-ti` está na `main` de lá (`bb5e3494`, PR 3), com o Livewire 4.4.14; a
   `dev` tem a mais os cenários de navegador corrigidos (`69961fad`) e o leitor de QR. A lição 2 foi mantida em 2027-01-01.
   A migration `create_asset_code_sequence` já foi aplicada no banco local.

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
