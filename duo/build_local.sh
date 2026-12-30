#!/bin/bash
# Build the .ipa of HEAD on Linux from the last one GitHub's Mac built, when only parts that can
# be built here have changed since: the app's own program (launcher/ and runtime/), the
# compatibility libraries (translation/, which is where the touch controls go), the interface texts
# and the bundled add-on. About a minute, no Mac.
#
# usage: duo/build_local.sh [base-commit]    (default: the commit builds/latest.ipa was built from)
#   DUO_BUILDS     where builds are kept (default: ../builds next to this clone)
#   DARWIN_BUNDLE  xtool's Swift SDK (default: ~/.swiftpm/swift-sdks/darwin.artifactbundle)
#
# The base must be a Mac build. Both commits' trees are prepared and compared: every file that
# differs must be one of those parts, or the script stops and the Mac has to do it. The JIT helper,
# the icons, Info.plist and the root certificates stay the Mac's, byte for byte, and so does
# everything else that did not change.
# All of it is built with Swift's compilers and xtool's linker, not Apple's. The base's library is
# built here too, and has to export and load exactly what the Mac's does. The program may load
# nothing the Mac's does not, and carries the entitlements of the Mac's: signing asks Apple for them.
# Writes $DUO_BUILDS/<commit>-local/wolkaraforever-duo-unsigned.ipa and points latest.ipa at it.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
builds=${DUO_BUILDS:-$(cd "$here/.." && pwd)/builds}
bundle=${DARWIN_BUNDLE:-$HOME/.swiftpm/swift-sdks/darwin.artifactbundle}
name=wolkaraforever-duo-unsigned.ipa
cd "$here"
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "build_local: commit first" >&2; exit 1; }
head=$(git rev-parse HEAD)
base=${1:-}
if [ -z "$base" ]; then
    latest=$(basename "$(dirname "$(readlink "$builds/latest.ipa")")")
    # A local build remembers the Mac build it was made from.
    if [ -f "$builds/$latest/mac-base" ]; then base=$(cat "$builds/$latest/mac-base"); else base=$latest; fi
fi
base=$(git rev-parse "$base^{commit}")
mac="$builds/${base:0:12}/$name"
[ -f "$mac" ] || { echo "build_local: no Mac build of ${base:0:12} in $builds" >&2; exit 1; }
( cd "$(dirname "$mac")" && sha256sum --quiet -c "$name.sha256" )
[ -d "$bundle/Developer/Platforms/iPhoneOS.platform" ] || { echo "build_local: no iOS SDK in $bundle (xtool setup)" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "${work:?}"' EXIT

# xcrun and otool, answered with this machine's tools, for the platform's own build_shims.py.
mkdir "$work/bin"
cat > "$work/bin/xcrun" <<X
#!/bin/bash
[ "\$1" = --sdk ] && { [ "\$2" = iphoneos ] || exit 9; shift 2; }
sdk="$bundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk"
case "\$1" in
    --show-sdk-path) echo "\$sdk";;
    --show-sdk-build-version) readlink -f "\$sdk"; sha256sum "\$sdk/SDKSettings.json";;
    nm) shift; exec llvm-nm "\$@";;
    clang) shift; link=()
        case " \$* " in *" -dynamiclib "*)
            # -adhoc_codesign: Apple's linker signs by itself, this one only when asked.
            link=(-mlinker-version=1053 "--ld-path=$bundle/toolset/bin/ld64.lld" -Wl,-adhoc_codesign
                  "\$(find -L "$bundle/Developer/Toolchains" -name libclang_rt.ios.a | head -1)");;
        esac
        exec clang "\$@" "\${link[@]}";;
    *) echo "xcrun stand-in: \$*" >&2; exit 9;;
esac
X
printf '#!/bin/bash\n[ "$1" = -l ] && exec llvm-objdump --macho --private-headers "$2"; exit 9\n' > "$work/bin/otool"
chmod +x "$work/bin/xcrun" "$work/bin/otool"

