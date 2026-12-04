# relay

An A/B cut made by a relay — bounce and all — as an FFGL **mixer** for
Resolume Arena/Avenue, and an OpenFX **transition** for Resolve/Vegas.
C++/GLSL, CMake MODULE → universal `.bundle` (macOS) + Windows `.dll`, and
`Relay.ofx.bundle` (macOS universal, Win64, Linux). MIT. Public, released
v0.1.0 (FFGL only) and v0.2.0 (adds the OpenFX build). **v0.2.1 is next**:
Opacity moves to index 0, which Arena hides, so Standard can be reached (NTSC in
Arena), and the host fixes in Notes (the clock rebase and repeat guard, keyed
crosstalk, `HostGLState`, a quiet constructor). No Arena presets. v0.2.1 in
Arena 7.29 on macOS, over REST on a local build: listed as a blend mode, 21
controls from Pull-in, Opacity (index 0) hidden, Standard and Switch Point take
the values set, NTSC included; the picture never watched (REST can't serve a
mixer's). v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) lists SW Relay among the layer blend modes with its 21 controls, Opacity hidden, and Standard and Switch Point take the values set. v0.1.0 was probed by hand in
Arena 7.27.1 on Windows (the fleet's third mixer, after genlock and wipe). The
OpenFX build, current defaults, ran in
DaVinci Resolve Studio 21.1 on macOS (Edit page, 2026-10-04): clean cut at the
midpoint, clean end. Never in Vegas, Nuke or Natron.

Read `AGENTS.md` before changing the schedule, the raster mapping, the PLL or
any tolerance in the harness. Read `~/Projects/resolume/genlock/AGENTS.md`
(the fleet's account of how an FFGL mixer behaves, with the Arena
measurements) before touching `ProcessOpenGL`.

## Commands (CMake)
- Configure: `cmake -B build -DCMAKE_BUILD_TYPE=Release`
- Fast dev build: add `-DCMAKE_OSX_ARCHITECTURES=arm64`
- Build: `cmake --build build`
- Install into Arena: `cmake --install build` → `~/Documents/Resolume Arena/Extra Effects`
  (yes, Extra Effects, although this is a mixer: Arena has one FFGL folder and
  no `Extra Mixers` — measured on genlock and wipe.)
- The OpenFX bundle is `build/Relay.ofx.bundle` (copy to `/Library/OFX/Plugins`);
  `-DBUILD_OFX=OFF` skips it, `-DRELAY_BUILD_FFGL=OFF` builds it alone with no
  FFGL SDK or GL loader (the Linux job).
- Render a frame offline: `./build/rltest --out /tmp/f.png --size 1920x1080`
- Choose the two inputs: `--input-a video --input-b graphic`
  (a is **A**, the layer below, the de-energised contact; b is **B**, this
  layer, the contact the energised coil makes. Also `quads-a`, `quads-b`,
  `black`, `white`, `flat`, `card-a`, `card-b`, `grating`, `band`.)
- Set anything by name: `--set "Bounce Time=0.5" --set "Genlocked=1"`
  (options by index: Standard 0 PAL, 1 NTSC; Switch Point 0 Anywhere,
  1 Vert Interval)
- Force a switch: `--cue "2 Opacity=1" --frames 3` sets Opacity before frame 2
  and reads back frame 2, the switching frame. Repeatable; this is how the
  sweep exercises controls that only act during a switch.
- List parameters: `./build/rltest --list`
- Film through it (the fleet's `--pipe` format, with a second input):
  `ffmpeg … -f rawvideo -pix_fmt rgba - | ./build/rltest --pipe --size WxH
  [--pipe-src FILE_OR_FIFO] [--src-size WxH] [--fps N] [--script cues.txt] |
  ffmpeg -f rawvideo -pix_fmt rgba -s WxH -i - out.mov`. stdin is A (the layer
  below), `--pipe-src` is B (this layer; without it `--input-b` is held).
  Cues are `frame Name value`, value in the parameter's host units (0..1 or
  the option index). **Standard parameters ramp between keys; options,
  booleans and events step** — a relay's whole point is a switching event.
  The first key holds before it. Unknown names and the About block are
  refused. The clock is SetTime in **ms**, frame-relative, as Arena sends it.
  A partial frame at EOF ends the run. SIGPIPE is ignored: a closed stdout is
  exit 1.
- `--repeat N` (1-16, any mode) draws every frame N times at one SetTime, as
  Resolume draws preview, output and thumbnails.

## Verify
- Everything: `tools/verify.sh` (fresh universal build, the 15 suites, the
  repeated draws, 12 of the suites again on Apple's software renderer, the
  sweep, the pipe, lipo, plist, codesign, `oxbow probe` expecting
  `[ 0] Opacity`, the OpenFX bundle; ~2 min)
- No name over 16 characters or duplicated, parameter 0 is **Opacity**
  (standard, default 1), and ids 0..16 in the declared order by LITERAL id:
  `./build/rltest --names`
- Two inputs, two sizes, two MaxUVs, and the guards: `./build/rltest --mixer`
- At rest A and B come back bitwise, alpha included, even after a roll has
  settled: `./build/rltest --ends`
- Pull-in and Drop-out, Select and Take: `./build/rltest --hysteresis`
- The switching frame's bands against the bounce schedule, PAL and NTSC:
  `./build/rltest --bounce`
- Vertical Interval puts every cut at the top: `./build/rltest --vi`
- The roll is the second-order step response: `./build/rltest --relock`
- The leak doubles per octave below the corner: `./build/rltest --crosstalk`
- One character of the shipped GLSL fails --bounce: `./build/rltest --mutation`
- The OpenFX build against this one — the coil over a Transition curve against
  closed forms, its frame plan against the plugin's own (exactly), the C++ pass
  against the GPU (one 8-bit code): `./build/rltest --transition`
- The host's habits (v0.2.1; AGENTS.md has what each found on v0.2.0):
  - `--host`: a host that refuses panel writes to index 0 and drives Opacity
    by name, as Arena does: no write refused, NTSC on every frame, the takes
    bitwise a plain host's; both rasters
  - `--clock`: the unit left to the vote, **paced in real time** at 60 fps,
    three draws an instant, from Arena's 88,113,550 ms and again in seconds: no
    step over 0.25 s, no jump at the switch, the host's 1/60 s to 1e-9 once
    settled, a switch across the change-over cuts and rolls
  - `--glstate`: a dirty host (every binding taken, unit 3 active, blending,
    scissor and culling on) gets every piece of its state back after InitGL and
    every draw, and the same picture as a clean one (320x180)
  - `--construct`: the process's first constructor under 1 ms and no log
    folder, a plain path and one a shell would quote; the first line logged
    makes it. It spawns `rltest --construct-probe DIR` (internal) with
    `RELAY_LOG_DIR` set, so the constructor is the process's first
  - `--alpha`: keyed premultiplied inputs under Crosstalk: alpha untouched, no
    channel over alpha, transparent stays (0, 0, 0, 0), a half-alpha edge's
    leak the opaque part's in straight terms; both rasters
- verify.sh's "repeat" step pipes a 70-frame take (cuts up and down, Take,
  Select, Crosstalk 0.3) once and `--repeat 3`, and `cmp`s them; the same take
  at 20 fps must differ
- ctest has all 15 suites, and CI runs ctest
- ms/frame, 720p through 4K, at rest and with Crosstalk on, then the C++ pass:
  `./build/rltest --bench`
- No dead controls: `python3 tools/sweep.py` (`--size WxH`, `--jobs N`)
- Any check on Apple's software renderer, as the GPU-less CI runner gets it:
  `RLTEST_RENDERER=software ./build/rltest --bounce` (verify.sh runs 12 of the
  15 there: all but `--names`, `--clock` and `--construct`, which read no
  pixels)
- The browser demo's shaders are still the plugin's:
  `python3 demo/tools/check_shaders.py` (verify.sh runs it)
- The harness writes the plugin's log; point `RELAY_LOG_DIR` elsewhere before
  running it around an Arena session (verify.sh does).

The pixel checks run at 640x360 and 320x180 (`--glstate` at 320x180 only). The
relay's own checks each carry their own negative control; of the v0.2.1 ones,
`--host`, `--glstate` and `--alpha` do, and `--clock` and `--construct` read no
pixels and have none. Every v0.2.1 check fails on v0.2.0's code.

## Notes
- **This is an `FF_MIXER`.** The type is the eighth argument of
  `CFFGLPluginInfo`; `SetMinInputs`/`SetMaxInputs` are a **separate**
  declaration. `verify.sh` asserts both through `oxbow probe`.
- **`inputTextures[0]` is A (the layer below), `[1]` is B (this layer).** Each
  has its own `MaxUV`, half-texel inset and texel size, applied once in its
  own fetch. The vertex shader passes UV through unscaled.
- **The scoped bindings are declared interleaved** — activate(0), bind(0),
  activate(1), bind(1) — because each clears to 0 on exit rather than restoring.
- **`HostGLState` (`GLState.h`) is declared before every Scoped\***, in
  `ProcessOpenGL` AND `InitGL`, so it is destroyed last and puts the host's
  program, active unit, both units' textures, vertex array and array buffer
  back (`FFGLScreenQuad::Initialise` clears the VAO and `GL_ARRAY_BUFFER`, and
  `FFGLShader::Compile` the program, which is why InitGL needs it too). It
  also switches blending, depth, culling and scissor off while the relay draws
  (it writes every pixel) and restores them after. `--glstate` dirties all of
  it first.
- **The CPU builds the switch, the shader only cuts.** `Model.cpp` makes the
  bounce schedule in double, in seconds of real elapsed time; `Relay.cpp` turns
  the part inside this frame's scan into a starting state and a list of cuts —
  (line, fraction of the line, new state) — and the shader compares each
  pixel's line (`( row * ActiveLines ) / H`, integer) and `uv.x` against them.
- **Each host frame is scanned as one field starting at its SetTime.** The
  vertical interval is the blanking *before* the frame's first line. The
  host's frame rate and the standard's field rate are not tied together.
- **The coil input is `Opacity`, at index 0, and both the name and the place
  are load-bearing.** Resolume drives a mixer parameter named `Opacity`,
  wherever it sits, from the layer's opacity fader (measured on genlock, wipe
  and Relay; writes to the mixer's own are overridden) and from a transition
  (Relay in Arena 7.27.1, Wipe with logging builds in 7.29). Arena hides a
  mixer's index 0, and the coil is the one control that may stay hidden, so
  from v0.2.1 it sits there. Up past Pull-in: B. Down past Drop-out: A.
  `Select` and `Take` invert what an energised coil selects, for hosts without
  the binding.
- **The roll is one number per frame**, `Phase Offset` times the closed-form
  step response at the frame's time, in double; it is set to exactly 0 once the
  envelope is under 1e-7 of the picture, which is what makes the selected
  input bitwise again (`--ends`).
- **Output alpha is the selected input's**, untouched; the open contact is
  opaque black (a signal of black, not transparency); crosstalk touches RGB
  only, and from v0.2.1 at the selected picture's coverage: scaled by its
  alpha and clamped to it, because both inputs are premultiplied (shader and
  `Pass.cpp`; `--alpha`). See AGENTS.md, "Decisions".
- **The crosstalk filter is `texelFetch` taps**, so no interpolation is in it;
  its corner is in the signal's own MHz, converted through the standard's
  active line, and clamped to a 16-pixel time constant (80 taps).
- **The clock is frame-relative and in double** before anything reaches the
  shader. Resolume counts milliseconds and a float stops resolving them at ~5e8.
- **The epoch moves when the clock changes source.** Until the unit vote
  settles the clock runs on the wall from zero; on the frame Arena's clock takes
  over (about four frames in), `elapsed` must restart from where it was, plus
  that frame's own step on the host's clock. v0.2.0 jumped to Arena's absolute
  time there (88,113 s a minute after launch): a pending operate fired at once
  and a roll ended mid-swing. `--clock`.
- **Repeat draws:** Resolume draws every instant 2+ times at one SetTime. A
  `Tick` at exactly the last reading returns the same `elapsed` and votes
  nothing, for up to `kMaxRepeats` (8) in a row; more is a stopped clock, and
  every call counts again. Anything new stepped per call must go on elapsed
  time.
- **`diag::init` touches no disk** (the constructor calls it): the folder, the
  file and the build line wait for the first line logged, InitGL's or
  SetHostInfo's. Arena 7.29 deletes the SDK's prototype mid-instantiateGL behind
  a slow constructor. `--construct`.
- `SetParamInfo` clamps a STANDARD default into 0..1, so every ranged parameter
  is 0..1 and the conversions live in `Controls.cpp`.
- Override `SetTextParameter` to return `FF_SUCCESS` for the About block, or no
  host can instantiate the plugin at all.
- `relay_core` is an OBJECT library, not STATIC — the plugin registers itself
  from a file-scope constructor nothing references by name. `relay_dsp` (no GL:
  Controls, Raster, Model, Frame, Pass, Transition) is a second OBJECT library
  and must be named on every final target, because OBJECT objects do not travel
  through another OBJECT library.
- macOS build must be universal. Verify with `lipo`, never the build log.
- **Parameter 0 is the coil voltage: Opacity.** Arena does not show a mixer's
  first parameter (measured on genlock, wipe and Relay: Arena 7.27.1 showed 21
  of 22, the missing one v0.1.0's Standard), and it does not drive it: a
  logging build of Wipe in Arena 7.29 saw a non-Opacity control at index 0
  written once at load and never again. Until v0.2.0 index 0 was `Standard`,
  parked as "right if never reached", so NTSC was unreachable in Arena; the
  coil itself worked, because Arena drives the control named Opacity (then
  index 2) by name. From v0.2.1 the Coil group (Opacity, Pull-in, Drop-out,
  Operate Time, Select, Take) is ids 0-5, Raster 6-7, and Bounce Time on keep
  their ids; Arena keys saved values by name, so old compositions load the
  same. Never put anything but Opacity at index 0. `--names` pins every id by
  number, `--host` plays a host that hides index 0, and `verify.sh`'s oxbow
  step asserts `[ 0] Opacity`. The OpenFX build keeps Raster first: no OpenFX
  host hides a parameter.
- `demo/` is the browser demo at relay-demo.stoatworks-labs.com: the plugin's two
  shaders unedited (spliced from `Shaders.cpp` by script), `demo/model.js` a hand
  port of Controls.cpp, Raster.cpp and Model.cpp, and `ProcessOpenGL`'s frame
  logic in `demo/plugin.js`. A **mixer**: A is the kit's clip, B a second
  generated clip (the transport's `Clip B`). `demo/vendor/` is the shared kit --
  do not edit it; it is copied in by `stoatworks-backend/resolume-demo/sync.sh
  relay`. Serve with `python3 -m http.server` in `demo/`; deploy from the repo
  root with `cf-run npx wrangler deploy` (no build step; the host is a Worker
  ROUTE plus a proxied AAAA `100::` record, not a custom domain);
  `.github/workflows/deploy.yml` also ships it on every push to main that
  touches more than docs. Change a shader, Controls.cpp, Raster.cpp, Model.cpp
  or ProcessOpenGL and the demo needs the same change -- the checker catches
  only the shaders. See AGENTS.md, "The browser demo".
- **The OpenFX build is a Transition** (`source/ofx/RelayOFX.cpp`): SourceFrom is
  A, SourceTo is B, the host's `Transition` is the coil voltage (no Opacity).
  It has no memory: each render reads the Transition curve from the start of
  the transition to the end of this frame's scan, bisects the coil's crossings
  and replays the switch in closed form (`Transition.cpp`), then runs
  `Pass.cpp` -- `kRelayShader` transcribed, every function `//= mirrored`.
  **Change the shader and you change Pass.cpp**, then run `--transition`.
  `Relay::ProcessOpenGL` sets its uniforms from a `frame::Plan`, the struct the
  C++ pass takes. Defaults for both builds are `HostValues` in Controls.h.
  `ofxprobe` hosts the Filter context only: it can describe the bundle, not
  render it. See AGENTS.md, "The OpenFX build".
- **The OpenFX defaults differ in two places, on purpose.** Pull-in is 0.5
  (`transition::kPullInDefault`; FFGL keeps 0.7): on a timeline it is where the
  cut lands, and 0.7 left the roll running into a pop at the transition's end
  in Resolve. And the transition has **Ends** (`ends` Fade/Cut, `endLength`
  0..0.5, 0.15 -- lenticular's and pilot's names): under Fade the last End
  Length crossfades to exactly SourceTo, judged one frame ahead
  (`EndProgress`) because a host's last frame need not reach progress 1. Cut is
  the first OpenFX build bit for bit -- compare against FFGL under Cut.
- **No host property read may escape render.** Frame rate from the output
  clip, the inputs, then the effect, each in its own try, else 24; the
  premultiplication reads likewise; a frame range of [0, 0] is unknown.
- FFGL id is `RL01`. Display name `SW Relay`. OpenFX id `com.stoatworks.relay`,
  label `Relay`.
- `StoatworksAbout.h` and `ATTRIBUTIONS.md` are GENERATED by the backend's syncs
  (`sync-about.py`, `sync-attributions.py`); edit the source tables there.

## Not done yet
- **On macOS, only Arena 7.29's REST listing of v0.2.1**: listed among the layer
  blend modes, 21 controls from Pull-in, Opacity (index 0) hidden, Standard and
  Switch Point take the values set, NTSC included. NOT checked: the picture
  (REST can't serve a mixer's). What drives Opacity in 7.29 was measured on
  Wipe's logging builds, not on Relay. The v0.2.1 fixes are proven by the
  harness, not watched in Arena. Everything numeric is measured offline
  through the real plugin class. On Windows: v0.1.0 probed by hand in Arena
  7.27.1 on software rendering, see AGENTS.md; v0.2.1 on Windows:
  Arena 7.27.1 on win-lab (Mesa llvmpipe) lists SW Relay among the layer blend modes with its 21 controls, Opacity hidden, and Standard and Switch Point take the values set.
- **The OpenFX build has been in one real host: Resolve, on macOS.** Its first
  version ran in Resolve 21.1 (Edit page, 2026-10-03): exactly SourceFrom until
  the switch, the bounce and roll played (Resolve answers `Transition` at other
  times), exactly SourceTo after -- but the roll popped at the end, hence
  Pull-in 0.5 and Ends. The current build ran in Resolve Studio 21.1 (Edit
  page, 2026-10-04, 24-frame centred transition at 24 fps): exactly SourceFrom
  until the switch at frame 12 of 24, bounce and roll, the last frame exactly
  SourceTo. Vegas, Nuke and Natron never; the Windows and Linux OpenFX builds
  have never rendered in a host.
- No presets. No Arena presets either: the fleet's preset kit
  (`stoatworks-backend/resolume-presets`) can't yet list or check a mixer's
  presets in Arena, so v0.2.1 ships none (AGENTS.md, "Decisions"). There is a
  user guide (`docs/USER-GUIDE.md`). The browser demo exists; it is a port,
  not the plugin, and is in step with v0.2.1's panel order and keyed crosstalk.

## Diagnostics

`source/Diag.{h,cpp}` — log file only, no crash handler (this runs inside
Resolume). From v0.2.1 the folder and file are made on the first line logged
(InitGL's or SetHostInfo's), never by the constructor.

    ~/Library/Logs/relay/relay.YYYY-MM-DD.log
