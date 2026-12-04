# Roadmap

Só a direção. O que já saiu está no [CHANGELOG](../CHANGELOG.md); o estado
e as provas, no [STATUS](STATUS.md).

## Isolamento (continuação da Fase E)

- Medir com strace os layouts de estado de Claude e OpenCode e liberá-los no
  `--isolate`.
- Repetir as sondas de layout a cada atualização de provider, registrando a
  versão e o diff contra o layout declarado.
- Fronteira de IPC/keyring, sockets abstratos e rede (filtro por destino é
  uma fase própria). Decisão pendente com base no
  [inventário medido no sandbox](arquivo/IPC-INVENTARIO-2026-12.md).

## Validação ao vivo ainda pendente

- Fallback real entre providers.
- Pausa e retomada com engine real.

## Adiados

- Testes de caracterização dentro do run (autorização `caracterizacao` com
  `sha256` homologado entre fases), até existir um caso real.
- OpenCode com Context Mode
  ([plano arquivado](arquivo/PLANO-CONTEXT-MODE.md)).
- Container/Docker como alternativa ao bwrap.
