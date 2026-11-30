# HANDOFF — Loop Enginner

Só o delta e a próxima ação. O estado e as provas ficam no
[STATUS](STATUS.md); o histórico, no [CHANGELOG](../CHANGELOG.md). Na
retomada, confronte este arquivo com `git status` e `git log`.

## Onde estamos (2026-11-30)

- Branch `feat/isolamento`, à frente de `origin/feat/isolamento` e sem push,
  por decisão do humano.
- v0.9.0 preparada (`11b44dd`), com dois ajustes aprovados pelo humano em
  2026-11-30:
  - `--isolate` recusa Claude e OpenCode, que não têm layout medido;
  - a documentação foi consolidada: um papel por arquivo e o histórico em
    `docs/arquivo/`.

## Próxima ação

1. O humano revisa a v0.9.0.
2. Com o ok dele:
   - `git checkout main && git merge --ff-only feat/isolamento`;
   - a suíte na `main`;
   - `git tag -a v0.9.0 -m v0.9.0`;
   - push de `main`, `feat/isolamento` e `v0.9.0`;
   - observar o CI remoto com bwrap.
3. Depois disso, a v0.10.0 (simplificação do código), numa branch própria.
   O plano aprovado:
   - linha de base congelada: suíte, shellcheck e snapshots de `--help`,
     `config --check`, `report.md` e de um frame do painel;
   - remover as funções mortas (`recovery_session_get`, `rep_mtime`,
     `sup_log`, `adapter_agy_efforts`);
   - um helper único de duração para os adapters, visível dentro do bwrap;
   - o que a CLI sabe de cada provider passa para os metadados do adapter;
   - eliminar as repetições na CLI, no kill-tree, na formatação do
     painel/relatório e no desenho das caixas;
   - aposentar `tools/fork-from-upstream.py` e o invariante dele no AGENTS.md;
   - por último, um `tests/lib.sh` comum, com os mutantes conhecidos
     reaplicados;
   - fora do escopo: os corpos protegidos pelo J2 e os layouts medidos.

## Decisões pendentes do humano

- Medir Claude e OpenCode com strace (consome cota) para liberá-los no
  `--isolate`.
- Abordagem para IPC/keyring, sockets abstratos e rede.
- Repetir a sonda de bypass do AGY: exige aprovação no AGY ou desligar o
  hook do CEH. Não contornar.
- Apagar o backup `plugins.bak-agy_iso_home` do AGY.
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
