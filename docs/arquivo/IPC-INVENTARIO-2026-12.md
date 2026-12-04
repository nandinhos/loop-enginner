# Inventário da fronteira de IPC, keyring e rede

Medição de 2026-12-04 no sandbox de `isolate_args impl`, com repositório
Git temporário e sem iniciar provider. A sonda obteve metadados de arquivos
e do kernel. Foram omitidos caminhos pessoais, endereços, números de porta
e valores de ambiente. A medição vale para o instante da coleta e para
as permissões e montagens da sonda. As sobreposições específicas de estado
de Codex e AGY podem alterar o que se vê em `~`.

## Resultado

| Categoria | Contagem | O que a sessão pode fazer |
|---|---:|---|
| Sockets de arquivo na árvore percorrível sob `~/…` | 194 | Referenciar os caminhos visíveis. Se o socket estiver ativo e as permissões permitirem, pode tentar interagir com o serviço mesmo com a montagem somente leitura. |
| Diretórios sob `~/…` sem leitura ou travessia | 49 | A sessão não consegue enumerar os descendentes pela varredura. Um caminho já conhecido ainda depende das permissões de travessia. |
| Nomes de sockets UNIX abstratos | 0 | Usar nomes no namespace de rede compartilhado quando houver sockets e a política do serviço permitir. Uma máscara de caminhos não cobre essa categoria. |
| Registros visíveis em `/proc/keys` | 0 | Consultar metadados da visão autorizada pelo kernel. |
| Keyrings de sessão visíveis (`_ses`) | 0 | Operações sobre um keyring dependem da associação à sessão e das permissões. |
| Keyrings de sessão do UID visíveis (`_uid_ses`) | 0 | Mesma limitação de visibilidade por permissão. |
| Referência efetiva ao keyring de sessão resolvida | 1 | A sessão consegue resolver essa referência via kernel. Operações sobre o keyring e suas chaves dependem de permissões próprias. |
| Variáveis com endereço detectado | 0 | Quando presentes, podem indicar endpoints ou proxies a clientes que as leem. |

A varredura terminou com saída 0 na árvore percorrível. O `find` contou
e podou os 49 diretórios sem leitura ou travessia antes de descer.
A contagem de sockets inclui entradas que podem ter ficado sem serviço ativo.
A sonda não segue links simbólicos. A busca no ambiente é heurística
e cobre os formatos expressos abaixo.

A consulta a `/proc/keys` retornou zero registros. Em separado,
`keyctl_get_keyring_ID(KEY_SPEC_SESSION_KEYRING, 0)` resolveu a referência
de sessão do processo da sonda. O resultado mede a referência efetiva,
que pode corresponder ao keyring de sessão do UID conforme as regras de
fallback do kernel. A consulta usa o parâmetro de criação desativado e
registra apenas o êxito ou o nome do erro. Os contratos estão nas páginas
locais `keyctl(2)`, `session-keyring(7)` e `user-session-keyring(7)`.

| Protocolo | Entradas em loopback | Entradas em endereço curinga |
|---|---:|---:|
| TCP IPv4 | 7 | 0 |
| TCP IPv6 | 0 | 25 |
| UDP IPv4 | 2 | 0 |
| UDP IPv6 | 1 | 0 |
| **Total** | **10** | **25** |

São entradas por protocolo, família e vínculo, com possíveis repetições
do número de porta. TCP conta `LISTEN`. UDP conta sockets vinculados
sem par remoto. A coluna curinga é separada porque esses vínculos
também podem aceitar tráfego local, sujeito à configuração do socket e
à política de rede. Como a montagem compartilha o namespace de rede,
a sessão pode tentar abrir conexões locais e externas. A coleta não
testou autorização, resposta de serviços nem saída para a internet.

## Reprodução

A partir da raiz do código medido (`c3829e5`), execute o bloco com Bash.
A busca usa apenas caminhos relativos a `~` e os agrega antes da saída.
As tabelas de rede são lidas diretamente do procfs, com a representação
de endereços da arquitetura medida (little-endian). O ambiente é filtrado
dentro da sonda e só os nomes das variáveis candidatas saem do filtro.
A consulta ao keyring usa Python 3 e `libkeyutils.so.1`.

