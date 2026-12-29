#!/usr/bin/env bash
# Painel aberto com o run terminado: segura o ultimo quadro, sem escrever nada,
# ate mudar um arquivo de estado, chegar uma tecla ou a janela mudar de tamanho.
# Com o run em curso (ou status desconhecido ou ausente), redesenha a cada
# intervalo. Roda o painel num pseudoterminal real, com run.tsv de fixture.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# shellcheck source=tests/lib.sh
. "$ROOT/tests/lib.sh"
# shellcheck source=tests/hermetic.sh
. "$ROOT/tests/hermetic.sh"
hermetic_reset
export LC_ALL=C.UTF-8

command -v python3 >/dev/null 2>&1 || fail 'python3 ausente: o teste precisa de um pseudoterminal'

cat > "$TMP/idle.py" <<'PY'
import errno, fcntl, os, pty, re, select, signal, struct, sys, termios, time
from pathlib import Path

LIMIT = 60          # espera por condicao
QUIET = 4           # segundos sem nenhum byte, com --interval 1
FRAME = re.compile(rb'\x1b\[H(.*?)\x1b\[J', re.S)

watch, repo = sys.argv[1], Path(sys.argv[2])
state = repo / '.loop-enginner/state'
state.mkdir(parents=True)


def write_run(status):
    rows = ['META\tproject\tdemo', 'META\tengine\tcodex',
            'META\tstarted\t1700000000', 'META\tended\t1700000001']
    if status is not None:
        rows.append(f'META\tstatus\t{status}')
    rows.append('PHASE\t1\tdone\t1\tpass pass pass pass\tEntrega')
    rows += [f'TASK\t1\t{i}\tdone\ttarefa {i}' for i in range(1, 41)]
    new = state / 'run.tsv.new'
    new.write_text('\n'.join(rows) + '\n')
    new.replace(state / 'run.tsv')


class Panel:
    def __init__(self):
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            env = dict(os.environ, TERM='xterm-256color')
            env.pop('LOOP_ENGINNER_WATCH_COLS', None)
            env.pop('LOOP_ENGINNER_WATCH_LINES', None)
            os.execve('/bin/bash',
                      ['bash', watch, '--interval', '1', str(repo)], env)
        self.output = bytearray()
        self.resize(30, 120)

    def resize(self, lines, cols):
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ,
                    struct.pack('HHHH', lines, cols, 0, 0))

    def pump(self, duration, stop=None):
        until = time.monotonic() + duration
        while time.monotonic() < until and not (stop and stop()):
            ready, _, _ = select.select([self.fd], [], [], 0.05)
            if not ready:
                continue
            try:
                data = os.read(self.fd, 65536)
            except OSError as exc:
                if exc.errno == errno.EIO:
                    return
                raise
            if not data:
                return
            self.output.extend(data)

    def frames(self, since=0):
        return FRAME.findall(bytes(self.output[since:]))

    def await_frame(self, since, what, check=lambda out: True):
        def ready():
            return bool(self.frames(since)) and check(bytes(self.output[since:]))
        self.pump(LIMIT, ready)
        assert ready(), f'{what} (limite de {LIMIT} s)'

    def mark(self):
        """Descarta o que ainda estiver em voo e devolve a posicao atual."""
        self.pump(0.3)
        return len(self.output)

    def assert_quiet(self, what, seconds=QUIET):
        since = self.mark()
        self.pump(seconds)
        extra = bytes(self.output[since:])
        assert not extra, f'{what}: {len(extra)} bytes com o painel parado: {extra[:80]!r}'

    def quit(self):
        os.write(self.fd, b'q')
        end = time.monotonic() + LIMIT
        while time.monotonic() < end:
            self.pump(0.1)
            done, code = os.waitpid(self.pid, os.WNOHANG)
            if done:
                self.pid = None
                return os.waitstatus_to_exitcode(code)
        raise AssertionError('q nao encerrou o painel')

    def close(self):
        if self.pid is not None:
            os.kill(self.pid, signal.SIGKILL)
            os.waitpid(self.pid, 0)
        os.close(self.fd)


