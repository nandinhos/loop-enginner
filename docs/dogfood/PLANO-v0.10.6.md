# Plano v0.10.6 — ciclo curto das pendências pequenas

Roteiro do operador. As fases estão em `PHASES-v0.10.6.md` (autorizações em
`AUTHORIZATIONS-v0.10.6.tsv`); o protocolo completo está no
[README do dogfood](README.md). Etapa marcada **cota** só roda com o ok
explícito do humano; **ok** também espera o humano.

## Fases e ordem

1. **Daemons órfãos no CI** (só testes): a limpeza encerra todo processo
   com o diretório da suíte no comando. A prova é o CI sem `Terminate orphan
   process`, porque na máquina local o defeito não aparece.
2. **`login não verificável` no menu do `config`**, para provider sem
   consulta de login (AGY, OpenCode).
3. **Gates preservados no relatório depois de um resume**, com teste novo
   vermelho no base.

Cada fase proíbe o engine de editar o `docs/HANDOFF.md`: nos ciclos v0.10.4
e v0.10.5 ele o deixou desatualizado e, na v0.10.5, apagou seções.

O dogfood roda **sem** `--isolate` (o juiz roda a suíte inteira como
gate 2). Pausa e fallback já foram provados ao vivo; este ciclo não repete.

## Scripts do operador

Em `~/projects/loop-enginner-audit/operador/` (`vars.sh` com
`CICLO=v0.10.6` por padrão, `prepara.sh`). A base é a `dev` local no
momento do `prepara.sh`: não commite na `dev` entre o preparo e a revisão.

## Etapa 1 — Preparar (sem cota)

```bash
bash ~/projects/loop-enginner-audit/operador/prepara.sh   # termina em PRONTO.; anote o selo
```

## Etapa 2 — Run com painel (cota)

```bash
source ~/projects/loop-enginner-audit/operador/vars.sh
cd "$WT" && env "${AUDIT_ENV[@]}" "$RUNNER/bin/loop-enginner" run \
  --engine "$ENGINE" --test-cmd "$JUDGE" --dashboard "$PHASES"
```

Critério: três commits `feat(phase-N)`, ledger com as três fases,
`alerts.tsv` vazio, `docs/HANDOFF.md` igual ao da base.

## Etapa 3 — Auditoria, revisão e versão (ok)

Selo intacto, juiz sobre o resultado final, revisão R1–R5. Aprovado:
merge na `dev`, HANDOFF e STATUS pelo operador, suíte local, release
v0.10.6, push da `dev` e CI. Critério extra da Phase 1: o log do CI sem
`Terminate orphan process`. Com o CI verde, `main` por `--ff-only` e tag.