tree() {   # tree COMMIT NAME: that commit's prepared platform, and its libraries
    mkdir -p "$work/$2/repo"
    git archive "$1" | tar -x -C "$work/$2/repo"
    mkdir "$work/$2/repo/build"
    cp -r "$work/$2/repo/platform" "$work/$2/repo/build/platform"
    ( cd "$work/$2/repo" && bash wolkaraforever/tools/apply.sh "$PWD/build/platform" ) > "$work/$2/log" 2>&1 &&
    ( cd "$work/$2/repo/build/platform" && PATH="$work/bin:$PATH" PYTHONDONTWRITEBYTECODE=1 \
        python3 tools/build_shims.py ios generic "$work/$2/out" "$work/$2/absent.json" ) >> "$work/$2/log" 2>&1 ||
    { echo "build_local: $2 (${1:0:12}) failed:" >&2; tail -20 "$work/$2/log" >&2; return 1; }
}
# The app's program, with the settings TolkaraDiagnostics has in project.yml (Release).
program() {
    local tree=$work/head/repo/build/platform o=$work/program sdk swift zip rev f rt
    sdk=$(readlink -f "$bundle/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS.sdk")
    swift=$bundle/Developer/Toolchains/XcodeDefault.xctoolchain/usr/lib/swift
    mkdir "$o"; cd "$tree"
    rev=$(sed -n '/ZIPFoundation.git/{n;s/^ *revision: //p}' project.yml)
    zip=$builds/.zipfoundation-$rev
    [ -d "$zip" ] || { git clone -q https://github.com/weichsel/ZIPFoundation.git "$o/zip" && git -C "$o/zip" checkout -q "$rev" && mv "$o/zip" "$zip"; } || return 1
    [ "$(git -C "$zip" rev-parse HEAD)" = "$rev" ] && [ -z "$(git -C "$zip" status --porcelain)" ] || { echo "ZIPFoundation is not $rev"; return 1; }
    local c=(-target arm64-apple-ios17.0 -isysroot "$sdk" -Os -fno-common -DNS_BLOCK_ASSERTIONS=1 -DTOLKARA_DISABLE_STEAM=1)
    # Xcode finds a header by its name alone; here every folder that has one is named.
    while read -r f; do c+=("-I$f"); done < <(find launcher runtime translation/Metal -name '*.h' -printf '%h\n' | sort -u)
    c+=(-idirafter authorization/App)
    printf '%q ' "${c[@]}" > "$o/flags"
    { find launcher runtime \( -name '*.m' -o -name '*.c' -o -name '*.S' -o -name '*.cpp' \) -not -path 'launcher/Cloud/*'
      echo translation/Metal/LibraryContainer.m; } | xargs -P "$(nproc)" -I{} bash -c '
        eval "c=($(cat "$2/flags"))"; out=$2/$(tr / _ <<< "$1").o
        case $1 in *.m) x=(-fobjc-arc -fmodules "-fmodules-cache-path=$2/modules" -std=gnu11);; *.cpp) x=(-std=gnu++14);; *.c) x=(-std=gnu11);; *) x=();; esac
        clang "${c[@]}" "${x[@]}" -c "$1" -o "$out" 2> "$out.log" || { grep -A2 error: "$out.log"; exit 1; }' _ {} "$o" || return 1
    local s=(-target arm64-apple-ios17.0 -sdk "$sdk" -resource-dir "$swift" -O -wmo -swift-version 5 -parse-as-library -module-cache-path "$o/modules")
    swiftc "${s[@]}" -module-name ZIPFoundation -emit-module -emit-module-path "$o/ZIPFoundation.swiftmodule" -c "$zip"/Sources/ZIPFoundation/*.swift -o "$o/ZIPFoundation.o" || return 1
    find launcher runtime -name '*.swift' -print0 | xargs -0 swiftc "${s[@]}" -module-name TolkaraDiagnostics -I "$o" -o "$o/Swift.o" -c || return 1
    rt=$(find -L "$bundle/Developer/Toolchains" -name libclang_rt.ios.a | head -1)
    clang++ -target arm64-apple-ios17.0 -isysroot "$sdk" -mlinker-version=1053 "--ld-path=$bundle/toolset/bin/ld64.lld" \
        -Wl,-adhoc_codesign -Wl,-dead_strip -Wl,-fixup_chains -ObjC "-L$sdk/usr/lib/swift" "-L$swift/iphoneos" \
        -Wl,-rpath,/usr/lib/swift -Wl,-rpath,@executable_path/Frameworks "$o"/*.o "$rt" \
        -framework Security -lz -framework GameController -framework Foundation -lobjc -o "$o/TolkaraDiagnostics"
}
echo "build_local: ${head:0:12} from the Mac build of ${base:0:12}"
tree "$base" base & one=$!
tree "$head" head & two=$!
wait "$one"; wait "$two"
( program ) > "$work/program.log" 2>&1 || { echo "build_local: the app's program failed:" >&2; grep -v 'does not support linking\|auto-linked' "$work/program.log" | tail -30 >&2; exit 1; }

unzip -qq "$mac" -d "$work/ipa"
python3 -I - "$work" <<'P'
import filecmp, plistlib, re, shutil, struct, subprocess, sys
from pathlib import Path
work = Path(sys.argv[1])
trees = {n: work / n / "repo/build/platform" for n in ("base", "head")}
app = work / "ipa/Payload/TolkaraDiagnostics.app"
def stop(why): sys.exit("build_local: " + why)
def files(root):
    found = (p.relative_to(root) for p in root.rglob("*") if p.is_file())
    return {str(p) for p in found if p.parts[0] != "build"}
both = {n: files(t) for n, t in trees.items()}
changed = sorted(f for f in both["base"] | both["head"]
                 if f not in both["base"] or f not in both["head"]
                 or not filecmp.cmp(trees["base"] / f, trees["head"] / f, shallow=False))
leaves, texts, addons, refused, program = set(), [], [], [], False
for f in changed:
    p = f.split("/")
    if p[0] in ("tests", "docs"): continue                  # not in the app
    if p[0] in ("launcher", "runtime") and p[1] != "Cloud" and re.search(r"\.(m|c|cpp|S|h|swift)$", f): program = True; continue
    # AKSupport is under every library; the program compiles Metal's LibraryContainer and headers.
    if p[0] == "translation" and len(p) > 2 and p[1] != "AKSupport":
        leaves.add(p[1])
        if p[1] == "Metal" and (p[-1].startswith("LibraryContainer") or f.endswith(".h")): program = True
    elif re.fullmatch(r"launcher/App/[a-z]+\.lproj/Localizable\.strings", f): texts.append(f)
    elif re.fullmatch(r"launcher/Addons/[^/]+\.(zip|json)", f): addons.append(f)
    else: refused.append(f)
if refused: stop("the Mac has to build this; changed outside what can be built here:\n  " + "\n  ".join(refused))

def tool(*a): return subprocess.run([str(x) for x in a], capture_output=True, text=True, check=True).stdout
def exports(f): return sorted(l.split()[-1] for l in tool("llvm-nm", "-gU", f).splitlines() if l.strip() and not l.endswith(":"))
def loads(f): return sorted(re.findall(r"^\s+(\S+) \(compat", tool("llvm-objdump", "--macho", "--dylibs-used", f), re.M))
for leaf in sorted(leaves):
    lib = f"ak{leaf}.dylib"
    ours, theirs, new = work / "base/out" / lib, app / "Frameworks" / lib, work / "head/out" / lib
    if not (ours.exists() and theirs.exists() and new.exists()): stop(f"{lib} is not in both builds")
    if not exports(theirs) or not loads(theirs): stop(f"{lib}: the Mac's cannot be read")
    if exports(ours) != exports(theirs) or loads(ours) != loads(theirs): stop(f"{lib} built here is not what the Mac built")
    if loads(new) != loads(theirs): stop(f"{lib} loads other libraries than before: {sorted(set(loads(new)) ^ set(loads(theirs)))}")
    if "LC_CODE_SIGNATURE" not in tool("llvm-objdump", "--macho", "--private-headers", new): stop(f"{lib} has no signature")
    shutil.copy2(new, theirs)
    print(f"  {lib}: {len(exports(new))} exports, {len(loads(new))} libraries")

# The signature's parts (type, bytes) of a thin arm64 program, and where they and __LINKEDIT are.
def signature(data):
    at, found = 32, {}
    for _ in range(struct.unpack_from("<I", data, 16)[0]):
        cmd, size = struct.unpack_from("<II", data, at)
        if cmd == 0x1D: found["code"] = at
        if cmd == 0x19 and data[at + 8:at + 24].rstrip(b"\0") == b"__LINKEDIT": found["linkedit"] = at
        at += size
    start, size = struct.unpack_from("<II", data, found["code"] + 8)
    magic, length, count = struct.unpack_from(">III", data, start)
    if magic != 0xFADE0CC0 or start + size != len(data): stop("a program's signature is not where it should be")
    parts = []
    for i in range(count):
        kind, offset = struct.unpack_from(">II", data, start + 12 + 8 * i)
        parts.append((kind, bytes(data[start + offset:start + offset + struct.unpack_from(">I", data, start + offset + 4)[0]])))
    return found, start, parts
if program:
    theirs, new = app / "TolkaraDiagnostics", work / "program/TolkaraDiagnostics"
    extra = set(loads(new)) - set(loads(theirs))
    if extra or not loads(theirs): stop(f"the program loads what the Mac's does not: {sorted(extra)}")
    # 5 and 7: the entitlements, as XML and as DER. The installer reads them here and signs anew.
    rights = [x for x in signature(theirs.read_bytes())[2] if x[0] in (5, 7)]
    if not any(k == 5 and b"increased-memory-limit" in d for k, d in rights): stop("the Mac's program has no entitlements to copy")
    data = bytearray(new.read_bytes())
    found, start, parts = signature(data)
    parts = sorted([x for x in parts if x[0] not in (5, 7)] + rights)
    index, body, at = b"", b"", 12 + 8 * len(parts)
    for kind, part in parts:
        part += b"\0" * (-len(part) % 4)
        index += struct.pack(">II", kind, at + len(body)); body += part
    blob = struct.pack(">III", 0xFADE0CC0, at + len(body), len(parts)) + index + body
    blob += b"\0" * (-len(blob) % 16)
    struct.pack_into("<I", data, found["code"] + 12, len(blob))
    offset = struct.unpack_from("<Q", data, found["linkedit"] + 40)[0]
    struct.pack_into("<Q", data, found["linkedit"] + 48, start + len(blob) - offset)
    pages = -(-(start + len(blob) - offset) // 16384) * 16384
    struct.pack_into("<Q", data, found["linkedit"] + 32, pages)
    theirs.write_bytes(bytes(data[:start]) + blob)
    if [x for x in signature(theirs.read_bytes())[2] if x[0] in (5, 7)] == []: stop("the entitlements did not arrive")
    print(f"  the app's program: {len(loads(new))} libraries")

ENTRY = re.compile(r'\s*(?:/\*.*?\*/\s*|//[^\n]*\n\s*)*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', re.S)
TAIL = re.compile(r'\s*(?:/\*.*?\*/\s*|//[^\n]*(?:\n|$)\s*)*', re.S)
def plain(s):
    def one(m): return chr(int(m[1][1:], 16)) if len(m[1]) == 5 else {"n": "\n", "t": "\t", "r": "\r"}.get(m[1], m[1])
    return re.sub(r"\\(U[0-9a-fA-F]{4}|.)", one, s, flags=re.S)
