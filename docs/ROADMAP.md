# Roadmap

Só a direção. O que já saiu está no [CHANGELOG](../CHANGELOG.md); o estado
e as provas, no [STATUS](STATUS.md).

## v0.10.0 — simplificação sem perda de efetividade

Plano aprovado em 2026-11-30, na esteira `dev`, um commit por item, com a
suíte verde e diff vazio nos snapshots de saída em cada um:

- ~~linha de base congelada~~ feita: `test-snapshots` (suíte 42 de 42,
  `shellcheck -S error` limpo; 82 avisos de severidade menor, a não
  aumentar);
- ~~remover as funções mortas~~ feito;
- ~~um helper único de duração para os adapters, visível dentro do bwrap~~
  feito;
- ~~o que a CLI sabe de cada provider passa para os metadados do adapter~~
  feito;
- ~~eliminar as repetições na CLI, no kill-tree, na formatação do
  painel/relatório e no desenho das caixas~~ feito (`lib/proc.sh`,
  `lib/term.sh`; 74 avisos de estilo, a não aumentar);
- ~~aposentar `tools/fork-from-upstream.py` e o invariante dele no
  AGENTS.md~~ feito;
- ~~estabilizar o caso 7c de `test-isolate-run`~~ feito;
- ~~por último, um `tests/lib.sh` comum, com os mutantes conhecidos
  reaplicados~~ feito;
- ~~enxugar o README~~ feito;
- fora do escopo: os corpos protegidos pelo J2 e os layouts medidos.

## Isolamento (continuação da Fase E)

- Medir com strace os layouts de estado de Claude e OpenCode e liberá-los no
  `--isolate`.
- Repetir as sondas de layout a cada atualização de provider, registrando a
  versão e o diff contra o layout declarado.
- Fronteira de IPC/keyring, sockets abstratos e rede (filtro por destino é
  uma fase própria).

## Validação ao vivo ainda pendente

- Fallback real entre providers.
- Pausa e retomada com engine real.

## Adiados

- Testes de caracterização dentro do run (autorização `caracterizacao` com
  `sha256` homologado entre fases), até existir um caso real.
- OpenCode com Context Mode
  ([plano arquivado](arquivo/PLANO-CONTEXT-MODE.md)).
- Container/Docker como alternativa ao bwrap.
