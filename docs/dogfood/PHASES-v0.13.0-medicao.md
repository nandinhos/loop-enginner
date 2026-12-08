# v0.13.0-medicao — Ferramenta de medição do layout (refazer da fase 2 do ciclo C)

Plano em formato de fases do Loop Enginner (`## Phase N:` + `- [ ]`), para
rodar em dogfood (runner lacrado, juiz como gate 2, hook auditor). O roteiro
do operador está em `PLANO-v0.13.0.md`, seção "Refazer da fase 2". Este
texto antes da primeira fase não chega ao engine: cada fase repete as
regras.

## Phase 1: Ferramenta de medição do layout

Regras (sessão nova, releia): siga o `AGENTS.md` (shell estrito,
fail-closed, documentação junto com o código, nada de nome de projeto, de
usuário ou de máquina no código, nos testes ou nos documentos). Teste nunca
chama engine real: mock no PATH. Não altere gates, formato de fases,
prompts do motor nem mensagens de commit do motor. O juiz (gate 2) bloqueia
mudança em arquivo de `tests/` já consolidado e rejeita teste novo
(`tests/test-*.sh`) que passe no código de base. As saídas congeladas em
`tests/snapshots/` também são consolidadas: esta fase não muda nenhuma
(nem ajuda, nem `status`, nem relatório, nem painel). Mudança de
comportamento entra no `CHANGELOG.md`, em `## Não lançado`, e no
`README.md` e no `docs/STATUS.md` no mesmo commit. **Não edite
`docs/HANDOFF.md`**: quem cuida dele é o operador.

Contexto: o protótipo do operador provou a medição. Sob `strace -ff` (um
arquivo por processo) não há chamada partida; com `-f` num arquivo só, o
trace do AGY teve 15 mil linhas `<unfinished ...>`. O `strace` custa caro
(o run do Codex foi de 44 s para 9 min); com `--seccomp-bpf`,
`tests/test-isolate-claude.sh` caiu de 318 s para 46 s sob `strace -ff`,
com a mesma recusa. Com `-y`, o `strace` decora cada descritor com o
caminho real que o kernel conhece (`AT_FDCWD</d>`, `3</d>`), e é isso que
permite resolver caminho relativo. Só escrita recusada dentro dos
diretórios de estado pede mudança de layout. As recusas fora deles vêm do
ambiente do usuário (shell, hooks, outros projetos) e trazem o nome da
máquina e do usuário: nunca vão para o repo e saem mascaradas.

Linhas do `strace` 6.8 com `-ff -y`, adaptadas de traces reais (HOME
trocada por `/h`; o `strace` alinha o `=`). `access` e a leitura não são
escrita:

```
openat(AT_FDCWD</h/w>, "/h/.codex/shell_snapshots/a.sh", O_WRONLY|O_CREAT|O_TRUNC|O_CLOEXEC, 0666) = -1 EROFS (Read-only file system)
unlinkat(3</h/.codex/shell_snapshots>, "b.sh", 0) = -1 EROFS (Read-only file system)
fchdir(3</h/.codex/shell_snapshots>) = 0
mkdir("novo", 0777)                     = -1 EROFS (Read-only file system)
unlink("/h/.codex/shell_snapshots/c.sh") = -1 EROFS (Read-only file system)
mkdir("/h/.claude.json.lock", 0777)     = -1 EROFS (Read-only file system)
unlinkat(AT_FDCWD</h/w>, "/h/.npm/_cacache/tmp/38d4f87b-32b4-4fa2-93f1-771e987b0cf8", 0) = -1 EROFS (Read-only file system)
access("/h/.opencode", W_OK)            = -1 EROFS (Read-only file system)
openat(AT_FDCWD</h/w>, "/h/.local/bin/env", O_RDONLY|O_CLOEXEC) = -1 EACCES (Permission denied)
```

Um `mkdir -p` real anda com `chdir` relativo e cria o último nível com
`mkdir` relativo (aqui fora da HOME, então ignorado):

```
openat(AT_FDCWD</h/w>, "/etc/ld.so.cache", O_RDONLY|O_CLOEXEC) = 3</etc/ld.so.cache>
mkdir("/tmp", 0777)                     = -1 EEXIST (File exists)
chdir("/tmp")                           = 0
mkdir("cache-1000", 0777)               = -1 EEXIST (File exists)
chdir("cache-1000")                     = 0
mkdir("oh-my-zsh", 0777)                = -1 EROFS (Read-only file system)
```

Tabela de resolução (completa; o que ela não cobre vira `indeterminado`,
nunca um palpite):

