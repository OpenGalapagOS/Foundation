# SPDX-License-Identifier: Apache-2.0
"""What the frameworks and the libraries under them are made from. The tools that compile, link and check are
Libsystem's (its tools/)."""

import os
import pathlib
import plistlib
import re
import shutil
import subprocess
import tomllib
import traceback

import check
import licences as texts
import macho
from builder import Builder, Unit

ICU = "/usr/lib/libicucore.A.dylib"
ZLIB = "/usr/lib/libz.1.dylib"
XML = "/usr/lib/libxml2.2.dylib"
FRAMEWORKS = "/System/Library/Frameworks"
# The letter in the path that apps are bound to, where it is not A.
VERSIONS = {"Foundation": "C"}
# The headers a program gets with <CoreFoundation/CoreFoundation.h>. The others are for the system's own
# parts, as on macOS.
PUBLIC = """CoreFoundation CFBase CFAvailability CFTargetConditionals CFArray CFBag CFBinaryHeap CFBitVector
    CFByteOrder CFCalendar CFCharacterSet CFData CFDate CFDateFormatter CFDictionary CFError CFLocale CFNumber
    CFNumberFormatter CFPreferences CFPropertyList CFSet CFString CFStringEncodingExt CFTimeZone CFTree CFURL
    CFURLAccess CFUUID CFUtilities CFBundle CFMessagePort CFPlugIn CFPlugInCOM CFRunLoop CFStream CFSocket
    CFMachPort CFAttributedString CFNotificationCenter CFUserNotification
    CFCGTypes""".split()
# Those of ICU's own Package.swift, for macOS.
ICU_FLAGS = """-Os -std=c++17 -fvisibility=hidden -DU_ATTRIBUTE_DEPRECATED= -DU_SHOW_CPLUSPLUS_API=1
    -DU_SHOW_INTERNAL_API=1 -DU_TIMEZONE=timezone -DU_TIMEZONE_PACKAGE="icutz44l" -DSTD_INSPIRED
    -DU_HAVE_STRTOD_L=1 -DU_HAVE_XLOCALE_H=1 -DU_HAVE_STRING_VIEW=1 -DU_DISABLE_RENAMING=1
    -DU_COMBINED_IMPLEMENTATION -DU_COMMON_IMPLEMENTATION -DU_I18N_IMPLEMENTATION -DU_IO_IMPLEMENTATION
    -DICU_DATA_DIR="/usr/share/icu/" -DUSE_PACKAGE_DATA=1 -DAPPLE_ICU_CHANGES=1 -DUCHAR_TYPE=char16_t""".split()
# Those of swift-corelibs-foundation's, without the Swift runtime under the objects.
CF_FLAGS = """-Os -std=gnu11 -fno-strict-aliasing -fblocks -fno-common -fexceptions -fconstant-cfstrings
    -fdollars-in-identifiers -DCF_BUILDING_CF=1 -DDEPLOYMENT_RUNTIME_OBJC=1 -DDEPLOYMENT_ENABLE_LIBDISPATCH=1
    -DHAVE_STRUCT_TIMESPEC -DSWIFT_CORELIBS_FOUNDATION_HAS_THREADS -DINCLUDE_OBJC=1
    -D__HAS_APPLE_ICU__=1""".split()

# Those of libxml2's own Makefile.am.
XML_UNITS = """SAX entities encoding error parserInternals parser tree hash list xmlIO xmlmemory uri valid xlink
    HTMLparser HTMLtree debugXML xpath xpointer xinclude nanohttp nanoftp DOCBparser catalog globals threads c14n
    xmlstring buf xmlregexp xmlschemas xmlschemastypes xmlunicode xmlreader relaxng dict SAX2 xmlwriter legacy
    chvalid pattern xmlsave xmlmodule schematron xzlib xmlversion""".split()


def pins(galapagos):
    data = tomllib.loads((galapagos / "systems/versions.toml").read_text(encoding="utf-8"))
    return data["target"]["macos"], {source["name"]: source for source in data["source"]}


def framework(tree, name):
    """The folders of a framework and the links into them, as they are on macOS."""
    top = pathlib.Path(f"{tree}{FRAMEWORKS}/{name}.framework")
    version = VERSIONS.get(name, "A")
    (top / "Versions" / version).mkdir(parents=True, exist_ok=True)
    links = {"Versions/Current": version}
    for part in ("Headers", "PrivateHeaders", "Modules", "Resources", name):
        links[part] = f"Versions/Current/{part}"
    for link, target in links.items():
        if not (top / link).is_symlink():
            (top / link).symlink_to(target)
    return top / "Versions" / version


