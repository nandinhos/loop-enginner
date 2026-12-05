# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-05)

- Branch `dev`, sem push: v0.10.4 integrada (`073ba63`, `c3829e5`,
  `05d7e29`, do dogfood) sobre as correções da CLI (`6a39647`, `1b20cec`),
  mais o registro do run e o plano v0.10.5. A `origin/dev` está na `v0.10.3`.
- Dogfood v0.10.4 aprovado: 3 fases em 1h43m, juiz final J1–J4 com 46
  suítes verdes, R1–R5 sem bloqueio. A pausa com `p` não foi exercitada.
  Evidência lacrada em `~/projects/loop-enginner-audit/v0.10.4-1b20cec`
  (selo `ea88f701…eae3f`).

## Próxima ação

- Seguir o [plano v0.10.5](dogfood/PLANO-v0.10.5.md) a partir da Etapa 1:
  publicar a v0.10.4 (push da `dev`, CI verde, `main` por `--ff-only`, tag),
  com ok do humano. Depois, as etapas com cota: `--isolate` real, fallback
  real e o dogfood v0.10.5 com pausa obrigatória.
- Os scripts do operador (`vars.sh`, `prepara.sh`, `verifica-real.sh`,
  `pausa.sh`) ficam fora do repo, na pasta do ciclo indicada no plano.

## Decisões pendentes do humano

- Medir Claude e OpenCode com strace (consome cota) para liberá-los no
  `--isolate`.
- Abordagem para IPC/keyring, sockets abstratos e rede.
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
- O `strace` temporário fica em `/tmp/loop-strace.HwAVkk` e some num reboot.
