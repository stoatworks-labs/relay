#!/usr/bin/env bash
#
# Everything, in the order that fails fastest.
#
# Each check answers a question none of the others can:
#
#   shaders       does the shader compile, through a real GLSL compiler,
#                 before a host has to find out. A shader that will not
#                 compile presents to an operator as "the mixer does
#                 nothing", with the real message buried in the log.
#   demo          the browser demo's copy of both shaders is still the
#                 plugin's, character for character
#   build         a fresh universal Release build, which is what ships
#   suites        the plugin's claims, measured at TWO rasters: two inputs
#                 at two sizes with two MaxUVs, both inputs bitwise at rest
#                 (alpha included), the coil's hysteresis, the switching
#                 frame's bands against the bounce schedule, the vertical
#                 interval, the second-order re-lock, the crosstalk's
#                 6 dB an octave, one character of GLSL mutated -- and the
#                 OpenFX build's halves against this build: its reading of a
#                 Transition curve against closed forms, its frame plan
#                 against the plugin's own, its C++ pass against the GPU --
#                 and the host's habits: a host that hides index 0 and
#                 drives Opacity by name, as Arena does (--host), its clock
#                 undeclared and in ms with three draws an instant (--clock),
#                 a dirty GL context (--glstate), a constructor on a deadline
#                 (--construct), and keyed premultiplied inputs under
#                 crosstalk (--alpha)
#   repeat        a take with switches, bounces and a roll drawn once and
#                 three times per host instant, as Resolume draws preview,
#                 output and thumbnails: the same bytes, or something is
#                 stepped per call
#   software      the same suites on Apple's software renderer, which is
#                 what a GPU-less CI runner gets: a check calibrated on this
#                 Mac's GPU fails here before it fails in CI
#   sweep         does every control change the picture
#   pipe          the two-input filming mode: N frames in, N out; cues that
#                 step; and a closed stdout is exit 1, not a SIGPIPE death
#   registration  does the bundle contain a plugin at all -- a file-scope
#                 CFFGLPluginInfo nothing names, which a linker may drop
#                 while still producing a bundle that loads and exports
#                 plugMain
#   lipo          is the macOS build really universal, or did CMake latch
#                 the architecture list before -DCMAKE_OSX_ARCHITECTURES
#                 arrived and report success anyway
#   plist         does CFBundleExecutable name the binary that is actually
#                 on disk -- if it does not, codesign reports "code object
#                 is not signed at all" about a *nested* object and mentions
#                 neither the plist nor the cause
#   codesign      the exact command the release job runs, against a copy
#   oxbow         the name, id and TYPE a host sees. The only thing that
#                 makes this a mixer rather than an effect is the eighth
#                 argument of a macro, nothing in the build would notice if
#                 it were wrong, and a mixer that registered as an effect
#                 would be handed one input and return FF_FAIL for ever.
#                 The input count is a separate declaration and is asserted
#                 separately; so is parameter 0, which Arena hides: Opacity,
#                 the one control Arena drives by name anyway.
#   openfx        the OpenFX transition bundle as a host and a release see
#                 it: universal, OfxGetPlugin exported, the plist naming the
#                 binary on disk, an ad-hoc sign, and ofxprobe loading it and
#                 reading back its identifier, label, group and context
#   openfx        with an ofxprobe that hosts transitions (OFXHOST, else the
#   rendered      bridge's own when its --help offers --context): the bundle
#                 rendered -- SourceFrom before the switch and SourceTo on the
#                 last frame byte for byte (Ends Fade), not under Cut, and
#                 --quirks fusion's no-frame-rate host giving the 24 fps
#                 frame. Skipped without such a host
#   bench         the render cost, for the record. Not pass/fail -- there is
#                 no threshold worth asserting on somebody else's GPU -- but
#                 a verify run leaves a timing on the record, which is what
#                 turns "it feels slower" into a comparison.
#
# The last five are release-job work done locally on purpose. A check that
# only runs in CI, after a tag, is a check that will catch you after the tag.
#
set -uo pipefail

