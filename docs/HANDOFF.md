# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-11-30)

- v0.9.0 publicada (`main` e tag `v0.9.0` em `2b69234`).
- Branch `fix/isolate-sockets`, a partir da `main`: v0.9.1 pronta para
  revisão. Fecha o furo de integridade do `--isolate` (sockets de arquivo do
  host alcançáveis; o Docker respondia de dentro do sandbox). Suíte 41 de 41
  local e no CI. Verificação real com Codex e AGY aprovada (C1–C7, I1–I5).
- A esteira `dev` → `main` (modelo clássico) está na `dev`, que já foi
  enviada ao GitHub.

## Próxima ação

1. O humano revisa a v0.9.1 e autoriza push, CI e tag.
2. Promover `fix/isolate-sockets` para a `main` (fast-forward), criar a tag
   `v0.9.1` e levar a `main` para a `dev` (merge).
3. Seguir com a v0.10.0 na `dev`, conforme o [ROADMAP](ROADMAP.md).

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
  nos dois ambientes. Falta confirmar a revogação das chaves antigas nos
  painéis.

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
