#!/usr/bin/env python3
"""Exercise the actual typed reservation, codec and Linux CAS across processes."""
import selectors
import subprocess
import sys
import tempfile
from pathlib import Path


def check(actual, expected):
    if actual != expected:
        raise RuntimeError(f"expected {expected!r}, got {actual!r}")


def line(proc):
    with selectors.DefaultSelector() as selector:
        selector.register(proc.stdout, selectors.EVENT_READ)
        if not selector.select(timeout=10):
            raise RuntimeError("worker did not produce expected line")
        result = proc.stdout.readline()
        if not result:
            raise RuntimeError("unexpected worker EOF")
        return result.rstrip("\n")


def release(proc):
    proc.stdin.write("go\n")
    proc.stdin.flush()


def terminate(proc):
    if proc.poll() is None:
        proc.kill()
    proc.wait(timeout=10)
    for pipe in (proc.stdin, proc.stdout):
        if pipe is not None:
            pipe.close()


def run_case(binary, root):
    def command(mode, id_="-", units="-"):
        return [binary, mode, root, id_, units]

    def read():
        return subprocess.check_output(command("typed-read"), text=True, timeout=10).rstrip("\n")

    workers = []

    def start(mode, id_, units):
        proc = subprocess.Popen(command(mode, id_, units), text=True, bufsize=1,
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        workers.append(proc)
        return proc

    try:
        check(subprocess.check_output(command("typed-seed"), text=True, timeout=10).strip(), "seeded\t1")
        check(read(), "1\t1\t4\t000100")

        # Abrupt termination before any CAS must not create a reservation.
        before = start("typed-race", "000101", "3")
        check(line(before), "ready\t1")
        before.kill()
        check(before.wait(timeout=10), -9)
        check(read(), "1\t1\t4\t000100")

        ids = ["000102", "000103"]
        racers = [start("typed-race", id_, "3") for id_ in ids]
        for proc in racers:
            check(line(proc), "ready\t1")
        for proc in racers:
            release(proc)
        outcomes = [line(proc) for proc in racers]
        check(sorted(outcomes), sorted(["committed\t2", "conflict\t2"]))
        for proc in racers:
            check(proc.wait(timeout=10), 0)
        winner = ids[outcomes.index("committed\t2")]
        loser = ids[outcomes.index("conflict\t2")]
        check(read(), f"2\t4\t1\t000100,{winner}")

        # The loser re-reads in a fresh process; remaining quota is insufficient.
        retry = start("typed-race", loser, "3")
        check(line(retry), "ready\t2")
        release(retry)
        check(line(retry), "invalid\t2")
        check(retry.wait(timeout=10), 0)
        check(read(), f"2\t4\t1\t000100,{winner}")

        # A committed final unit must survive forced termination after success.
        after = start("typed-crash-after", "000104", "1")
        check(line(after), "ready\t2")
        release(after)
        check(line(after), "committed\t3")
        after.kill()
        check(after.wait(timeout=10), -9)
        check(read(), f"3\t5\t0\t000100,{winner},000104")
    finally:
        for proc in workers:
            terminate(proc)


if __name__ == "__main__":
    executable = str(Path(sys.argv[1]).resolve(strict=True))
    with tempfile.TemporaryDirectory(prefix="neko-typed-restart-") as directory:
        run_case(executable, directory)
    print("Typed CAS race, quota retry and pre/post-commit process restart passed")