def opened(status):
    write_run(status)
    panel = Panel()
    panel.await_frame(0, f'sem primeiro quadro com status {status}')
    return panel


# (a) terminado e nada mudando: nenhum byte depois do ultimo quadro
for status, seconds in (('finished', QUIET), ('failed', 2.5), ('paused', 2.5)):
    panel = opened(status)
    try:
        panel.assert_quiet(f'status {status}', seconds)
        assert panel.quit() == 0, 'q saiu com codigo diferente de 0'
    finally:
        panel.close()
print('ok: (a) finished, failed e paused seguram o ultimo quadro')

# (b) em curso, status desconhecido ou ausente: quadros a cada intervalo
for status in ('running', 'outro', None):
    panel = opened(status)
    try:
        since = panel.mark()
        panel.pump(QUIET)
        count = len(panel.frames(since))
        assert count >= 2, f'status {status}: {count} quadros em {QUIET} s'
    finally:
        panel.close()
print('ok: (b) running, outro e ausente seguem redesenhando')

panel = opened('finished')
try:
    # (d) rolagem, p e redimensionamento com o run terminado
    panel.assert_quiet('antes da rolagem', 1.5)
    since = len(panel.output)
    os.write(panel.fd, b'j')
    panel.await_frame(since, 'rolagem nao redesenhou',
                      lambda out: 'rolagem manual'.encode() in out)
    panel.assert_quiet('depois da rolagem', 1.5)

    pause = state / 'pause.request'
    for expected in (True, False):
        since = len(panel.output)
        os.write(panel.fd, b'p')
        panel.await_frame(since, 'p nao redesenhou')
        assert pause.exists() is expected, f'p: pause.request deveria existir={expected}'
    panel.assert_quiet('depois do p', 1.5)

    since = len(panel.output)
    panel.resize(24, 90)
    os.kill(panel.pid, signal.SIGWINCH)
    panel.await_frame(since, 'redimensionamento nao redesenhou',
                      lambda out: b'\x1b[2J' in out)
    panel.assert_quiet('depois do redimensionamento', 1.5)
    print('ok: (d) rolagem, p e redimensionamento redesenham')

    # cada arquivo de estado, ao surgir, mudar e sumir, provoca um quadro
    for name in ('live.tsv', 'recovery.tsv', 'history.tsv', 'pause.request'):
        path = state / name
        for action in ('surgir', 'mudar', 'sumir'):
            since = panel.mark()
            if action == 'surgir':
                path.write_text('x\n')
            elif action == 'mudar':
                path.write_text('xy\n')
            else:
                path.unlink()
            panel.await_frame(since, f'{name} ao {action} nao redesenhou')
    panel.assert_quiet('depois dos arquivos de estado', 1.5)
    print('ok: arquivos de estado redesenham o painel terminado')

    # (c) um run novo aparece em ate dois intervalos (folga de 3 s para carga)
    since = panel.mark()
    start = time.monotonic()
    write_run('running')
    panel.await_frame(since, 'run novo nao redesenhou',
                      lambda out: 'EM EXECU'.encode() in out.upper())
    elapsed = time.monotonic() - start
    assert elapsed <= 2 + 3, f'run novo demorou {elapsed:.1f} s'
    since = panel.mark()
    panel.pump(QUIET)
    assert len(panel.frames(since)) >= 2, 'run novo nao voltou a redesenhar a cada intervalo'
    print('ok: (c) run novo volta a redesenhar a cada intervalo')

    # (e) q encerra com saida 0, tambem com o run terminado
    write_run('finished')
    panel.pump(2.5)
    panel.assert_quiet('terminado de novo', 1.5)
    assert panel.quit() == 0, 'q saiu com codigo diferente de 0'
    print('ok: (e) q encerra com saida 0')
finally:
    panel.close()
PY

python3 -I "$TMP/idle.py" "$ROOT/lib/loop-watch.sh" "$TMP/repo"
