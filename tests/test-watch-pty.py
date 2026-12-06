#!/usr/bin/env python3
"""Exercita teclado, resize e cleanup do painel num terminal Linux real."""
import errno
import fcntl
import os
import pty
import re
import select
import signal
import struct
import sys
import termios
import time
from pathlib import Path

AWAIT_TIMEOUT_SECONDS = 60

watch = sys.argv[1]
repo = Path(sys.argv[2])
pause = repo / '.loop-enginner/state/pause.request'


def run(close_signal=False):
    pid, fd = pty.fork()
    if pid == 0:
        env = dict(os.environ, TERM='xterm-256color')
        env.pop('LOOP_ENGINNER_LIB_ONLY', None)
        env.pop('LOOP_ENGINNER_WATCH_COLS', None)
        env.pop('LOOP_ENGINNER_WATCH_LINES', None)
        os.execve('/bin/bash', ['bash', watch, '--interval', '0.1', str(repo)], env)
    output = bytearray()
    original = termios.tcgetattr(fd)

    def pump(duration=0.2, stop_when=None):
        until = time.monotonic() + duration
        while time.monotonic() < until:
            if stop_when is not None and stop_when():
                return
            ready, _, _ = select.select([fd], [], [], min(0.05, max(0, until-time.monotonic())))
            if ready:
                try:
                    data = os.read(fd, 65536)
                except OSError as exc:
                    if exc.errno == errno.EIO:
                        return
                    raise
                if not data:
                    return
                output.extend(data)

    def await_condition(condition, description):
        pump(AWAIT_TIMEOUT_SECONDS, stop_when=condition)
        if not condition():
            raise AssertionError(f'{description} (limite de {AWAIT_TIMEOUT_SECONDS} s)')

    try:
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 40, 120, 0, 0))
        await_condition(lambda: b'\x1b[H' in output, 'painel nao renderizou no PTY')
        os.write(fd, b'p')
        await_condition(pause.exists, 'tecla p nao criou pedido de pausa')
        os.write(fd, b'p')
        await_condition(lambda: not pause.exists(), 'tecla p nao cancelou pausa')
        before = len(output)
        fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 24, 80, 0, 0))
        os.kill(pid, signal.SIGWINCH)
        os.write(fd, b'jkgGf')
        await_condition(lambda: b'\x1b[2J' in output[before:], 'resize nao redesenhou tela')
        pump(0.4)
        resized = bytes(output[before:]).decode('utf-8', errors='replace')
        # Um frame antigo pode estar em voo; o clear marca a aplicacao do resize.
        resized = resized.rsplit('\x1b[2J', 1)[1]
        frames = re.findall(r'\x1b\[H(.*?)\x1b\[J', resized, re.S)
        assert frames, 'nenhum frame completo apos resize'
        counts = [len(frame.splitlines()) for frame in frames]
        assert all(count <= 23 for count in counts), f'frames apos resize: {counts}'
        if close_signal:
            os.kill(pid, signal.SIGTERM)
        else:
            os.write(fd, b'q')
        end = time.monotonic() + 5
        status = None
        while time.monotonic() < end:
            pump()
            result, code = os.waitpid(pid, os.WNOHANG)
            if result:
                status = os.waitstatus_to_exitcode(code)
                break
        assert status == (143 if close_signal else 0), f'saida inesperada: {status}'
        assert b'\x1b[?1049l' in output, 'tela alternativa nao foi restaurada'
        assert b'\x1b[?25h' in output, 'cursor nao foi restaurado'
        current = termios.tcgetattr(fd)
        mask = termios.ECHO | termios.ICANON
        assert original[3] & mask == current[3] & mask, 'modo do teclado nao foi restaurado'
    finally:
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        try:
            os.waitpid(pid, 0)
        except ChildProcessError:
            pass
        os.close(fd)


run()
run(close_signal=True)
print('ok: PTY real com pausa/cancelamento, teclas, resize, saida e SIGTERM')
