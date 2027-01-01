# SPDX-License-Identifier: Apache-2.0
"""Builds the frameworks of this repository on Linux without a Mac, over the base that Libsystem builds:

    build.py fetch      the base's repository and the sources GalapagOS pins, with this repository's patches
    build.py build      also the base, ICU, zlib, libxml2 and the frameworks
    build.py check      also what is checked of the files, and the tests that call them (tests/)

What Libsystem's build.py needs is needed here. Each processor has a folder of its own, <work>/x86_64 and
<work>/arm64, with the base and the frameworks together in root/ and the headers in sdk/. What failed is in
out/summary.txt. The licences that go wherever the files go are in <work>/licences.

FOUNDATION_WORK        the folder for everything that is fetched and built, by default .scratch/work
FOUNDATION_PROCESSORS  the processors to build for, by default all: "x86_64 arm64"
FOUNDATION_LIBSYSTEM   a checkout of Libsystem that has been built, to be used as it stands. By default the
                       commit in `revision` is fetched and built
FOUNDATION_GALAPAGOS   a checkout of GalapagOS to take the sources of, by default the commit in `revision`
"""

import hashlib
import os
import pathlib
import shutil
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent
STAGES = ("fetch", "build", "check")
SOURCES = "swift-corelibs-foundation swift-foundation-icu CF zlib libxml2".split()


def settings():
    return dict(line.split("=", 1) for line in (HERE / "revision").read_text(encoding="utf-8").splitlines()
                if line and not line.startswith("#"))


def checkout(name, into):
    """A repository of this project: the folder that was named, or the commit in `revision`."""
    if own := os.environ.get(f"FOUNDATION_{name.upper()}"):
        return pathlib.Path(own).resolve()
    wanted = settings()

    def git(*arguments, check=True):
        return subprocess.run(["git", "-C", str(into), *arguments], check=check, text=True,
                              stdout=subprocess.PIPE).stdout.strip()

    if not (into / ".git").is_dir():
        into.mkdir(parents=True, exist_ok=True)
        git("init", "-q")
    revision = wanted[f"{name}_revision"]
    if git("rev-parse", "-q", "--verify", "HEAD", check=False) != revision:
        git("fetch", "-q", "--depth", "1", wanted[f"{name}_url"], revision)
        git("checkout", "-q", "-f", "--detach", revision)
    return into


def fetch(work, galapagos):
    """GalapagOS's own script gets the sources and applies the patches, and does so again only when a pin or
    a patch changed."""
    patches = sorted((HERE / "patches").glob("*/*.patch"))
    state = hashlib.sha256("\n".join(SOURCES).encode())
    for path in (galapagos / "systems/versions.toml", galapagos / "scripts/sources.py", *patches):
        state.update(path.read_bytes())
    mark = work / "fetched"
    if mark.exists() and mark.read_text() == state.hexdigest():
        return
    mark.unlink(missing_ok=True)
    shutil.rmtree(work / "src", ignore_errors=True)
    script = [sys.executable, str(galapagos / "scripts/sources.py")]
    kept = ["--sources", str(work / "sources")]
    subprocess.run([*script, "fetch", *SOURCES, *kept], check=True)
    subprocess.run([*script, "prepare", *SOURCES, *kept, "--into", str(work / "src"),
                    "--patches", str(HERE / "patches")], check=True)
    mark.write_text(state.hexdigest())


def base(work, libsystem, processors):
    """The folder in which Libsystem has built the base."""
    if os.environ.get("FOUNDATION_LIBSYSTEM"):
        return pathlib.Path(os.environ.get("LIBSYSTEM_WORK") or libsystem / ".scratch/work").resolve()
    built = work / "base"
    mark = built / "built"
    state = f"{settings()['libsystem_revision']} {' '.join(processors)}"
    if not mark.exists() or mark.read_text() != state:
        mark.unlink(missing_ok=True)
        subprocess.run([sys.executable, str(libsystem / "build.py"), "build"], check=True, env={
            **os.environ, "LIBSYSTEM_WORK": str(built), "LIBSYSTEM_PROCESSORS": " ".join(processors)})
        mark.write_text(state)
    return built


def main():
    stage = sys.argv[1] if len(sys.argv) == 2 else ""
    if stage not in STAGES:
        print(__doc__, file=sys.stderr)
        return 2
    work = pathlib.Path(os.environ.get("FOUNDATION_WORK") or HERE / ".scratch/work").resolve()
    work.mkdir(parents=True, exist_ok=True)
    galapagos = checkout("galapagos", work / "GalapagOS")
    libsystem = checkout("libsystem", work / "Libsystem")
    fetch(work, galapagos)
    # Libsystem's tools compile, link, read Mach-O files and write licences here as they do there.
    sys.path[:0] = [str(HERE / "tools"), str(libsystem / "tools"), str(libsystem)]
    import frameworks
    from processors import PROCESSORS
    wanted = (os.environ.get("FOUNDATION_PROCESSORS") or " ".join(PROCESSORS)).split()
    if unknown := [name for name in wanted if name not in PROCESSORS]:
        print("not a processor this is built for:", *unknown, file=sys.stderr)
        return 2
    if stage == "fetch":
        return 0
    built = base(work, libsystem, wanted)
    good = [frameworks.build(HERE, PROCESSORS[name], work, built, galapagos, stage == "check") for name in wanted]
    wrong = frameworks.licences(HERE, work, galapagos)
    if stage == "check":
        for test in sorted((HERE / "tests").glob("*_test.py")):
            done = subprocess.run([sys.executable, str(test)], env={
                **os.environ, "LIBSYSTEM_WORK": str(work), "LIBSYSTEM_BASE": str(built),
                "FOUNDATION_BENCH": str(libsystem / "tests/built")})
            if done.returncode:
                wrong.append(f"{test.name} failed")
    print("\n".join(wrong) or "the licences and the tests are as they should be")
    return 0 if all(good) and not wrong else 1


if __name__ == "__main__":
    sys.exit(main())