cd "$(dirname "$0")/.."

# resolume-ofx-bridge, for ofxprobe. It sits beside this repo's checkout --
# and from a git worktree `..` is the worktrees folder, not Projects/resolume,
# so the main checkout is found through git's common dir as well.
# RELAY_BRIDGE overrides both, and OFXPROBE the probe itself.
BRIDGE="${RELAY_BRIDGE:-}"
if [ -z "$BRIDGE" ]; then
	for candidate in "../resolume-ofx-bridge" \
	                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../resolume-ofx-bridge"; do
		if [ -d "$candidate/build" ]; then
			BRIDGE="$candidate"
			break
		fi
	done
fi
BRIDGE="${BRIDGE:-../resolume-ofx-bridge}"

# oxbow, the FFGL test host. It sits beside this repo's checkout -- and from
# a git worktree `..` is the worktrees folder, not Projects/resolume, so the
# main checkout is found through git's common dir as well. OXBOW names the
# binary outright.
OXBOW_REPO=""
for candidate in "../oxbow" \
                 "$(dirname "$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)")/../oxbow"; do
	if [ -d "$candidate/build" ]; then
		OXBOW_REPO="$candidate"
		break
	fi
done
OXBOW_REPO="${OXBOW_REPO:-../oxbow}"

BUILD="${BUILD:-build-universal}"
failures=0

# Every harness run instantiates the real plugin, and the plugin writes a
# log. Keep those lines out of the log an Arena session would be read from.
export RELAY_LOG_DIR="${RELAY_LOG_DIR:-$( mktemp -d )/relay-logs}"

step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }
pass() { printf '   \033[32mok\033[0m   %s\n' "$1"; }
fail() { printf '   \033[31mFAIL\033[0m %s\n' "$1"; failures=$(( failures + 1 )); }

