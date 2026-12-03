# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-12-03)

- v0.9.1 publicada: `main` e tag `v0.9.1` em `ff220a5`. Fecha o furo de
  integridade do `--isolate` (sockets de arquivo do host). CI 41 de 41 e
  verificação real com Codex e AGY aprovada (C1–C7, I1–I5).
- Esteira `dev` → `main` em vigor (ver `AGENTS.md`); a `dev` já contém a
  v0.9.1.
- v0.10.0 (simplificação) com todos os itens do [ROADMAP](ROADMAP.md)
  feitos na `dev`. O último, `tests/lib.sh` comum com os mutantes
  reaplicados, está commitado localmente e sem push. Suíte local 44 de 44,
  `shellcheck -S error` limpo, snapshots sem diff, 11 mutantes pegos.
  Último CI verde: `ddd6c63` (run `46791272375`).
- Decisões do humano em 2026-12-01: a nova ordem das chaves no
  `config.env` (codex, claude, agy, opencode; modelo antes de esforço)
  fica; o `format_duration` do `loop.sh` (sem zeros à esquerda, vai para
  logs e hooks) fica separado de `fmt_duration`.
- `test-isolate-run` falha sob carga alta (ver [STATUS](STATUS.md)); em
  2026-12-01, `test-watch-pty.py` ("tecla p nao criou pedido de pausa")
  falhou uma vez. Rodar a suíte com a máquina livre.

## Próxima ação

- Com o ok do humano: push da `dev` e conferir o CI verde.
- Depois, preparar a promoção da v0.10.0 (CHANGELOG com versão e data,
  `--ff-only` para a `main`, tag). Push, promoção e tag só com o ok do
  humano.
- Opcional, para decidir: tirar as esperas fixas do caso 7b e da prova de
  interrupção, como foi feito no 7c.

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
