# Relatorio Pos-Execucao — Loop Enginner

- **Projeto:** demo
- **Branch:** main
- **Run ID:** `run-02`
- **Status Final:** `failed` (supervisor: `desativado`)
- **Documento de Fases:** ?

## Metricas de Tempo e Execucao

| Metrica | Valor |
|---|---|
| Inicio | 14/11/2023 22:13:20 |
| Fim | 14/11/2023 22:15:25 |
| Duracao total | 2m 05s |
| Fases | 1/2 concluidas (1 falharam, 0 puladas) |
| Tasks | 2/3 |
| Retomadas do supervisor | 0/3 |

## Modelo, Provider e Tokens

| Campo | Valor |
|---|---|
| Engine primaria | codex |
| Provider efetivo | codex |
| Cadeia de fallback | — |
| Modelo configurado | `m1` |
| Modelos observados nos logs | `n/d` |
| Esforco / Profile | high / — |
| Tokens observados | n/d (estado legado sem identidade verificavel dos logs) |

## Entregas por Fase

| Fase | Titulo | Status | Commit | Diff | Duracao | Ciclos | Provider | Gates |
|---|---|---|---|---|---|---|---|---|
| F1 | Adicionar soma | done | `abcdef1` adiciona soma | sem mudancas | 1s | 1 | `codex` | `G0✓ G1✓ G2✓ G3✓` |
| F2 | Adicionar subtracao | failed | `—` — | — | — | 2 | `codex` | `G0✓ G1✓ G2✗ G3·` |

## Trilha de Recuperacao e Debug Sistematico

- **Ultima acao do supervisor:** nenhuma
- **Ultimo erro:** `testes falharam com exit 1`
- Fase 2: 2 ciclos