| Caso | Regra |
|---|---|
| Processo | Cada `tr.*` é um processo, lido em ordem, com o seu diretório de trabalho (cwd), que começa desconhecido. Nada passa de um arquivo para outro. Limite declarado: threads compartilham o cwd, e um `chdir` numa thread não aparece no arquivo da outra. |
| Decoração | Toda `AT_FDCWD</d>` numa linha, de qualquer chamada, define o cwd como `d`. |
| `chdir("p") = 0` | `p` absoluto: o cwd vira `p`. Relativo com cwd conhecido: vira `cwd/p`. Relativo com cwd desconhecido: continua desconhecido. |
| `fchdir(N</d>) = 0` | O cwd vira `d`. |
| `chdir` ou `fchdir` que falhou | Nada muda. |
| Caminho absoluto | É o próprio caminho. |
| Relativo em chamada `*at` | Resolve contra a decoração do próprio descritor (`AT_FDCWD</d>` ou `N</d>`). |
| Relativo em chamada sem `at` | Resolve contra o cwd. Com cwd desconhecido, vira `indeterminado`. |
| Argumentos que contam | `rename*`: origem e destino. `link*`: só o novo. `symlink*`: só o caminho do link (o alvo é texto). As demais: o único caminho. |
| Normalização | Léxica: tira `.` e barras repetidas, `..` sobe um nível e nunca passa de `/`. Não segue link simbólico. |
| Trace partido | Linha com `<unfinished ...>` ou `resumed>`: a análise para com saída 2 e diz que o trace precisa de `-ff`. |
| Fora do ASCII | O `strace` escapa em octal os bytes não imprimíveis. HOME ou diretório de `dirs` com caractere fora do ASCII imprimível: saída 2, porque não daria para casar os caminhos. |

- [ ] Criar `tools/measure-layout.sh PROVIDER` (consome cota; uso manual do operador). O nome do provider só pode ter letras minúsculas e precisa existir `adapters/PROVIDER.sh`. A ferramenta exige o `strace`, verificado primeiro, e o isolamento (`isolate_check`), e recusa com saída 2 e o motivo. Ela cria um repo descartável num diretório temporário privado (umask 077), com commit de base e um `PHASES.md` de uma task feita pelo terminal (`printf 'ola\n' > ola.txt` pela ferramenta de shell). Roda `loop-enginner install` e `bin/loop-enginner run --isolate --no-supervise --engine PROVIDER --max-cycles 1 --test-cmd 'test -s ola.txt' PHASES.md` sob `strace -ff -y --seccomp-bpf -qq -e trace=%file,fchdir -e signal=none -o DIR/tr`, com entrada fechada, sessão nova e timeout de 30 min. Grava em `DIR`:
  - a versão instalada (`versao`, por `provider_version_installed`);
  - os diretórios de estado do adapter (`dirs`, um por linha);
  - em `DIR/run`, linhas `chave<TAB>valor`:
    - `status`: o `META status` do `run.tsv`, ou `ausente`;
    - `commit`: `sim` se a fase gerou commit;
    - `alerta`: `sim` se existe `.loop-enginner/state/isolate.alert`;
    - `credencial`: `ok` se cada entrada `cred` do layout continua arquivo regular, não vazio e com o mesmo modo de antes do run; senão, o motivo, sem conteúdo.

  Depois, chama o modo de análise e imprime o caminho de `DIR`.
- [ ] Modo `tools/measure-layout.sh PROVIDER --analisar DIR` (sem provider, sem `strace`). Lê `DIR/tr.*`, `dirs`, `versao` e `run`; faltar qualquer um dá saída 2. A HOME é a do ambiente. Aplica a tabela de resolução acima e conta só as chamadas de escrita que voltaram `-1 EROFS` ou `-1 EACCES`:
  - `open`, `openat` e `openat2` com `O_WRONLY`, `O_RDWR`, `O_CREAT` ou `O_TRUNC`;
  - `creat`, `mkdir*`, `mknod*`, `unlink*`, `rmdir`, `rename*`, `link*`, `symlink*` e `truncate`.

  Classifica cada caminho resolvido:
  - **`dentro`**: igual ou abaixo de um diretório de `dirs`. Agrupa pelo primeiro componente abaixo dele; o próprio diretório conta como `.`.
  - **`fora`**: senão, sob a HOME. Agrupa pelo primeiro componente abaixo da HOME. É informativo.
  - **`indeterminado`**: sem base. Agrupa pela chamada e pelo caminho como escrito.
  - Fora da HOME: ignorado.

  Imprime, nesta ordem:
  - `versao<TAB>V` (ou `ausente`) e `layout_version<TAB>V`, do adapter;
  - as linhas de `run`;
  - as linhas `dentro<TAB>DIR_ESTADO<TAB>COMPONENTE<TAB>N`, `indeterminado<TAB>CHAMADA<TAB>CAMINHO<TAB>N` e `fora<TAB>COMPONENTE<TAB>N`, cada tipo em ordem, onde N é o número de chamadas.

  Em tudo que imprime, nesta ordem:
  1. a HOME vira `~`;
  2. o nome do usuário (`id -un`) e o da máquina (`hostname`) saem mascarados;
  3. UUID e hexadecimal de 12 ou mais caracteres viram `<id>`;
  4. 3 ou mais dígitos viram `<n>`.

  A ordenação de cada tipo usa `LC_ALL=C sort`, para dar o mesmo resultado em qualquer locale.