```bash
set -euo pipefail
export LC_ALL=C
repo=$(mktemp -d /tmp/ipc-inventario.XXXXXXXX)
trap 'rm -rf -- "$repo"' EXIT
git -C "$repo" init -q
source ./lib/isolate.sh
isolate_args impl "$repo"
bwrap "${ISOLATE_ARGS[@]}" --chdir "$repo" -- bash -s <<'SONDA'
set -euo pipefail
cd -P -- "$HOME"
find . \( -type d \( ! -readable -o ! -executable \) -printf 'd\0' -prune \) \
  -o \( -type s -printf 's%P\0' \) 2>/dev/null |
  awk -v RS='\0' '
    /^s/ { sockets++ }
    /^d/ { inacessiveis++ }
    END { printf "sockets_home=%d diretorios_inacessiveis=%d\n", sockets, inacessiveis }'
printf 'busca_home=concluida\n'
awk '$8 ~ /^@/ {
       for (i=1; i<=7; i++) sub(/^[^[:space:]]+[[:space:]]+/, "")
       nomes[$0]=1
     }
     END { printf "nomes_abstratos=%d\n", length(nomes) }' /proc/net/unix
for tabela in tcp tcp6 udp udp6; do
  printf '%s ' "$tabela"
  awk -v tabela="$tabela" '
    NR == 1 { next }
    tabela ~ /^tcp/ && $4 != "0A" { next }
    tabela ~ /^udp/ && ($4 != "07" || $3 !~ /:0000$/) { next }
    {
      split($2, local_addr, ":")
      ip = local_addr[1]
      if (local_addr[2] == "0000") next
      if (ip ~ /^0+$/) wildcard++
      else if (ip ~ /^[0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F][0-9A-F]7F$/ ||
               ip == "00000000000000000000000001000000" ||
               (length(ip) == 32 && ip ~ /^0000000000000000FFFF0000.*7F$/))
        loopback++
    }
    END { printf "loopback=%d wildcard=%d\n", loopback, wildcard }' "/proc/net/$tabela"
done
if [[ -r /proc/keys ]]; then
  awk '$8 == "keyring" && $9 ~ /^_ses([.:]|$)/ { sessao++ }
       $8 == "keyring" && $9 ~ /^_uid_ses([.:]|$)/ { uid_sessao++ }
       END { printf "registros_visiveis=%d sessao=%d uid_sessao=%d\n",
                    NR, sessao, uid_sessao }' /proc/keys
else
  printf 'proc_keys=indisponível\n'
fi
python3 - <<'PYKEY'
import ctypes
import errno

lib = ctypes.CDLL("libkeyutils.so.1", use_errno=True)
consulta = lib.keyctl_get_keyring_ID
consulta.argtypes = (ctypes.c_int32, ctypes.c_int)
consulta.restype = ctypes.c_int32
if consulta(-3, 0) >= 0:
    print("keyring_sessao_resolvido=1")
else:
    print("keyring_sessao_errno=" + errno.errorcode.get(ctypes.get_errno(), "DESCONHECIDO"))
PYKEY
env -0 | while IFS= read -r -d '' entrada; do
  nome=${entrada%%=*}
  valor=${entrada#*=}
  [[ $nome =~ ^[A-Za-z_][A-Za-z_0-9]*$ ]] || continue
  if [[ $valor =~ (^|[[:space:],\;])(https?|socks[45]h?|ssh|tcp|udp|unix|npipe|ws|wss):// ||
        $valor =~ (^|[[:space:],\;])(unix|tcp|nonce-tcp): ||
        $valor =~ ^(:[0-9]+(\.[0-9]+)?|[^[:space:]/]+:[0-9]+)$ ||
        $valor == /*.sock || $valor == /*.socket || -S $valor ]]; then
    printf '%s\n' "$nome"
  fi
done | sort -u
SONDA
```

## Opções para a decisão de fronteira

| Opção | Cobertura e custo | Efeito esperado em Codex e AGY |
|---|---|---|
| Manter rede compartilhada, reduzir o acesso local | Mascarar sockets em `~`, reduzir o ambiente herdado e iniciar com keyring de sessão separado. Exige manter as exceções de estado e verificar renovação de credenciais. Sockets abstratos e loopback do host seguem no mesmo namespace. | Preserva rede e montagens de estado. Revalidar login e renovação se dependem de IPC local. |
| Namespace de rede dedicado com encaminhamento controlado | Separa loopback e sockets abstratos do host. Combinar com máscara de sockets de arquivo e keyring de sessão separado. O encaminhamento exige configurar DNS, destinos e manutenção do caminho de saída. | Montar o estado declarado em `~` e permitir API e autenticação. Revalidar login, renovação e mudanças nos destinos dos providers. |
| Separar a sessão do agente e a execução de comandos | Manter o provider com rede e estado e executar comandos em um sandbox sem rede, com ambiente mínimo e sem acesso ao estado do provider. Exige integração com os dois adapters e uma interface restrita entre os processos. | Login e API ficam com os providers. Comandos que baixam dependências ou consultam serviços perdem acesso direto e precisam de preparação ou de um canal controlado. |

Codex e AGY dependem de rede e do estado em `~`. As opções acima
preservam essas dependências por mecanismos diferentes. A escolha cabe
ao humano.
