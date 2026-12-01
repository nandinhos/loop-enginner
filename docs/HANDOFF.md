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
- v0.10.0 em andamento na `dev`, que está **4 commits à frente da
  `origin/dev`, sem push** (push só com o ok do humano): `7dc2b2b`
  (linha de base `test-snapshots`), `021cb9a` (funções mortas removidas),
  `1860ecf` (handoff) e o commit do helper único de duração
  (`lib/duration.sh`). Árvore limpa. Suíte 42 de 42, `shellcheck -S error`
  limpo, 82 avisos em `shellcheck -S style` sobre bin, lib, adapters e
  `install-global.sh` (não deixar subir), snapshots sem diff.

## Próxima ação

- v0.10.0 (simplificação) na `dev`, item a item, conforme o
  [ROADMAP](ROADMAP.md). Feitos: linha de base, funções mortas e helper
  único de duração. Próximo item: o que a CLI sabe de cada provider passa
  para os metadados do adapter.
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
- **Segurança, fora deste repo:** as duas credenciais do OpenCode expostas
  em 22/11 foram trocadas em 2026-11-30. Elas agora ficam em arquivos
  privados (pasta 700, arquivos 600) e o `opencode.json` guarda só
  referências `{file:...}`, no WSL e no Windows. Os backups com as chaves
  antigas foram apagados. O humano testou e confirmou o Context7 e o Nexusyn
  nos dois ambientes. Em 2026-12-01 a chave antiga do Context7 (que estava
  em 4 repos públicos no GitHub) foi revogada e trocada em todas as configs
  do WSL; os backups e as linhas do histórico do zsh com ela foram
  apagados. O Nexusyn foi trocado pelo humano nos Hermes local e da VPS.
  Pendentes do humano: confirmar a revogação do token antigo do Nexusyn e
  decidir o commit da troca para `${CONTEXT7_API_KEY}` nos repos
  `aidev-superpowers-v3-1`, `design-system-pro`, `personal_fin` e
  `spadaer`.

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
