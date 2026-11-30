# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-11-30)

- v0.9.0 publicada: `main`, `feat/isolamento` e a tag `v0.9.0` em `2b69234`.
  O CI remoto passou nas três refs, com bwrap e sem testes pulados.
- Antes da tag entraram dois ajustes aprovados pelo humano: `--isolate`
  recusa Claude e OpenCode (layout não medido) e a documentação foi
  consolidada, com um papel por arquivo.

## Próxima ação

- **P0, antes da v0.10.0:** fechar o furo de integridade do `--isolate`
  (sockets do host alcançáveis, Docker confirmado; ver STATUS). Fazer com
  teste vermelho primeiro.

- v0.10.0 (simplificação do código) na esteira `dev` (já alinhada à `main`
  em `073ea53`), conforme o plano no [ROADMAP](ROADMAP.md) e a esteira
  `dev` → `main` do `AGENTS.md`. Inclui enxugar o README
  (367 linhas), que ficou para depois por decisão do humano.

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
- **Segurança, fora deste repo:** duas credenciais de uma configuração local
  do OpenCode apareceram na saída de uma ferramenta em 22/11 e não foram
  comprovadamente rotacionadas. Roteiro em
  [arquivo/HANDOFF-VARREDURA-SEGREDOS.md](arquivo/HANDOFF-VARREDURA-SEGREDOS.md).

## Regras que não mudam

- Run real consome cota: só com o ok explícito do humano.
- `git push`, tags e `./install-global.sh` também só com o ok do humano.
- Commits em pt-BR, sem `Co-Authored-By` (ver `AGENTS.md`).
- Evidência antes de afirmar. Um critério tem que provar que a ação
  aconteceu: ausência de efeito não prova nada.
- Não contornar o hook do CEH nem os bloqueios de segurança.
- Comandos `sudo` vão para o terminal do humano, sem `!` na frente.
- O `strace` temporário fica em `/tmp/loop-strace.HwAVkk` e some num reboot.