#---------------------------------------------------------------------------
# The shader, through a real GLSL compiler.
#
# --target-env=opengl4.5 with -fauto-map-locations: glslc targets SPIR-V,
# which demands an explicit layout( location ) on every uniform and varying.
# Those are Vulkan rules and not GLSL ones, and without the flag every shader
# "fails" for reasons that have nothing to do with the code.
#
# glslc is optional -- `brew install shaderc` -- so a machine without it skips
# rather than fails.
#---------------------------------------------------------------------------
shaders_compile() {
	local dir bad=0 n=0 shader

	if ! command -v glslc >/dev/null 2>&1; then
		printf '   skipped: glslc not installed (brew install shaderc)\n'
		return 0
	fi

	dir="$( mktemp -d )"

	python3 - "$dir" <<'SHADERS_PY'
import re, sys, pathlib
out = pathlib.Path( sys.argv[ 1 ] )

# Where this repo keeps its GLSL.
FILES = [
	"source/Shaders.cpp",
]

# A shader may be several adjacent raw strings (MSVC caps one literal at about
# 16 KB), so everything up to the terminating semicolon is joined. There is
# one pass and it is well under the cap, but the joining stays, because the
# day a string grows past the cap is not the day to discover the extraction
# only ever read the first half of it.
named = {}
for f in FILES:
	text = pathlib.Path( f ).read_text()
	for m in re.finditer( r'(\w+)\s*=\s*((?:\s*(?://[^\n]*\n)*\s*R"\(.*?\)")+)\s*;', text, re.S ):
		named[ m.group( 1 ) ] = "".join( re.findall( r'R"\((.*?)\)"', m.group( 2 ), re.S ) )

for name, body in named.items():
	if not ( body.lstrip().startswith( "#version" ) and "void main" in body ):
		continue
	# The vertex shader is the one that writes gl_Position; everything else is
	# a fragment shader. glslc takes the stage from the extension.
	ext = ".vert" if re.search( r"\bgl_Position\s*=", body ) else ".frag"
	( out / ( name + ext ) ).write_text( body )
SHADERS_PY

	for shader in "$dir"/*.vert "$dir"/*.frag; do
		[ -e "$shader" ] || continue
		n=$(( n + 1 ))
		if ! glslc --target-env=opengl4.5 -fauto-map-locations \
			   "$shader" -o /dev/null 2>"$dir/err"; then
			printf '   %s does not compile\n' "$( basename "$shader" )"
			sed "s|$dir/||; s|^|      |" "$dir/err"
			bad=$(( bad + 1 ))
		fi
	done

	if [ "$n" -lt 2 ]; then
		# Fewer than the two shaders this repo has is a FAILURE, not a pass.
		# It means the extraction above has lost track of where the GLSL
		# lives, and a check that silently looks at nothing is worse than no
		# check at all.
		printf '   only %d shaders were extracted -- the extraction has gone stale\n' "$n"
		rm -rf "$dir"
		return 1
	fi

	if [ "$bad" -eq 0 ]; then
		printf '   %d shaders, all compile\n' "$n"
	fi
	rm -rf "$dir"
	return "$bad"
}

step "shaders"
if shaders_compile; then
	pass "every shader compiles"
else
	fail "a shader does not compile"
fi

#---------------------------------------------------------------------------
# The browser demo's copy of the same GLSL.
#
# `demo/plugin.js` cannot include a C++ file, so it carries its own copy of
# both shaders. This compares the two character for character -- reformatting
# counts, deliberately, because "it is only whitespace" is how a real change
# gets waved through. It says nothing about the demo's PORT of the CPU half
# (the coil, the schedule, the raster mapping, the re-lock, the crosstalk
# filter); only a reader can check that.
#---------------------------------------------------------------------------
step "demo: the browser copy of the shaders"
if [ -f demo/tools/check_shaders.py ]; then
	if python3 demo/tools/check_shaders.py >/tmp/relay-demo-shaders.log 2>&1; then
		pass "$( tail -1 /tmp/relay-demo-shaders.log )"
	else
		fail "the demo's shaders have drifted -- see /tmp/relay-demo-shaders.log"
		tail -12 /tmp/relay-demo-shaders.log
	fi
else
	printf '   skipped: no demo/\n'
fi

#---------------------------------------------------------------------------
# A fresh universal Release build -- the one that ships. The dev build in
# build/ is arm64 only and is not what any of the binary checks below should
# be looking at.
#---------------------------------------------------------------------------
step "build"
if [ ! -d "$BUILD" ]; then
	cmake -B "$BUILD" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1
fi
if cmake --build "$BUILD" --parallel >/dev/null 2>&1; then
	pass "universal Release build"
else
	fail "build failed -- run: cmake --build $BUILD"
	exit 1
fi

RLTEST="$BUILD/rltest"
SUITES="names mixer ends hysteresis bounce vi relock crosstalk mutation transition host clock glstate construct alpha"

step "suites"
for t in $SUITES; do
	if "$RLTEST" --$t >/dev/null 2>&1; then pass "rltest --$t"; else fail "rltest --$t"; fi
done

#---------------------------------------------------------------------------
# Resolume draws each instant two or more times -- preview, output,
# thumbnails -- with SetTime repeating the same time. The relay is timed in
# seconds of host time, so a draw at the same time must advance nothing: no
# operate time spent twice, no bounce or roll run fast. A take with a cut up
# and a cut down (bounce, roll, crosstalk), a Take press and a Select is
# filmed through --pipe once per instant and three times per instant: the
# bytes must match. The negative control is the same take at a third of the
# frame rate, which is what a per-call clock would see, and must not.
#---------------------------------------------------------------------------
step "repeat: once and three times per host instant"
rtmp=$(mktemp -d)
cat >"$rtmp/cues.txt" <<'CUES'
0 Opacity 0
10 Opacity 1
30 Opacity 0
0 Take 0
44 Take 1
45 Take 0
0 Select 0
56 Select 1
0 Crosstalk 0.3
CUES
RW=320; RH=180; rframe=$(( RW * RH * 4 )); rn=70
python3 - "$rtmp/a.raw" $RW $RH $rn <<'APY'
import sys
path, w, h, n = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
row = bytearray()
for x in range(w):
    row += bytes(((x * 9) % 256, (x * 3) % 256, 255 - (x * 5) % 256, 255))
frame = bytes(row) * h
with open(path, "wb") as f:
    for _ in range(n):
        f.write(frame)
APY
take() { "$RLTEST" --pipe --size ${RW}x${RH} --input-b graphic --set "Operate Time=0.25" --set "Bounce Time=0.5" \
	--set "Restitution=0.7" --script "$rtmp/cues.txt" "$@" <"$rtmp/a.raw" 2>/dev/null; }
take --repeat 1 >"$rtmp/once.raw"
take --repeat 3 >"$rtmp/thrice.raw"
take --repeat 1 --fps 20 >"$rtmp/slow.raw"
rsize=$(wc -c <"$rtmp/once.raw" | tr -d ' ')
if [ "$rsize" -eq $(( rframe * rn )) ] && cmp -s "$rtmp/once.raw" "$rtmp/thrice.raw"; then
	pass "$rn frames drawn once and three times per instant are byte-identical"
else
	fail "drawing each instant three times changed the take ($rsize bytes) -- something is stepped per call"
fi
if cmp -s "$rtmp/once.raw" "$rtmp/slow.raw"; then
	fail "negative control: the same take at 20 fps is identical, so the comparison cannot see time"
else
	pass "negative control: the same take at 20 fps differs"
fi
rm -rf "$rtmp"

#---------------------------------------------------------------------------
# The same suites on Apple's SOFTWARE renderer, which is what GitHub's
# GPU-less macOS runner falls back to. Its interpolated uv is good only to the
# GL spec's 1 part in 10^5 (the GPU's is good to a float ULP), and wipe's
# --area failed in CI on exactly that before its tolerance allowed for it.
# Running here too means a check calibrated on this Mac's GPU fails on this
# Mac.
#---------------------------------------------------------------------------
step "software renderer"
if [ "$(uname)" = "Darwin" ]; then
	for t in $SUITES; do
		# Not GL, or not the rasteriser's: the names, the CPU's clock, the
		# constructor's time and disk.
		case "$t" in names|clock|construct) continue ;; esac
		if RLTEST_RENDERER=software "$RLTEST" --$t >/dev/null 2>&1; then
			pass "rltest --$t (software)"
		else
			fail "rltest --$t on the software renderer -- run: RLTEST_RENDERER=software $RLTEST --$t"
		fi
	done
fi

step "sweep"
if python3 tools/sweep.py --binary "$RLTEST" --size 480x270 >/tmp/relay-sweep.txt 2>&1; then
	pass "$( tail -1 /tmp/relay-sweep.txt )"
else
	echo "   *** dead controls, see /tmp/relay-sweep.txt"
	tail -4 /tmp/relay-sweep.txt | sed 's/^/   /'
	fail "tools/sweep.py reports a dead control"
fi

#---------------------------------------------------------------------------
# The pipe. Three things, each a way a filming run has gone wrong before:
# the frame count in equals the frame count out; a cue on an option or a
# switch STEPS on its frame and a standard parameter ramps; and a reader
# that closes stdout makes the harness exit 1 -- SIGPIPE is ignored, so it
# is not killed with 141 and does not report success either.
#---------------------------------------------------------------------------
step "pipe"
W=64; H=36; FRAME=$(( W * H * 4 ))
tmp=$( mktemp -d )
bytes=$( head -c $(( FRAME * 3 )) /dev/zero | "$RLTEST" --pipe --size ${W}x${H} 2>/dev/null | wc -c | tr -d ' ' )
if [ "$bytes" -eq $(( FRAME * 3 )) ]; then
	pass "3 frames in, 3 frames out ($bytes bytes)"
else
	fail "3 frames in gave $bytes bytes out, expected $(( FRAME * 3 ))"
fi
# Cues: Opacity ramps 1 -> 0 over frames 0..4, so it is 0.25 at frame 3 and
# the coil drops out there (Drop-out 0.3): B B B A. Select steps on at frame
# 4 and swaps that back to B. A Select that RAMPED would be 0.75 at frame 3
# and swap a frame early (B B B B B); an Opacity that stepped would hold 1
# until frame 4 (B B B B A). Operate 0 and no bounce, so a frame is one card.
printf '0 Select 0\n4 Select 1\n0 Opacity 1\n4 Opacity 0\n' > "$tmp/cues.txt"
head -c $(( FRAME * 5 )) /dev/zero | "$RLTEST" --pipe --size ${W}x${H} --input-b card-b \
	--set "Operate Time=0" --set "Bounce Time=0" --set "Genlocked=1" \
	--script "$tmp/cues.txt" 2>/dev/null > "$tmp/out.rgba"
firsts=$( python3 - "$tmp/out.rgba" $FRAME <<'PY'
import sys
d = open( sys.argv[ 1 ], "rb" ).read(); n = int( sys.argv[ 2 ] )
print( " ".join( "B" if d[ i * n + 2 ] == 220 else "A" if d[ i * n + 2 ] == 0 else "?" for i in range( len( d ) // n ) ) )
PY
)
if [ "$firsts" = "B B B A B" ]; then
	pass "cues: Opacity ramps, Select steps ($firsts)"
else
	fail "cues gave '$firsts', expected 'B B B A B'"
fi
head -c $(( FRAME * 3 )) /dev/zero | "$RLTEST" --pipe --size ${W}x${H} 2>/dev/null | head -c 1 >/dev/null
status=${PIPESTATUS[1]}
if [ "$status" -eq 1 ]; then
	pass "a closed stdout is exit 1 (SIGPIPE ignored)"
else
	fail "a closed stdout gave exit $status, expected 1"
fi
rm -rf "$tmp"

BUNDLE="$BUILD/Relay.bundle"
BIN="$BUNDLE/Contents/MacOS/Relay"

if [ "$(uname)" = "Darwin" ] && [ -d "$BUNDLE" ]; then
	step "registration"
	# `nm ... | grep -q X` FAILS when grep FINDS its match under
	# `set -o pipefail`: grep exits at once, nm takes SIGPIPE, and the
	# pipeline reports that failure. Capture and match instead of piping.
	syms=$(nm -gU "$BIN" 2>/dev/null)
	case "$syms" in
		*_plugMain*) pass "exports plugMain" ;;
		*) fail "no plugMain -- the bundle contains no plugin" ;;
	esac

	step "lipo"
	archs=$(lipo -archs "$BIN" 2>/dev/null)
	case "$archs" in *arm64*) pass "arm64 present" ;; *) fail "no arm64 (got: $archs)" ;; esac
	case "$archs" in *x86_64*) pass "x86_64 present" ;; *) fail "no x86_64 (got: $archs) -- a universal build was asked for" ;; esac

	step "plist"
	exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	if [ -n "$exe" ] && [ -f "$BUNDLE/Contents/MacOS/$exe" ]; then
		pass "CFBundleExecutable ($exe) is on disk"
	else
		fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
	fi
	ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$BUNDLE/Contents/Info.plist" 2>/dev/null)
	if [ "$ident" = "com.stoatworks.ffgl.relay" ]; then
		pass "CFBundleIdentifier is $ident"
	else
		fail "CFBundleIdentifier is '$ident'"
	fi

	step "codesign"
	tmp=$(mktemp -d)
	cp -R "$BUNDLE" "$tmp/" 2>/dev/null
	if codesign --force --sign - --timestamp=none "$tmp/Relay.bundle" >/dev/null 2>&1; then
		pass "ad-hoc signs (the command the release job runs)"
	else
		fail "ad-hoc signing failed"
	fi
	rm -rf "$tmp"

	step "oxbow"
	# The name, id, type and input count as a HOST reads them. A bundle can
	# build, export plugMain and still register itself under the wrong name
	# or -- the one that matters here -- the wrong TYPE, and nothing else in
	# this script would notice.
	OXBOW="${OXBOW:-$OXBOW_REPO/build/oxbow}"
	if [ -x "$OXBOW" ]; then
		out=$("$OXBOW" probe "$BUNDLE" 2>&1)
		case "$out" in
			*"SW Relay"*) pass "the host sees the name SW Relay" ;;
			*) fail "wrong or missing name -- see: $OXBOW probe $BUNDLE" ;;
		esac
		case "$out" in
			*"RL01"*) pass "the host sees the id RL01" ;;
			*) fail "wrong or missing id" ;;
		esac
		case "$out" in
			*"type:        mixer"*) pass "the host sees a MIXER" ;;
			*) fail "wrong plugin type -- FF_MIXER is the 8th argument of CFFGLPluginInfo" ;;
		esac
		case "$out" in
			*"inputs:      2..2"*) pass "the host is told to give it two inputs" ;;
			*) fail "wrong input count -- SetMinInputs/SetMaxInputs are separate from the type" ;;
		esac
		# Arena hides a mixer's parameter 0 from its panel and REST (measured
		# on genlock, wipe and this plugin) and drives the control named
		# Opacity by name, from the layer fader and from transitions. So
		# index 0 is Opacity, the one control that loses nothing by being
		# hidden; up to 0.2.0 it was Standard, and NTSC was unreachable in
		# Arena. This reads the declaration; only Arena can say what it hides.
		case "$out" in
			*"[ 0] Opacity "*) pass "parameter 0, which Arena hides, is Opacity (driven by name)" ;;
			*) fail "parameter 0 is not Opacity -- Arena hides a mixer's first parameter, so a real control there is unreachable" ;;
		esac
	else
		printf '   skipped: oxbow not built at %s\n' "$OXBOW"
	fi
fi

#---------------------------------------------------------------------------
# The OpenFX build: a Transition, for Resolve and the other OFX hosts.
#
# The plist and the codesign are here for the same reason as the FFGL
# bundle's: cmake/InfoOFX.plist.in is copied from repo to repo, and a
# CFBundleExecutable that names the previous plugin's binary passes the
# build, lipo, nm and a probe, and fails only in the release job's codesign.
#
# This asks ofxprobe for its default Filter context, which a Transition does
# not offer, so it loads and describes the bundle but does not render it. The
# render is the next step's, as a Transition, when a host offers --context;
# rltest --transition's pictures are the check that always runs.
#---------------------------------------------------------------------------
OFX_BUNDLE="$BUILD/Relay.ofx.bundle"
OFX_BIN="$OFX_BUNDLE/Contents/MacOS/Relay.ofx"
if [ "$(uname)" = "Darwin" ]; then
	step "openfx"
	if [ ! -f "$OFX_BIN" ]; then
		fail "no OpenFX bundle at $OFX_BUNDLE (configured with -DBUILD_OFX=OFF?)"
	else
		archs=$(lipo -archs "$OFX_BIN" 2>/dev/null)
		if [[ "$archs" == *arm64* && "$archs" == *x86_64* ]]; then
			pass "Relay.ofx is universal ($archs)"
		else
			fail "Relay.ofx is not universal: got '$archs'"
		fi

		syms=$(nm -gU "$OFX_BIN" 2>/dev/null)
		case "$syms" in
			*_OfxGetPlugin*) pass "exports OfxGetPlugin" ;;
			*) fail "no OfxGetPlugin -- no host will load it" ;;
		esac

		exe=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$OFX_BUNDLE/Contents/Info.plist" 2>/dev/null)
		if [ -n "$exe" ] && [ -f "$OFX_BUNDLE/Contents/MacOS/$exe" ]; then
			pass "CFBundleExecutable ($exe) is on disk"
		else
			fail "CFBundleExecutable is '$exe' but no such binary exists -- codesign will fail after the tag"
		fi
		ident=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$OFX_BUNDLE/Contents/Info.plist" 2>/dev/null)
		if [ "$ident" = "com.stoatworks.relay.ofx" ]; then
			pass "CFBundleIdentifier is $ident"
		else
			fail "CFBundleIdentifier is '$ident'"
		fi

		tmp=$(mktemp -d)
		cp -R "$OFX_BUNDLE" "$tmp/" 2>/dev/null
		if codesign --force --sign - --timestamp=none "$tmp/Relay.ofx.bundle" >/dev/null 2>&1; then
			pass "ad-hoc signs (the command the release job runs)"
		else
			fail "the OpenFX bundle will not codesign"
		fi
		rm -rf "$tmp"

		OFXPROBE="${OFXPROBE:-$BRIDGE/build/ofxprobe}"
		if [ -x "$OFXPROBE" ]; then
			# --dir ADDS a search path, and the first identifier match wins:
			# a stale copy in /Library/OFX/Plugins would be read instead, so
			# the bundle path is part of the match.
			out=$("$OFXPROBE" --dir "$BUILD" 2>&1)
			case "$out" in
				*"com.stoatworks.relay"*"label      : Relay"*"grouping   : Stoatworks"*"bundle     : $BUILD/Relay.ofx.bundle"*)
					pass "ofxprobe loads it: com.stoatworks.relay, Relay, in Stoatworks" ;;
				*) fail "ofxprobe does not read the identity back -- run: $OFXPROBE --dir $BUILD" ;;
			esac
			case "$out" in
				*"contexts   : OfxImageEffectContextTransition "*) pass "a Transition, and only that" ;;
				*) fail "the contexts are not Transition alone" ;;
			esac
			render=$("$OFXPROBE" --dir "$BUILD" --render com.stoatworks.relay --size 320x180 --out "$(mktemp -d)/ofx.bmp" 2>&1)
			case "$render" in
				*"Filter context"*) printf '   skipped: no Filter context to render in -- the Transition render is the next step\n' ;;
				*rendered*) pass "ofxprobe renders it" ;;
				*) fail "ofxprobe could not render it"; printf '%s\n' "$render" | sed 's/^/      /' ;;
			esac
		else
			printf '   skipped: ofxprobe not built at %s\n' "$OFXPROBE"
		fi
	fi
fi

#---------------------------------------------------------------------------
# The OpenFX transition RENDERED, when a host with the Transition context is
# at hand: OFXHOST names it, or else the bridge's own ofxprobe, which has had
# --context transition, --transition-ramp and --quirks since resolume-ofx-
# bridge aa7a1d3, is used when its --help says so. Without either this step
# skips -- rltest --transition is the render check that always runs.
#
# A one-second transition at 24 fps, defaults: the frame before the switch is
# SourceFrom byte for byte, the last frame is SourceTo byte for byte under
# Ends Fade and is not under Cut, and under --quirks fusion (no frame rate
# anywhere; stricter than Resolve's Fusion page, which reports the effect's)
# the switching frames are the 24 fps fallback's, byte for byte.
#---------------------------------------------------------------------------
# Captured and matched, not piped into grep -q (see the symbols check above).
if [ -z "${OFXHOST:-}" ] && [ -x "${OFXPROBE:-}" ]; then
	case "$("$OFXPROBE" --help 2>&1)" in
		*--context*) OFXHOST="$OFXPROBE" ;;
	esac
fi
if [ -n "${OFXHOST:-}" ] && [ -x "$OFXHOST" ] && [ -d "$OFX_BUNDLE" ]; then
	step "openfx transition, rendered (OFXHOST)"
	tmp=$(mktemp -d)
	python3 - "$tmp" <<'CARDS_PY'
import sys
out = sys.argv[1]
w, h = 160, 90
def write(name, px):
    with open(f"{out}/{name}.ppm", "wb") as f:
        f.write(b"P6\n%d %d\n255\n" % (w, h))
        f.write(bytes(px))
a, b = [], []
for y in range(h):
    for x in range(w):
        a += [(x * 7) % 256, 40 + (x // 20) * 25, 200 - (x // 20) * 20]
        b += [240, 140, 40] if (y // 6) % 2 else [30, 60 + y, 200]
write("from", a)
write("to", b)
CARDS_PY
	render() {  # label, then flags
		local label=$1; shift
		"$OFXHOST" --no-system-dirs --dir "$BUILD" --render com.stoatworks.relay --context transition \
			--from "$tmp/from.ppm" --to "$tmp/to.ppm" --transition-ramp 0:24 --range 0:24 "$@" \
			--out-only "$tmp/$label.ppm" >"$tmp/$label.log" 2>&1
	}
	same() {  # two PPMs, pixels only
		python3 - "$1" "$2" <<'SAME_PY'
import sys
def px(p):
    raw = open(p, "rb").read(); i = f = 0
    while f < 4:
        while raw[i:i+1].isspace(): i += 1
        while not raw[i:i+1].isspace(): i += 1
        f += 1
    return raw[i+1:]
sys.exit(0 if px(sys.argv[1]) == px(sys.argv[2]) else 1)
SAME_PY
	}
	if render before --frame-rate 24 --time 11 && render switch --frame-rate 24 --time 13 \
	   && render lastfade --frame-rate 24 --time 23 && render lastcut --frame-rate 24 --time 23 --set ends=1; then
		if same "$tmp/before.ppm" "$tmp/from.ppm"; then pass "frame 11, before the switch at Pull-in 0.5, is SourceFrom byte for byte"; else fail "frame 11 is not SourceFrom"; fi
		if ! same "$tmp/switch.ppm" "$tmp/from.ppm" && ! same "$tmp/switch.ppm" "$tmp/to.ppm"; then pass "frame 13 is the relay at work, neither clip"; else fail "frame 13 is one of the clips"; fi
		if same "$tmp/lastfade.ppm" "$tmp/to.ppm"; then pass "the last frame (23/24) is SourceTo byte for byte under Ends Fade"; else fail "the last frame is not SourceTo under Fade"; fi
		if ! same "$tmp/lastcut.ppm" "$tmp/to.ppm"; then pass "and is not under Ends Cut, where the roll is still running"; else fail "Cut's last frame is SourceTo -- the Fade check above proves nothing"; fi
		if render quirks --quirks fusion --time 13; then
			if same "$tmp/quirks.ppm" "$tmp/switch.ppm"; then
				pass "--quirks fusion (no frame rate anywhere) renders the 24 fps fallback's frame 13 byte for byte"
			else
				fail "--quirks fusion does not render the 24 fps frame"
			fi
		elif grep -q -- '--quirks' "$tmp/quirks.log"; then
			printf '   skipped: this OFXHOST has no --quirks\n'
		else
			fail "the plugin fails under --quirks fusion -- see $tmp/quirks.log"
		fi
	else
		fail "OFXHOST could not render the transition -- see $tmp/*.log"
	fi
else
	step "openfx transition, rendered (OFXHOST)"
	printf '   skipped: set OFXHOST to an ofxprobe with --context transition -- rltest --transition is the render check\n'
fi

step "bench"
"$RLTEST" --bench --frames 60 2>&1 | sed -n '3,7p;9p;11,15p' | sed 's/^/   /'

printf '\n'
if [ "$failures" -eq 0 ]; then
	printf '\033[32mall checks passed\033[0m\n'
else
	printf '\033[31m%d check(s) failed\033[0m\n' "$failures"
fi
exit $(( failures > 0 ? 1 : 0 ))
