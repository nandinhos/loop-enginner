# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-01)

- v0.9.1 publicada: `main` e tag `v0.9.1` em `ff220a5`. Fecha o furo de
  integridade do `--isolate` (sockets de arquivo do host). CI 41 de 41 e
  verificação real com Codex e AGY aprovada (C1–C7, I1–I5).
- Esteira `dev` → `main` em vigor (ver `AGENTS.md`); a `dev` já contém a
  v0.9.1.
- v0.10.0 em andamento na `dev` (helper de duração, caso 7c estável,
  fatos de provider nos adapters). A `dev` está 2 commits à frente da
  `origin/dev`, sem push: `41acde8` (teste de caracterização) e o commit
  da refatoração. CI desses commits pendente; conferir no log que a seção
  interativa de `test-cli-provider-facts` rodou (não `PULADO`). Suíte 42 de
  42, `shellcheck -S error` limpo, 82 avisos em `shellcheck -S style` sobre
  bin, lib, adapters e `install-global.sh` (não deixar subir), snapshots
  sem diff.
- CI da `dev` verde em `6ac04e6` (run `46596607073`) depois de estabilizar
  o 7c. Observado em 2026-12-01: com três suítes em paralelo na mesma
  máquina, outro caso de `test-isolate-run` falhou uma vez ("processo do
  provider sobreviveu ao vigia sob o sandbox"); sozinho, passa. Vigiar no
  CI antes de tratar.

## Próxima ação

- v0.10.0 (simplificação) na `dev`, item a item, conforme o
  [ROADMAP](ROADMAP.md). Feitos: linha de base, funções mortas, helper
  único de duração, caso 7c estável e fatos de provider nos adapters
  (`test-cli-provider-facts`). Próximo item: eliminar as repetições na CLI,
  no kill-tree, na formatação do painel/relatório e no desenho das caixas.
- Em todo item: suíte verde, `shellcheck -S error` limpo e
  `bash tests/test-snapshots.sh` sem diff.

## Decisões pendentes do humano

- Medir Claude e OpenCode com strace (consome cota) para liberá-los no
  `--isolate`.
- Abordagem para IPC/keyring, sockets abstratos e rede.
- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
- Apagar as branches já integradas (`feat/isolamento`, `integra/v0.8.0`,
  `dev-fase-*`).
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