def installed(name):
    return f"{FRAMEWORKS}/{name}.framework/Versions/{VERSIONS.get(name, 'A')}/{name}"


class Frameworks:
    def __init__(self, here, builder):
        self.here = here
        self.b = builder
        self.src = builder.src
        self.cf = self.src / "swift-corelibs-foundation/Sources/CoreFoundation"
        self.icu = self.src / "swift-foundation-icu/icuSources"
        self.system = [f"-Wl,-syslibroot,{builder.root}", str(builder.root / "usr/lib/libSystem.B.dylib")]

    def headers(self):
        into = framework(self.b.sdk, "CoreFoundation")
        for path in (*self.cf.glob("include/*.h"), *(self.here / "corefoundation/headers").glob("*.h")):
            if path.name == "ForSwiftFoundationOnly.h":
                continue
            folder = into / ("Headers" if path.stem in PUBLIC else "PrivateHeaders")
            folder.mkdir(exist_ok=True)
            # A header names its neighbour, which may be in the other folder.
            text = re.sub(r'#include "((?:CF|For)\w+\.h)"', r"#include <CoreFoundation/\1>",
                          path.read_text(encoding="utf-8", errors="surrogateescape"))
            (folder / path.name).write_text(text, encoding="utf-8", errors="surrogateescape")
        (into / "Modules").mkdir(exist_ok=True)
        (into / "Modules/module.modulemap").write_text(
            'framework module CoreFoundation [extern_c] [system] {\n    umbrella header "CoreFoundation.h"\n'
            "    export *\n    module * { export * }\n}\n")
        into = framework(self.b.sdk, "Foundation")
        shutil.copytree(self.here / "foundation/headers", into / "Headers", dirs_exist_ok=True)
        # The base is built with a few names in the place of these.
        shutil.rmtree(self.b.sdk / "usr/local/include/Foundation")
        (into / "Modules").mkdir(exist_ok=True)
        (into / "Modules/module.modulemap").write_text(
            'framework module Foundation [extern_c] [system] {\n    umbrella header "Foundation.h"\n'
            "    export *\n    module * { export * }\n}\n")
        # ICU is for the system's own parts, and its headers are under the name its source has for them.
        shutil.copytree(self.icu / "include/_foundation_unicode",
                        self.b.sdk / "usr/local/include/_foundation_unicode", dirs_exist_ok=True)

    def libicucore(self):
        units = [Unit(path, ["-x", "c++"] if path.suffix == ".c" else [])
                 for folder in ("common", "i18n", "io")
                 for path in sorted((self.icu / folder).rglob("*")) if path.suffix in (".c", ".cpp")]
        objects = self.b.compile("icucore", units, [
            *ICU_FLAGS, *(f"-I{self.icu / folder}" for folder in ("include", "common", "i18n", "io"))])
        self.b.dylib("icucore", objects, self.b.root, ICU, [
            "-Wl,-undefined,error", *self.system, str(self.b.root / "usr/lib/libc++.1.dylib")], "76.1")

    def libz(self):
        source = self.src / "zlib/zlib"
        for name in ("zlib.h", "zconf.h"):
            shutil.copy(source / name, self.b.sdk / "usr/include" / name)
        objects = self.b.compile("z", [Unit(path, []) for path in sorted(source.glob("*.c"))], [
            *"-Os -std=gnu11 -fno-common -DHAVE_UNISTD_H -DHAVE_STDARG_H".split()])
        self.b.dylib("z", objects, self.b.root, ZLIB, [
            "-Wl,-undefined,error", f"-Wl,-exported_symbols_list,{self.src}/zlib/libz.exp", *self.system],
            "1.2.12", "1.0")

    def libxml2(self):
        source, made = self.src / "libxml2/libxml2", self.src / "libxml2/Pregenerated Files"
        into = self.b.sdk / "usr/include/libxml"
        into.mkdir(exist_ok=True)
        for path in (*(source / "include/libxml").glob("*.h"), made / "include/libxml/xmlversion.h",
                     made / "module.modulemap"):
            shutil.copy(path, into / path.name)
        # The name libxml2 has for ICU's headers.
        named = self.b.obj / "named-xml"
        named.mkdir(parents=True, exist_ok=True)
        if not (named / "unicode").is_symlink():
            (named / "unicode").symlink_to(self.b.sdk / "usr/local/include/_foundation_unicode")
        objects = self.b.compile("xml2", [Unit(source / f"{name}.c", []) for name in XML_UNITS], [
            *"-Os -std=gnu11 -fblocks -fno-common -ftrivial-auto-var-init=zero -DHAVE_CONFIG_H -D_REENTRANT".split(),
            f"-I{made}/include", f"-I{source}/include", f"-I{source}", f"-I{named}"])
        self.b.dylib("xml2", objects, self.b.root, XML, [
            "-Wl,-undefined,error", f"-Wl,-exported_symbols_list,{made}/libxml2.exp", *self.system,
            str(self.b.root / ICU[1:]), str(self.b.root / ZLIB[1:])], "10.9", "10.0")
        # What -lz and -lxml2 look for.
        for short, path in (("libz.dylib", ZLIB), ("libxml2.dylib", XML)):
            (self.b.root / "usr/lib" / short).symlink_to(pathlib.Path(path).name)

    def corefoundation(self):
        own = self.here / "corefoundation"
        # libSystem has the functions of uuid.c too, and a program is to get those.
        units = [Unit(path, ["-fvisibility=hidden"] if path.name == "uuid.c" else []) for path in (
            *sorted(self.cf.glob("*.c")), self.src / "CF/CFMachPort.c", *sorted(own.glob("*.[cm]")))]
        for unit in units:
            # Those that send messages.
            if unit.source.suffix == ".c" and re.search(r"\bCF(TYPE)?_OBJC_\w*(DISPATCH|CALL)",
                                                        unit.source.read_text()):
                unit.flags.extend(("-x", "objective-c", "-DOS_OBJECT_USE_OBJC=0"))
        # Inside, the headers are found by the framework's name in the source's own folder.
        named = self.b.obj / "named"
        named.mkdir(parents=True, exist_ok=True)
        if not (named / "CoreFoundation").is_symlink():
            (named / "CoreFoundation").symlink_to(self.cf / "include")
        objects = self.b.compile("CoreFoundation", units, [
            *CF_FLAGS, "-include", str(own / "macos.h"),
            "-include", str(self.cf / "internalInclude/CoreFoundation_Prefix.h"),
            "-I", str(own), "-I", str(named), "-I", str(self.cf / "internalInclude"), "-I", str(self.cf / "include")])
        framework(self.b.root, "CoreFoundation")
        again = [line.split() for line in (self.cf / "SymbolAliases").read_text().splitlines()]
        # The compiler gives its strings a class by the second name.
        again.append(["_OBJC_CLASS_$___NSCFConstantString", "___CFConstantStringClassReference"])
        # A mode of a run loop is known by its place, so the names of Foundation are the same constants.
        again += [[f"_kCFRunLoop{name}", f"_NS{other}"] for name, other in (
            ("DefaultMode", "DefaultRunLoopMode"), ("CommonModes", "RunLoopCommonModes"))]
        again += [[f"_kCFStreamProperty{name}", f"_NSStream{other}"] for name, other in (
            ("DataWritten", "DataWrittenToMemoryStreamKey"), ("FileCurrentOffset", "FileCurrentOffsetKey"))]
        self.b.dylib("CoreFoundation", objects, self.b.root,
                     installed("CoreFoundation"), [
                         "-Wl,-undefined,error",
                         *(f"-Wl,-alias,{pair[0]},{pair[1]}" for pair in again if len(pair) == 2),
                         *self.system, str(self.b.root / "usr/lib/libobjc.A.dylib"), str(self.b.root / ICU[1:])],
                     "4400", "150")
        text = (self.cf / "Info.plist").read_text().replace("$(EXECUTABLE_NAME)", "CoreFoundation")
        self.information("CoreFoundation", plistlib.loads(text.replace("$(CURRENT_PROJECT_VERSION)", "4400").encode()))

    def information(self, name, properties):
        resources = framework(self.b.root, name) / "Resources"
        resources.mkdir(exist_ok=True)
        (resources / "Info.plist").write_bytes(plistlib.dumps(properties))

    def foundation(self):
        units = [Unit(path, []) for path in sorted((self.here / "foundation").glob("*.m"))]
        objects = self.b.compile("Foundation", units, "-Os -std=gnu11 -fblocks -fno-common -fobjc-exceptions".split())
        # An app that is bound to Foundation finds the names of the two below through it.
        self.b.dylib("Foundation", objects, self.b.root, installed("Foundation"), [
            "-Wl,-undefined,error", *self.system, str(self.b.root / ICU[1:]), str(self.b.root / XML[1:]),
            *(f"-Wl,-reexport_library,{self.b.root}{path}"
              for path in ("/usr/lib/libobjc.A.dylib", installed("CoreFoundation")))], "4400", "300")
        self.information("Foundation", {
            "CFBundleDevelopmentRegion": "en", "CFBundleExecutable": "Foundation",
            "CFBundleIdentifier": "com.apple.Foundation", "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": "Foundation", "CFBundlePackageType": "FMWK", "CFBundleVersion": "4400"})

    def checked(self):
        """What Libsystem checks of its files, for these."""
        made = [ICU, ZLIB, XML, installed("CoreFoundation"), installed("Foundation")]
        check.MAY_START |= set(made)
        looked = check.Check(self.b, {})
        contents = {}
        for path in (*(self.b.root / "usr/lib").rglob("*.dylib"), *(self.b.root / name[1:] for name in made)):
            install = "/" + str(path.relative_to(self.b.root))
            if not path.exists():
                looked.say(install, "was not built")
                continue
            contents[install] = path.read_bytes()
            looked.files[install] = macho.File(contents[install])
        for install in made:
            if install in contents:
                looked.common(install, looked.files[install], contents[install])
                looked.library(install, looked.files[install])
                if left := looked.undefined(install, looked.files[install], self.b.root / install[1:]):
                    looked.say(install, f"needs names nobody has: {' '.join(left)}")
        self.declared(looked, installed("CoreFoundation"))
        return looked.wrong


    def declared(self, looked, install):
        """The names the headers give a program and the library does not have are those of missing.txt."""
        done = subprocess.run([self.b.tool("clang"), *self.b.target(), "-E", "-x", "c", "-"], text=True, check=True,
                              input="#include <CoreFoundation/CoreFoundation.h>\n", stdout=subprocess.PIPE)
        ours, inside = [], False
        for line in done.stdout.splitlines():
            if line.startswith("# "):
                inside = "CoreFoundation.framework" in line
            elif inside:
                ours.append(line)
        attribute = re.compile(r"__attribute__\s*\(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)\)")
        names = set()
        for one in re.findall(r"^extern[^;{]*;", "\n".join(ours), flags=re.M):
            one = attribute.sub("", one)
            names.add((re.search(r"\b(\w+)\s*\(", one) or re.search(r"(\w+)\s*;", one))[1])
        have = {name[1:] for name in looked.exports(install)}
        known = {line for line in (self.here / "missing.txt").read_text().splitlines() if line and line[0] != "#"}
        if more := names - have - known:
            looked.say(install, "does not have what its headers name, and missing.txt does not say so: "
                                f"{' '.join(sorted(more))}")
        if less := known - (names - have):
            looked.say(install, f"has now, or no header names, what missing.txt has: {' '.join(sorted(less))}")


