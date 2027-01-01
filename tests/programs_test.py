# SPDX-License-Identifier: Apache-2.0
"""Runs each program of programs/ with the frameworks that were built, for each processor. The bench, which is
no way to run a program, is Libsystem's (tests/built/bench.py there). build.py says where it is."""

import concurrent.futures
import os
import pathlib
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, os.environ["FOUNDATION_BENCH"])

import bench  # noqa: E402

# The tests that have services of the system in them.
for name in ("settings_service.c", "log_objects.m", "distributed.m"):
    bench.SERVICES[name] = bench.NOTIFYD


def run(processor, source):
    with tempfile.TemporaryDirectory() as folder:
        uses = "Foundation" if "<Foundation/" in source.read_text() else "CoreFoundation"
        library = bench.compiled(processor, source, folder, "-fconstant-cfstrings", "-framework", uses, "-lxml2", "-lz",
                                 "-I", str(HERE.parent / "corefoundation"))
        return bench.Bench(processor, library, folder).run()


class Programs(unittest.TestCase):
    def test_o_fr10_the_functions_answer_as_they_should_on_each_processor(self):
        self.assertTrue(bench.BUILT, "nothing was built")
        jobs = [(processor, source) for processor in bench.BUILT for source in sorted((HERE / "programs").iterdir())]
        with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
            for (processor, source), (ended, said) in zip(jobs, pool.map(lambda job: run(*job), jobs)):
                with self.subTest(f"{source.name} on {processor}"):
                    self.assertEqual((ended, said), (0, ""), said)


if __name__ == "__main__":
    unittest.main()
