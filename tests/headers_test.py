# SPDX-License-Identifier: Apache-2.0
"""Foundation's headers: that a program can read them each way programs do, and that every message they name has
a method. A program in Libsystem's bench asks the built classes for each of them."""

import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, os.environ["FOUNDATION_BENCH"])

import bench  # noqa: E402


def clang(processor, *arguments, text="#import <Foundation/Foundation.h>\n"):
    own = bench.PROCESSORS[processor]
    llvm = subprocess.run(["clang-20", "-print-prog-name=clang"], check=True, text=True,
                          stdout=subprocess.PIPE).stdout.strip()
    return subprocess.run([
        llvm, f"--target={processor}-apple-macos26.5", *own.flags, "-isysroot", bench.WORK / processor / "sdk",
        "-fblocks", "-Wall", "-Werror", "-fsyntax-only", *arguments, "-"], input=text, text=True,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE)


def named(processor):
    """The messages of the headers: a class, the message, and whether it is the class that is asked."""
    done = clang(processor, "-x", "objective-c", "-Xclang", "-ast-dump=json")
    found, place = set(), ""

    def files(node):
        # A place is only said where it differs from that of the node before.
        nonlocal place
        for part in (node.get("loc", {}), *node.get("range", {}).values()):
            for where in (part, part.get("spellingLoc", {}), part.get("expansionLoc", {})):
                place = where.get("file", place)

    def walk(node, owner):
        files(node)
        kind = node.get("kind")
        if kind == "ObjCInterfaceDecl":
            owner = node["name"]
        elif kind == "ObjCCategoryDecl":
            owner = node["interface"]["name"]
        elif kind == "ObjCProtocolDecl":
            owner = None
        elif kind == "ObjCMethodDecl" and owner and "Foundation.framework" in place:
            found.add((owner, node["name"], not node["instance"]))
        for one in node.get("inner", ()):
            walk(one, owner)
    walk(json.loads(done.stdout), None)
    return sorted(found)


class Headers(unittest.TestCase):
    def test_o_fr10_a_program_reads_the_headers_each_way_programs_do(self):
        for processor in bench.BUILT:
            with tempfile.TemporaryDirectory() as cache:
                for way in (("-x", "objective-c", "-fobjc-arc"), ("-x", "objective-c"),
                            ("-x", "objective-c++", "-stdlib++-isystem",
                             bench.WORK / processor / "sdk/usr/include/c++/v1", "-fobjc-arc"),
                            ("-x", "objective-c", "-fobjc-arc", "-fmodules", f"-fmodules-cache-path={cache}")):
                    with self.subTest(f"{' '.join(map(str, way))} on {processor}"):
                        done = clang(processor, *way)
                        self.assertEqual(done.returncode, 0, done.stderr[:2000])

    def test_o_fr10_every_message_the_headers_name_has_a_method(self):
        for processor in bench.BUILT:
            messages = named(processor)
            self.assertGreater(len(messages), 500)
            asked = "\n".join(f'\t{{"{owner}", "{name}", {int(whole)}}},' for owner, name, whole in messages)
            with tempfile.TemporaryDirectory() as folder, self.subTest(processor):
                source = pathlib.Path(folder) / "asks.m"
                source.write_text(re.sub("@ASKED@", lambda _: asked, """\
#import <Foundation/Foundation.h>
#include <bench.h>
#include <objc/runtime.h>
static const struct { const char *class, *name; int whole; } asked[] = {
@ASKED@
};
int bench_main(void)
{
	for (unsigned index = 0; index < sizeof(asked) / sizeof(asked[0]); index++) {
		Class class = objc_getClass(asked[index].class);
		SEL message = sel_registerName(asked[index].name);
		if (asked[index].whole ? class_getClassMethod(class, message) : class_getInstanceMethod(class, message)) continue;
		printf("%c[%s %s]\\n", asked[index].whole ? '+' : '-', asked[index].class, asked[index].name);
		bench_wrong++;
	}
	return bench_wrong;
}
"""))
                library = bench.compiled(processor, source, folder, "-framework", "Foundation")
                self.assertEqual(bench.Bench(processor, library, folder).run(), (0, ""))


if __name__ == "__main__":
    unittest.main()
