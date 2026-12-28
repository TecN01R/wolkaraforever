#!/bin/bash
# Build the .ipa of HEAD on Linux from the last one GitHub's Mac built, when only parts that can
# be built here have changed since: the compatibility libraries (translation/, which is where the
# touch controls go), the interface texts, the bundled add-on and how an iPhone may be held. About a minute, no Mac.
#
# usage: duo/build_local.sh [base-commit]    (default: the commit builds/latest.ipa was built from)
#   DUO_BUILDS     where builds are kept (default: ../builds next to this clone)
#   DARWIN_BUNDLE  xtool's Swift SDK (default: ~/.swiftpm/swift-sdks/darwin.artifactbundle)
#
# The base must be a Mac build. Both commits' trees are prepared and compared: every file that
# differs must be one of those parts, or the script stops and the Mac has to do it. The app's own
# executable, the JIT helper, the icons and the root certificates stay the Mac's, byte for byte.
# The libraries are built with Swift's clang and xtool's linker, not Apple's; the base's library is
# built here too, and has to export and load exactly what the Mac's does.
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
echo "build_local: ${head:0:12} from the Mac build of ${base:0:12}"
tree "$base" base & one=$!
tree "$head" head & two=$!
wait "$one"; wait "$two"

unzip -qq "$mac" -d "$work/ipa"
python3 -I - "$work" <<'P'
import filecmp, plistlib, re, shutil, subprocess, sys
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
# The one project setting that is only a value in Info.plist: how an iPhone may be held.
def turns(path):
    line = re.compile(r'^ *INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone: "([^"]*)"\n', re.M)
    text = path.read_text("utf-8")
    return line.findall(text), line.sub("", text)
leaves, texts, addons, refused, positions = set(), [], [], [], None
for f in changed:
    p = f.split("/")
    if p[0] in ("tests", "docs"): continue                  # not in the app
    # AKSupport is under every library; the app itself compiles LibraryContainer.
    if p[0] == "translation" and len(p) > 2 and p[1] != "AKSupport" and not p[-1].startswith("LibraryContainer"):
        leaves.add(p[1])
    elif re.fullmatch(r"launcher/App/[a-z]+\.lproj/Localizable\.strings", f): texts.append(f)
    elif re.fullmatch(r"launcher/Addons/[^/]+\.(zip|json)", f): addons.append(f)
    elif f == "project.yml" and turns(trees["base"] / f)[1] == turns(trees["head"] / f)[1]: positions = turns(trees["head"] / f)[0]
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
if positions:
    info = app / "Info.plist"; values = plistlib.loads(info.read_bytes())
    if len(positions) != 1 or [" ".join(values["UISupportedInterfaceOrientations~iphone"])] != turns(trees["base"] / "project.yml")[0]:
        stop("Info.plist: the iPhone positions are not what the base's project says")
    values["UISupportedInterfaceOrientations~iphone"] = positions[0].split()
    info.write_bytes(plistlib.dumps(values, fmt=plistlib.FMT_BINARY)); print("  Info.plist: " + positions[0])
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