def build(here, processor, work, base, galapagos, look):
    """Everything for one processor. Whether nothing went wrong."""
    macos, _ = pins(galapagos)
    folder = work / processor.name
    for part in ("sdk", "root", "out"):
        shutil.rmtree(folder / part, ignore_errors=True)
    # The base's files are the same files here, and nothing changes them.
    for part in ("sdk", "root"):
        shutil.copytree(base / processor.name / part, folder / part, symlinks=True, copy_function=os.link)
    llvm = os.environ.get("LIBSYSTEM_LLVM") or pathlib.Path(subprocess.run(
        ["clang-20", "-print-prog-name=clang"], check=True, text=True, stdout=subprocess.PIPE).stdout.strip()).parent
    builder = Builder(here, work / "src", folder, processor, macos, llvm,
                      int(os.environ.get("LIBSYSTEM_JOBS") or os.cpu_count()))
    parts = Frameworks(here, builder)
    wrong = []
    try:
        for step in (parts.headers, parts.libicucore, parts.libz, parts.libxml2, parts.corefoundation, parts.foundation):
            step()
        wrong = parts.checked() if look else []
    except Exception:  # noqa: BLE001: the summary is still written
        wrong = [traceback.format_exc()]
    text = builder.summary() + "".join(f"  {line}\n" for line in wrong)
    (builder.out / "summary.txt").write_text(text)
    print(f"{processor.name}\n\n{text}", flush=True)
    return not builder.failures and not wrong


def licences(here, work, galapagos):
    """The licences of these sources and of the base, for whoever is given the files."""
    _, sources = pins(galapagos)
    known = {f"{name}_{part}": source[key] for name, source in sources.items()
             for part, key in (("url", "url"), ("revision", "commit"))}
    into = work / "licences"
    shutil.rmtree(into, ignore_errors=True)
    wrong = [f"{name}: neither the source nor a file of it names a licence"
             for name in texts.write(work / "src", known, into)]
    # ICU's repository for Swift refers to this text and does not have it.
    shutil.copy(here / "licences/ICU.txt", into / "ICU.txt")
    # This text is a folder below the one where a repository has its licence.
    with (into / "libxml2.txt").open("a", encoding="utf-8") as file:
        file.write("\n" + (work / "src/libxml2/libxml2/Copyright").read_text(encoding="utf-8"))
    return wrong
