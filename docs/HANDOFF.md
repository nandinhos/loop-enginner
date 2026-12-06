# HANDOFF

## Fase atual

- Branch `dogfood/v0.10.5`, commit de referência `fe338e1`.
- Mudanças sem commit em `tests/test-watch-pty.py`, `CHANGELOG.md`,
  `docs/STATUS.md` e neste arquivo. A fase amplia o limite de espera do
  teste de pseudoterminal do painel.
- A linha de base e as cinco repetições passaram pelo juiz lacrado.
  O [STATUS](STATUS.md) registra os comandos, códigos de saída e tempos.

## Próxima ação

O motor consolida a Phase 1. Após a pausa prevista no
[plano da v0.10.5](dogfood/PLANO-v0.10.5.md), retome a mesma sessão com
`resume` para iniciar a Phase 2.

Nenhum bloqueio na Phase 1.

## Pendências fora da fase

- O [plano da v0.10.5](dogfood/PLANO-v0.10.5.md) reúne as verificações reais,
  a decisão sobre IPC e rede e a limpeza de backups e branches.
- A decisão sobre as tags históricas segue no
  [handoff arquivado](arquivo/HANDOFF-ate-v0.9.0.md).