def strings(path):
    text, at, found = path.read_text("utf-8"), 0, {}
    while m := ENTRY.match(text, at): found[plain(m[1])] = plain(m[2]); at = m.end()
    if TAIL.match(text, at).end() != len(text): stop(f"{path}: cannot be read at character {at}")
    return found
for f in texts:
    target = app / Path(f).parent.name / "Localizable.strings"
    if plistlib.loads(target.read_bytes()) != strings(trees["base"] / f): stop(f"{f}: the base reads differently here from what the Mac packed")
    target.write_bytes(plistlib.dumps(strings(trees["head"] / f), fmt=plistlib.FMT_BINARY))
    print(f"  {f}")
for f in addons:
    source, target = trees["head"] / f, app / Path(f).name
    if not source.exists() or not target.exists(): stop(f"{f} was added or removed; the Mac has to build this")
    shutil.copyfile(source, target)
    print(f"  {f}")
# The base's seals no longer fit; whoever installs it signs the whole app again.
P

dest="$builds/${head:0:12}-local"
mkdir -p "$dest"
( cd "$work/ipa" && zip -qry "$work/$name" Payload )
mv "$work/$name" "$dest/$name"
( cd "$dest" && sha256sum "$name" > "$name.sha256" )
echo "${base:0:12}" > "$dest/mac-base"
ln -sfn "${head:0:12}-local/$name" "$builds/latest.ipa"
echo "build_local: ready: $builds/latest.ipa -> ${head:0:12}-local/$name"
