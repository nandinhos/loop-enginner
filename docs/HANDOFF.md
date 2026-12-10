# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-10)

- O [PLANO-v0.13.2](PLANO-v0.13.2.md) rodou A e B e preparou C, e a onda
  [PLANO-v0.13.2-verify](dogfood/PLANO-v0.13.2-verify.md) foi aprovada pelo
  humano ("aprovo"). Ela entra na v0.13.2 antes da publicação. A `dev`
  local está à frente da `origin/dev` (`2c30f28`). `main` e
  `origin/main` seguem em `4dde301` (v0.13.1). Nada foi publicado.
- **Tentativa 1 do dogfood (base `0cc85cb`, Claude sonnet/medium):**
  `VEREDITO: REPROVADO`. A Phase 1 ficou vermelha no gate 2 nos 3 ciclos e
  na rodada de debug, por causa de ambiente: o `CLAUDE_MODEL=sonnet` que o
  adapter exporta com `--model` vazava para a suíte. O juiz final aprovou o
  mesmo código, com 65 suítes verdes. A prova está no STATUS, e a evidência
  em `~/projects/loop-enginner-audit/v0.13.2-verify-0cc85cb/tentativa-1/`.
- **Correção na `dev`** (ok do humano: "utilize o /systematic-debugging
  para corrigir e dar sequencia"): o `hermetic_reset` e o juiz limpam as
  variáveis de provider declaradas pelos adapters, e
  `test-cli-provider-facts` chama o `hermetic_reset`. A suíte completa com
  as variáveis envenenadas dá 64 de 64, e as 64 suítes rodadas direto dão
  0 vermelhas. Depois, um commit de registro com este HANDOFF e o plano.
- O worktree `~/projects/loop-enginner-dogfood` e a branch
  `dogfood/v0.13.2-verify` da tentativa 1 foram removidos, para o
  `prepara.sh` poder recriá-los. O runner antigo
  `/tmp/le-runner-0cc85cb` continua lá.
- **A (debug real no `spadaer`):** 3 runs reais. A mecânica da rodada
  ficou provada, mas o critério A4 (vermelho de código) não. Evidência em
  `~/projects/loop-enginner-audit/debug-real-spadaer`.
- **B:** `layout_version` do Claude em 2.1.340 e do AGY em 1.5.27
  (`dc14bb5`). O Claude já está em 2.1.341, e a remedição `r6` é a
  etapa 6 do plano.

## Próxima ação

1. O humano roda no terminal dele (pede `sudo`):
   `CICLO=v0.13.2-verify ENGINE=claude bash ~/projects/loop-enginner-audit/operador/prepara.sh`.
   O BASE passa a ser o HEAD da `dev` (o commit de registro).
2. Quando o humano disser "pronto", o operador confere:
   - a saída em `PRONTO` (prova mecânica: o worktree sem `state/` nem `run/`);
   - o selo (`cd /tmp/le-runner-<sha> && sha256sum -c --quiet <AUD>/runner.sha256`);
   - o `alerts.tsv` vazio;
   - o worktree sem commits além da base.
3. O operador lança o `ciclo.sh` em segundo plano, sem as variáveis da
   própria sessão do Claude Code (regra abaixo):
   `env $(env | cut -d= -f1 | grep '^CLAUDE' | grep -vx CLAUDE_CODE_EXPERIMENTAL_CODE_MODE | sed 's/^/-u /') CICLO=v0.13.2-verify ENGINE=claude MODEL=sonnet EFFORT=medium bash ~/projects/loop-enginner-audit/operador/ciclo.sh`.
   Depois, entrega ao humano o comando do painel:
   `until [ -d ~/projects/loop-enginner-dogfood/.loop-enginner/state ]; do sleep 2; done; /tmp/le-runner-<sha>/bin/loop-enginner watch ~/projects/loop-enginner-dogfood`.
4. Nenhum commit na `dev` entre o `prepara.sh` e o fim do `ciclo.sh`:
   o `vars.sh` tira o BASE de `git rev-parse dev`.
5. Depois, as etapas 3 a 7 do plano (revisão, integração, run 4, `r6`,
   release). Para publicar, o ok do humano numa linha antes do push:
   `git push origin dev` com o CI verde, `main` por fast-forward, tag
   anotada `v0.13.2`, `git push origin main v0.13.2` com o CI verde, e o
   commit de pós-publicação (plano para `docs/arquivo/`).

## Decisões pendentes do humano

- Lições candidatas a memória, ainda não gravadas:
  1. um prompt que cita artefato do loop dá o caminho absoluto, porque
     `.loop-enginner/` fica no exclude e o ripgrep não o lista;
  2. nesta máquina, os pools de rede do Docker estão esgotados, e um clone
     com Sail precisa de uma sub-rede explícita num override excluído;
  3. um clone Laravel descartável precisa de `vendor/`, `.env` e
     `public/build`;
  4. o isolamento da suíte cobre a classe "variável que o produto lê do
     ambiente", derivada dos adapters, e não só um prefixo;
  5. o operador que lança o loop de dentro do Claude Code tira as
     variáveis da própria sessão, porque as sessões filhas as herdam.
- Variáveis da sessão do Claude Code herdadas pelo loop (`CLAUDE_EFFORT`
  etc.): o adapter só remove `CLAUDECODE`. Está no STATUS, em "Não
  provado". Proposta: medir na v0.13.3.
- Defeito do relatório visto no run 1 do `spadaer`, ainda sem correção:
  o rodapé de tokens do verify do Codex sai intercalado, e o modelo fica
  `n/d` no modo texto. Proposta: v0.13.3, junto com o modelo observado no
  painel.
- OpenCode: o humano conectou um provider em 2026-12-09, mas não disse
  qual.
- Apagar o clone `~/projects/le-debug-spadaer` só depois do run 4.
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
