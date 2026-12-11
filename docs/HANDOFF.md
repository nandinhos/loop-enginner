# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- A v0.13.2 foi publicada em 2026-12-10. A `main` e a `origin/main` estão
  em `51416ab`, com a tag anotada `v0.13.2`. O CI deu verde, 66 de 66, na
  `dev` (run `48643194706`), na `main` (`48645357597`) e na tag
  (`48645356529`). A versão traz:
  - o caminho do log do gate 2 no prompt do verify;
  - o esforço próprio do verificador;
  - o modelo e o esforço no painel;
  - a suíte hermética para variáveis de provider;
  - os layouts do Claude 2.1.341 e do AGY 1.5.28.

  Provas no [STATUS](STATUS.md).
- A onda [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md) cumpriu as
  etapas 0 a 7. O plano de nível superior foi para
  [arquivo/PLANO-v0.13.2.md](arquivo/PLANO-v0.13.2.md). O plano do dogfood
  fica em `docs/dogfood/`, junto com as fases e as autorizações dele, como
  nas ondas anteriores. O HANDOFF anterior mandava mover os dois.
- A `dev` é a `main` mais este registro.
- Limpeza feita em 2026-12-10, a pedido do humano. Foram apagados:
  - o worktree `~/projects/loop-enginner-dogfood`;
  - a branch `dogfood/v0.13.2-verify` (`f1a7484`, já integrada);
  - os 6 runners `/tmp/le-runner-*`;
  - o clone `~/projects/le-debug-spadaer`.

  Antes disso, o `.loop-enginner/` do worktree foi copiado para
  `~/projects/loop-enginner-audit/v0.13.2-verify-72243aa/worktree-runtime/`
  (29 arquivos, `diff -r` sem diferença), como nas ondas anteriores. Não
  sobrou container, rede nem volume do clone.
- Lições do ciclo, decididas pelo humano em 2026-12-10: foram gravadas na
  memória a dos pools de rede do Docker esgotados (Sail com sub-rede
  explícita num override excluído) e a do clone Laravel descartável
  (`vendor/`, `.env` e `public/build`). A do caminho absoluto para
  artefatos do loop não foi gravada, porque o README já registra o caso.

## Próxima ação

Em andamento (2026-12-10): a onda [PLANO-v0.13.3](PLANO-v0.13.3.md), com o ok de
cota do humano ("execute, não tem problema o uso de cotas"). Ela cobre os
itens abaixo, menos o modelo observado no painel.

Candidatas à v0.13.3:

1. Verify do Claude com restrição real de ferramentas: `--tools` no lugar
   de `--allowedTools`, depois de conferir na documentação do Claude Code.
   Hoje, junto com `--dangerously-skip-permissions`, a opção não restringe
   nada: no run 4, houve 2 chamadas `Bash`, só de leitura. A ajuda do
   `run` e o painel ainda dizem "read-only" e mudam junto, com os
   snapshots.
2. Variáveis da sessão do Claude Code herdadas pelo loop (`CLAUDE_EFFORT`
   etc.): o adapter só remove `CLAUDECODE`. Medir. Está no STATUS, em "Não
   provado".
3. Defeito do relatório visto no run 1 do `spadaer`: o rodapé de tokens do
   verify do Codex sai intercalado, e o modelo fica `n/d` no modo texto.
   Corrigir junto com o modelo observado no painel.
4. Rodada de Debug Sistemático sobre um vermelho de código ou de
   especificação, com engine real. É o critério A4, ainda não provado.
   Consome cota.
5. OpenCode com o provider da OpenAI: o humano informou em 2026-12-10 o
   modelo `openai/gpt-6.1-terra`, que aparece em `opencode models openai`.
   Falta conferir o modelo numa sessão real, com
   `LOOP_ENGINNER_OPENCODE_MODEL=openai/gpt-6.1-terra`. Consome cota.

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
