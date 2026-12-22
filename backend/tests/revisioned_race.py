#!/usr/bin/env python3
"""Exercise the actual D storage adapter in independent Linux processes."""
import selectors
import subprocess
import sys
import tempfile
from pathlib import Path


def ready(proc, revision):
    with selectors.DefaultSelector() as selector:
        selector.register(proc.stdout, selectors.EVENT_READ)
        if not selector.select(timeout=10):
            raise RuntimeError("worker did not reach revision barrier")
        actual = proc.stdout.readline().rstrip("\n")
        if actual != f"ready\t{revision}":
            raise RuntimeError(f"unexpected worker barrier: {actual!r}")


def race(binary, root, key, revision):
    workers = []
    labels = [f"writer-{revision}-a", f"writer-{revision}-b"]
    try:
        for label in labels:
            workers.append(subprocess.Popen(
                [binary, "race", root, key, label],
                stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                text=True, bufsize=1,
            ))
        for proc in workers:
            ready(proc, revision)
        for proc in workers:
            proc.stdin.write("go\n")
            proc.stdin.flush()
        outcomes = []
        for proc in workers:
            output, _ = proc.communicate(timeout=10)
            if proc.returncode != 0:
                raise RuntimeError(f"worker failed: {proc.returncode}")
            outcomes.append(output.strip())
        expected = [f"committed\t{revision + 1}", f"conflict\t{revision + 1}"]
        if sorted(outcomes) != sorted(expected):
            raise RuntimeError(f"CAS race did not have exactly one winner: {outcomes!r}")
        winner = labels[outcomes.index(expected[0])]
        # A third, fresh process checks the exact committed data after both exit.
        observed = subprocess.check_output(
            [binary, "read", root, key, "-"], text=True, timeout=10,
        ).rstrip("\n")
        if observed != f"{revision + 1}\t{winner}":
            raise RuntimeError(f"unexpected persisted snapshot: {observed!r}")
    finally:
        for proc in workers:
            if proc.poll() is None:
                proc.kill()
            proc.wait()
            for pipe in (proc.stdin, proc.stdout):
                if pipe is not None:
                    pipe.close()


def main():
    binary = str(Path(sys.argv[1]).resolve(strict=True))
    with tempfile.TemporaryDirectory(prefix="neko-cas-race-") as root:
        # Revision zero exercises concurrent creation; later rounds update
        # the same key and also prove that losers never reset its revision.
        for revision in range(8):
            race(binary, root, "test/tenant:plan", revision)
    print("8 independent-process CAS races passed")


if __name__ == "__main__":
    main()