- [ ] Saídas, nesta precedência: 2 quando não dá para analisar (recusa, arquivo faltando, trace partido, fora do ASCII); 4 com run não concluído, sem commit, com alerta ou com credencial alterada (dizendo qual, no stderr); 3 com alguma linha `dentro` ou `indeterminado`; 0 com status `finished`, commit, sem alerta, credencial `ok` e nenhuma linha `dentro` ou `indeterminado`. Run que falhou e tem linha `dentro` sai 4, não 3. Com saída 0 e versão instalada diferente do `layout_version`, imprime `atualize layout_version de ANTIGA para NOVA em adapters/PROVIDER.sh`. A ferramenta nunca escreve no repo
- [ ] Criar `tests/test-measure-layout.sh`. No código de base a ferramenta não existe, e é isso que torna o teste válido para o juiz. Cobrir:
  - **Análise sobre `DIR` de fixture com `HOME=/h`**, com as linhas reais acima:
    - `dentro` contado pelo `openat` absoluto, pelo `unlinkat` com descritor decorado, pelo `mkdir` relativo depois do `fchdir` e pelo `unlink` absoluto;
    - `fora` contado (`.claude.json.lock`, `.npm`);
    - `access` e leitura ignorados;
    - `mkdir -p` com `chdir` relativo resolvido: fora da HOME é ignorado, e uma variante sob `/h` conta `fora`.
  - **Um `tr.*` por regra da tabela:**
    - relativo sem `at` antes de qualquer decoração: `indeterminado`, saída 3;
    - `chdir(".codex")` com cwd desconhecido, seguido de `mkdir("x")`: `indeterminado`;
    - `chdir` que falhou não muda o cwd;
    - `..` normalizado entra em `dentro` (`/h/w/../.codex/x`);
    - `renameat2` conta os dois caminhos;
    - `linkat` conta só o novo;
    - `symlinkat` conta só o link;
    - um cwd de um arquivo não vale em outro;
    - linha `<unfinished ...>`: saída 2.
    - HOME com caractere fora do ASCII: saída 2.
  - **Normalização e máscara:** normalização (`<id>`, `<n>`), máscara de máquina e usuário (também com nome de máquina que tem 3 ou mais dígitos) e ordem `LC_ALL=C` das linhas.
  - **Códigos de saída:**
    - saídas 0 e 3;
    - saída 4 por status, por falta de commit, por alerta e por credencial;
    - saída 4, e não 3, com run falho e linha `dentro`;
    - saída 2 sem `run`;
    - linha de atualização do `layout_version`.
  - **Recusas do modo real:** recusa provider desconhecido e recusa sem `strace` no PATH, com saída 2.
  - **Modo real com mock `codex` no PATH e HOME de fixture.** Precisa de `strace` utilizável (no PATH e capaz de rastrear `true`) e de isolamento disponível; sem eles, sai `PULADO` com o motivo, só nessa parte, serializada com `_isolation_lock` de `tests/lib.sh`. O mock responde `--version` imprimindo uma versão e saindo antes de qualquer efeito, porque a leitura da versão roda no host.
    - Sai 3 quando o mock apaga um arquivo existente não declarado em `CODEX_HOME`, com uma linha `dentro` com a entrada.
    - Sai 0 quando não apaga.
    - Depois de cada um, nenhuma raiz privada sobra em `TMPDIR` (como no caso 8 de `tests/test-isolate-run.sh`) e nenhuma cópia da credencial de fixture aparece em `DIR`.
- [ ] No `README.md`, seção "Compatibilidade de providers":
  - `layout_version` como fonte, o `doctor` e o aviso do gate 0;
  - a ferramenta (cota, `strace`);
  - linhas `dentro` pedem mudança de layout; linhas `indeterminado` pedem leitura do trace; linhas `fora` são informativas e pessoais e não vão para o repo;
  - limite: threads compartilham o diretório de trabalho, e o trace de uma não mostra o `chdir` da outra;
  - política de versão:
    - os quatro providers são medidos a cada release, com o ok do humano (a medição consome cota), e o `CHANGELOG` lista as versões verificadas;
    - patch quando só `layout_version` muda; minor quando um layout muda ou entra provider novo;
  - gatilho: se um provider precisar de recusa intencional dentro de um diretório de estado, criar um tipo somente leitura explícito no layout (não existe hoje).
- [ ] Documentação e CI:
  - No `AGENTS.md`, mapa rápido: `lib/provider-version.sh` e `tools/measure-layout.sh`.
  - No `docs/STATUS.md`, uma linha na tabela de provas com `test-provider-version`, `test-isolate-drift-hint` e `test-measure-layout`.
  - No `docs/ROADMAP.md`, remover o item "Repetir as sondas de layout a cada atualização de provider".
  - No `.github/workflows/ci.yml`, incluir `strace` no passo que instala `shellcheck` e `bubblewrap`, e no nome do passo, para o modo real de `tests/test-measure-layout.sh` rodar no CI.
  - Nada muda em `tests/test-syntax.sh`: o `shellcheck` de `tools/*.sh` já roda em `tests/test-dogfood-judge.sh`.
  - Registrar no `CHANGELOG.md`.
