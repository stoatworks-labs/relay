# Relay user guide

Relay is an A/B cut made by a relay, bounce and all, as an FFGL mixer for
[Resolume](https://resolume.com) Arena and Avenue. It cuts between this layer and the
layer below the way a relay-switched router did, with the layer's opacity fader as
the coil.

The coil has hysteresis. The contacts bounce, so the frame the switch lands on is
cut into bands of the old picture, black and the new one. The monitor has to
re-lock to the new source, so the picture rolls and settles, and the open contact
is a capacitor, so the other picture's edges leak through. Nothing dissolves,
because relays don't.

There is also an **OpenFX transition** build of the same relay, for DaVinci
Resolve and Vegas: see [In Resolve and other OpenFX hosts](#in-resolve-and-other-openfx-hosts).

![The switching frame: bands of A, black and B where each contact bounce landed](hero.png)

*The repo's two test cards through the plugin on the frame the switch lands on:
Operate Time 6 ms, Bounce Time 2 ms, Restitution 0.63. Rendered by the offline
harness rather than captured from Resolume. The top was scanned while the relay was
still on A, the black bands are the open contact in flight, and below each is B
arriving, rolled because the monitor hasn't pulled B's field phase in yet.*

> **Before you rely on this:** this is **v0.2.1**, and it's still early days. v0.2.0 added
> the OpenFX transition build; v0.2.1 makes **Standard** reachable in Resolume, where Arena hid
> it, and fixes how Relay behaves there (see [Coil](#coil)). The relay is measured rather than taken on
> trust. An offline harness drives the real plugin with two inputs at two different sizes, on
> the GPU and on Apple's software renderer. The switching frame's bands sit where the bounce
> schedule puts them, with every pixel away from a cut exactly right and all 16 contact events
> seen within one line's blanking of when they happened. The coil switches at Pull-in on the way
> up and at Drop-out on the way down, 41 of 41 frames bitwise. The re-lock follows the
> second-order step response to 0.002 rows over 150 frames, and the crosstalk doubles per octave
> to 0.013. Each of the relay's checks carries a negative control that fails, and all 17
> controls the harness can sweep change the picture.
>
> On macOS, in Resolume Arena 7.29, SW Relay v0.2.1 is listed among the layer blend modes, its
> 21 controls are listed starting with Pull-in, Opacity is hidden as Arena hides a mixer's first
> control, and Standard and Switch Point take the values set, NTSC included. That was through
> Arena's REST API, which can't show a mixer's picture, so nobody has watched it there.
> On Windows, a build of v0.1.0 loads in Resolume Arena 7.27.1, is offered as a layer's
> Blend Mode and as a transition, is driven by the layer's opacity fader and by a layer
> transition, and hides only its first control, which was then Standard. That was on software
> rendering, and no picture of it inside Resolume has been captured, so a correct render there
> isn't shown yet. v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) lists SW Relay among the layer blend modes with its 21 controls, Opacity hidden, and Standard and Switch Point take the values set.
>
> The OpenFX transition agrees with the Resolume build to one 8-bit code in a test
> host, and has run in DaVinci Resolve Studio 21.1 on macOS, on the Edit page: the
> cut at the midpoint, the bounce and the roll, and a last frame that's exactly
> the incoming clip. It hasn't been tried in Vegas, Nuke or Natron.
> **Try it on a spare layer first**, and please report anything that misbehaves.
>
> This codebase was created with AI assistance, directed and reviewed by a human
> author.

---

## Installing

Download the build for your platform. For macOS there's a universal `.dmg` or
`.zip` (Apple silicon and Intel), Developer ID-signed and notarised so the bundle
just loads (the signing happens on my Mac shortly after each release is published,
so a download made in the first few minutes may need **Open** from the context menu
once), and for Windows there's an x64 installer or `.zip`. Each of these
carries one mixer, **SW Relay**. Put it in Resolume's FFGL folder, then restart
Resolume:

```
macOS    ~/Documents/Resolume Arena/Extra Effects/
Windows  %USERPROFILE%\Documents\Resolume Arena\Extra Effects\
```

Avenue uses the same layout in its own folder. It really is **Extra Effects**,
even though this is a mixer: Resolume has one FFGL plugin folder, and sources,
effects and mixers all load from it. There's no `Extra Mixers`.

A mixer doesn't appear in the effects browser. In Resolume it appears in a
layer's **Blend Mode** list, beside Resolume's own blend modes (the same list
Resolume uses for transitions). Choose **SW Relay** as the blend mode of the upper
layer.

The Windows builds aren't code-signed. Plugin files aren't gated the way `.exe`
files are, so Resolume loads them as normal; only the installer trips SmartScreen,
once: **More info** → **Run anyway**.

For DaVinci Resolve or Vegas, download the OpenFX zip for your platform instead
(`relay-ofx-macos-universal.zip`, `relay-ofx-windows-x86_64.zip` or
`relay-ofx-linux-x86_64.zip`, released from v0.2.0) and see
[In Resolve and other OpenFX hosts](#in-resolve-and-other-openfx-hosts).

---

## It is a mixer, not an effect

An effect gets one picture. A mixer gets two, and Relay needs both:

| Input | In the code | In Resolume | What it is here |
|---|---|---|---|
| **A** | `inputTextures[0]` | the layer **below** | The de-energised contact. Shown at Opacity 0. |
| **B** | `inputTextures[1]` | **this** layer, the one whose Blend Mode is SW Relay | The contact the energised coil makes. Shown at Opacity 1. |

To patch it, put one clip on a layer and the clip you want to cut *to* on the layer
**above** it. Then set the upper layer's **Blend Mode** to SW Relay. Handed only
one picture, the plugin declines to draw.

The two layers don't have to be the same size. Each input is read at its own
resolution.

---

## Start here

**The layer's opacity fader is the coil.** Relay's fader is a parameter called
**Opacity**, and Resolume drives a mixer parameter of that name from the layer's
own opacity fader. So once SW Relay is the upper layer's blend mode, that layer's
opacity is the coil voltage: push it up past **Pull-in** (0.7 by default) and the
relay cuts to this layer; pull it down past **Drop-out** (0.3) and it drops back to
the layer below. In between, nothing happens: there's no half-way picture, and a
fader parked at 0.5 stays wherever the relay last was. From v0.2.1 Opacity is
Relay's first control, which Resolume doesn't show, so the mixer's panel starts
at Pull-in: use the layer's fader.

**Or use it as a transition.** SW Relay is in the list Resolume uses for
transitions too, and a transition drives the coil: Resolume drives the control
named Opacity with the transition's progress, as it does with the layer's fader,
so the relay cuts where the progress passes Pull-in. (Checked with Relay v0.1.0 in Arena
7.27.1 on Windows, and with Wipe, another Stoatworks mixer, in Arena 7.29 on
macOS. v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) lists SW Relay among the layer blend modes with its 21 controls, Opacity hidden, and Standard and Switch Point take the values set.)

**When you first choose SW Relay, you see this layer.** Opacity defaults to 1
(the coil energised), and in Resolume the layer's fader is usually at 1 anyway, so a
mixer dropped on a layer at full opacity shows that layer, which is what a layer at
full opacity does. Pull the fader down past 0.3 to see the layer below.

Then, in this order:

1. **Cut.** Move the fader from 0 to 1 and back, slowly. The cut lands at 0.7 on
   the way up and 0.3 on the way down, and each cut is followed by a roll: the
   picture isn't genlocked by default, so the monitor pulls the new source's
   field in over about half a second.
2. **Bounce Time** and **Restitution**, high. Cut again and watch the frame the cut
   lands on: bands of the old picture, black and the new one, across the top part
   of the frame. It's one frame, so it's brief. Resolume's freeze on a clip won't
   hold it, but a screen recording will.
3. **Genlocked** on, and **Switch Point** set to Vert Interval. Cut again: nothing
   rolls, and the bounce lands in the blanking, so the cut is clean. That's the
   good router.
4. **Crosstalk** up. The picture you're *not* looking at ghosts through, edges
   first.

---

## Raster

In Resolume's panel this group comes after Coil from v0.2.1.

**Standard**: PAL (625 lines, 50 fields) or NTSC (525 lines, 59.94 fields). It sets
the line period and the number of active lines the host frame is scanned as, which
is what turns milliseconds of bounce into lines of picture; the difference is the
height of the bands (a 1 ms flight is 15.6 lines at PAL and 15.7 at NTSC). From
v0.2.1 it can be set in Resolume: Arena 7.29 on macOS takes NTSC. Before v0.2.1
Standard was Relay's first control, which **Resolume Arena doesn't show**, so in
Resolume it was always PAL.

**Switch Point**: **Anywhere** (the default) lets the contact break wherever the
scan happens to be when the operate time is up, so the bands land somewhere down
the frame, cut mid-line at the pixel where the contact moved. **Vert Interval**
waits for the blanking before the next field, so the break is at the top of the
frame and the bounce runs down from line 1. With a bounce shorter than the blanking,
the whole switch happens where nothing is drawn, and the cut is clean.

---

## Coil

In Resolume's panel this group comes first from v0.2.1, before Raster.

**Opacity**: the coil voltage. **In Resolume this is driven for you**: by the
layer's opacity fader when Relay is the layer's blend mode, and by the
transition's progress when it's a transition. Resolume finds it by its name,
Opacity, wherever it sits. From v0.2.1 it's Relay's first control, which
Resolume doesn't show, so there's no Opacity slider of the mixer's own to move
or automate (before, there was one, and Resolume overrode it); see *Start here*.
Resolume saves a mixer's settings by name, so a composition saved with an older
version of Relay loads with the same look, although the controls have moved.

**Pull-in** (0.7) and **Drop-out** (0.3): the two thresholds. Up past Pull-in the
coil energises and the relay goes to B; down past Drop-out it de-energises and goes
to A. Set Drop-out above Pull-in and the drop happens at the pull-in instead: a
relay without hysteresis.

**Operate Time** (0 to 40 ms; 8 ms by default): from the coil crossing a threshold
to the contact leaving its rest. A small telecom relay operates in 5 to 15 ms. With
Switch Point Anywhere this is what decides where in the frame the break lands: the
scan has moved on by that much since the frame began. The same time is used for
release, which real relays do faster. From v0.2.1 the first cut after a clip
starts waits for its operate time and bounces as set, like any other. Before, a
few frames in, the moment Relay switched to Resolume's clock, its time jumped,
which fired a pending operate straight away and cut the roll short.

**Select**: a switch that inverts what an energised coil selects, so at a fader of
1 it swaps the two pictures. **Take**: a button that does the same once per press.
Both are for a host that doesn't drive Opacity; in Resolume they still work, on top
of the fader. A change of either is a switch, with its own bounce and roll.

---

## Contacts

**Bounce Time** (0 to 4 ms; 1 ms by default): the first bounce interval, and the
flight from the broken contact to the made one, which is taken to be the same
length. A PAL line is 64 µs, so 1 ms is about fifteen lines.

**Restitution** (0 to 0.9; 0.45 by default): each bounce interval is the previous
one times this. Each interval is half closed (B shows) and half open (black), so
the bands shrink down the frame by this ratio until one is shorter than a line,
where the schedule stops. The whole bounce lasts the first interval divided by one
minus this: 4 ms and 0.9 is 40 ms, most of a frame; 1 ms and 0.45 is under 2 ms.

**Open Level** (0 by default): what an open contact shows. 0 is black, a signal of
black rather than transparency; higher is grey. The open contact is opaque whatever
the two pictures' alpha.

---

## Sync

**Genlocked** (off by default): on, the two sources share field timing and the new
picture arrives locked. Off, the new source's field is **Phase Offset** away (0 to 1
of a field; 0.25 by default), and the monitor's vertical PLL has to pull it in: the
picture appears rolled by that much and settles as a second-order step response.

**Lock Time** (0.05 to 2 s, geometric; 0.32 s by default): the loop's natural
period. The roll takes about four periods divided by the damping to settle.

**Damping** (0.1 to 2, geometric; 0.45 by default): below 1 the picture overshoots
and rings; at 1 it's critically damped; above 1 it creeps in. At the defaults it
overshoots once and settles in about half a second; at Lock Time 2 s and Damping
0.1 it swings up and down the picture for ten seconds.

The line PLL is a look, not a model: the first lines after the rolled source's own
vertical interval are thrown sideways by up to 3% of the width, scaled by the roll,
which is the tear a real monitor showed at the seam.

Crosstalk of a rolled source is *not* rolled: the leak reads the other picture at
the pixel's own row.

---

## Crosstalk

**Crosstalk** (0 by default): how much of the unselected picture leaks through the
open contact's stray capacitance. It's a high-pass, so edges leak and flat areas
don't, and the leak rises 6 dB an octave up to the corner. The value is the leak *at
the corner*: 0.3 means 30% of the other picture's amplitude there, less below,
up to 1.4 times that well above. On a keyed clip the leak follows the selected
picture's own coverage, from v0.2.1: see-through areas stay see-through, and a
half-transparent edge takes the same leak as the opaque picture beside it.
Before, the leak was added at full strength whatever the transparency, so a
keyed clip's empty areas picked up the other picture's edges and its soft edges
brightened.

**Corner** (0.25 to 4 MHz, geometric; 1 MHz by default): the capacitor's corner, in
the video signal's own frequency, converted to cycles across the picture through the
standard's 52 µs active line (1 MHz is 52 cycles per picture width at PAL). Low, the
whole other picture ghosts through; high, only its finest edges. The filter is
realised as up to 80 taps along the line, so the time constant is clamped to 16
output pixels: at 1080p the corner can't go below 0.37 MHz, at 4K 0.73 MHz, and
below 1440 wide the whole range is reachable.

---

## How it works: a raster scanned in time

A video frame doesn't just appear: it's scanned, a line at a time, 64
µs a line at PAL, 18.4 ms for the active field. A relay's events happen in
milliseconds. So each event lands somewhere *in* the picture: the contact breaks at a
line and a pixel along it, flies for a bounce time (fifteen lines of black), makes,
dwells, breaks again, and so on, each flight shorter than the last, until a flight
is under a line and couldn't cut a picture. The plugin builds that schedule on the
CPU, in double precision, in seconds of real elapsed time from the host's clock,
and the shader asks one question per pixel: which line, how far along it, and so
which contact the relay was on when that pixel was scanned. Everything else is a
fetch from one of the two inputs.

The roll is one number per frame: the new source's phase offset times the
closed-form step response of a second-order loop at the frame's time. Once the
envelope is under a ten-millionth of the picture the roll is set to exactly zero, so
the selected picture comes back bit for bit.

Each host frame is treated as one field starting at its own time, with the vertical
interval just before it. The host's frame rate and the standard's field rate aren't
tied together: at 60 fps a PAL scan runs 1.7 ms past the next frame's start, and an
event in that overlap shows at the bottom of one frame and is the next frame's
starting state.

---

## Performance

It's one pass with two texture reads, plus up to 80 reads a pixel when Crosstalk
is on. The worst figures from the offline harness on an Apple M4 Max:

| | at rest, ms/frame | Crosstalk 1, ms/frame | Share of a 60 fps frame |
|---|---|---|---|
| 1280×720 | 0.026 | 0.026 | 0.2% |
| 1920×1080 | 0.039 | 0.047 | 0.3% |
| 2560×1440 | 0.051 | 0.086 | 0.5% |
| 3840×2160 | 0.109 | 0.127 | 0.8% |

At this size the measurement itself costs about as much as the work, so take the
ceiling, not the average. The relay's schedule is built on the CPU once per switch
and costs nothing worth measuring.

I haven't timed it inside Resolume.

---

## If it looks wrong

**Only one of the two pictures shows, whatever I do.** The fader is on one side of
the hysteresis. In Resolume the fader is the layer's opacity, not a slider in the
mixer's panel; and it has to go *past* 0.7 or 0.3, not to them.

**There's no Opacity slider, or moving it does nothing.** From v0.2.1 Resolume
doesn't show it, because it's the first control, and Resolume drives Opacity
itself, from the layer's opacity fader or a transition. Before v0.2.1 the slider
was there and Resolume overrode it. Use the layer's fader.

**The cut looks like a plain cut.** At the defaults it nearly is: a 1 ms bounce with
Restitution 0.45 is a couple of black bands fifteen lines high on one frame, and a
roll of a quarter of the picture that settles in half a second. Raise Bounce Time
and Restitution for the bands, lower Damping and raise Lock Time for the roll, and
raise Crosstalk for the ghost.

**The bands are always in the same place.** With Switch Point Anywhere they land
Operate Time into the scan, from the top; change Operate Time to move them. With
Vert Interval they always start at the top.

**I want NTSC.** Set **Standard** in the Raster group, from v0.2.1. Before v0.2.1
Standard was the mixer's first control, which Arena doesn't show, so Resolume
couldn't reach it. The only visible difference is band height.

**The first cut after the clip starts has no bounce, or its roll stops at once.**
From v0.2.1 it shouldn't: that was the jump when Relay switched to Resolume's
clock a few frames in. If you still see it, it's a bug worth reporting, with the
host and version.

**Crosstalk shows in the transparent part of a keyed clip, or its soft edges
glow.** From v0.2.1 it shouldn't: the leak follows the picture's own coverage.

**The mixer does nothing at all.** A shader that fails to compile looks just
like that. (Before v0.2.1 it could also draw nothing, or draw added to or
clipped by what was there, when the host left face culling, blending or a
scissor switched on. It now switches those off while it draws, and gives the
host's graphics state back exactly as it found it.) The plugin writes a small log:

```
macOS    ~/Library/Logs/relay/relay.YYYY-MM-DD.log
Windows  %LOCALAPPDATA%\relay\logs\relay.YYYY-MM-DD.log
```

It records the build, the host's name and version and the file it was loaded
from, the GL vendor, renderer and version when it's put on a layer, one line per
switch saying what drove the coil, and an error line if the shader failed to
compile. From v0.2.1 the folder and the file are made with the first line
logged, not when Resolume creates the mixer.

---

## In Resolve and other OpenFX hosts

The OpenFX build is a **transition**, released from v0.2.0 as its own zip for
each platform: `relay-ofx-macos-universal.zip`, `relay-ofx-windows-x86_64.zip`
and `relay-ofx-linux-x86_64.zip`. Put the `Relay.ofx.bundle` from it in the
OpenFX plugin folder and restart the host:

```
macOS    /Library/OFX/Plugins/
Windows  C:\Program Files\Common Files\OFX\Plugins\
Linux    /usr/OFX/Plugins/
```

In DaVinci Resolve it should appear with the OpenFX video transitions, as
**Relay** in the **Stoatworks** group. It has run in Resolve Studio 21.1 on
macOS (more on that below). Drop it on the cut between two clips. The outgoing
clip is A, the incoming clip is B, and the transition's own progress (0 at its start,
1 at its end) does what the layer's opacity fader does in Resolume: it's the
coil voltage. With the defaults the relay pulls in half way through (at the
edit point of a centred transition), so the cut, the bounce and the start of
the roll land there, and over the last 15% of the transition the picture fades
to exactly the incoming clip, so the transition ends on it cleanly.

The controls are Resolume's, with these differences:

- **No Opacity.** The transition's progress is the coil.
- **Pull-in** is how far through the transition the cut happens: **0.5** by
  default here, where Resolume's default is 0.7. 0.7 is a sensible fader
  position, but on a timeline it left the roll running at the end of the
  transition and the picture jumped to the clean clip on the next frame.
  **Drop-out**
  matters only if the progress comes back down (a reversed or keyframed
  transition); then the relay cuts back to the outgoing clip where the progress
  falls to Drop-out. A reversed transition starts on the incoming clip.
- **Select** is a choice, not a switch and a button: **From, then To** (the
  relay rests on the outgoing clip) or **To, then From**.
- **Standard, Switch Point, Select and Genlocked** can't be keyframed. Everything
  else can.
- **Raster comes first**, then Coil. From v0.2.1 the Resolume build puts Coil
  first, because Resolume hides a mixer's first control; no OpenFX host does.
- **Ends** is the transition's own. The picture rolls for about two thirds of a
  second after the cut at the defaults, longer than half a one-second
  transition, and once the transition is over the host shows the incoming clip
  itself. With Ends on **Fade** (the default) the last **End Length** of the
  transition (0.15, up to 0.5) fades from the relay to exactly the incoming
  clip, and the last frame is that clip. **Cut** keeps the relay to the last
  frame, roll and all; make the transition longer or Pull-in lower to see the
  whole re-lock that way.

Every frame is worked out from the transition's progress up to that frame, so
scrubbing, rendering out of order and re-rendering all give the same picture.
A crossing while a frame is being scanned cuts that frame, at the line the scan
had reached. That's one frame sooner than Resolume can show it, because Resolume
reads its fader at the start of each frame.

It runs on the CPU: about 3 ms a frame at 1920×1080 (10 ms with Crosstalk at 1)
on an Apple M4 Max in a test host. The v0.2.0 build has run in DaVinci Resolve
Studio 21.1 on macOS (v0.2.1 changes only crosstalk on clips with transparency),
on the Edit page: a 24-frame transition at 24 fps was the
outgoing clip exactly until the cut at its midpoint, then bounced and rolled,
and its last frame was exactly the incoming clip. It hasn't been in Vegas yet,
so please tell me what you see there, and in Resolve on Windows or Linux. A host
that reports no frame rate is taken as 24 fps.

---

## Known limits

- **Opacity is hidden in Resolume, on purpose.** Arena doesn't show a mixer's
  first control, and the coil voltage is the one control that can stay hidden,
  because Resolume drives it by name, so from v0.2.1 Relay puts Opacity there.
  Before v0.2.1 it was Standard, which Resolume hid (checked with Relay in Arena
  7.27.1 on Windows), so Resolume was always PAL. v0.2.1 in Arena 7.29 on macOS
  hides Opacity, lists the other 21 controls and takes NTSC.
- **The fader is the layer's opacity, or the transition.** In Resolume, Opacity
  can't be set or automated separately. A layer **transition** does drive it (checked in Arena 7.27.1 with v0.1.0: with SW Relay as the transition blend mode, a 2 s transition is one cut at Pull-in on the way up and one at Drop-out on the way down; and on Wipe, another Stoatworks mixer, in Arena 7.29 on macOS). The autopilot triggers clips, which is that case.
- **Nobody has seen its picture inside Resolume.** On macOS, Arena 7.29 has only
  run it under its REST API, which can't show a mixer's picture. In Resolume on
  Windows it has run only on software rendering, and its picture there hasn't
  been captured (v0.2.1 on Windows: Arena 7.27.1 on win-lab (Mesa llvmpipe) lists SW Relay among the layer blend modes with its 21 controls, Opacity hidden, and Standard and Switch Point take the values set). No graphics card but the
  Mac it was built on has run it.
- **The switching frame is one frame.** Nothing in the plugin holds it: the video
  and the browser demo hold it for you, but the plugin doesn't.
- **The dwell, the approach flight, the tear and the settle threshold are model
  constants**, argued in the repository's AGENTS.md; no relay's bounce and no
  monitor's PLL were characterised.
- **A switch during a switch** keeps the old schedule's events before the new
  break and replaces the rest.
- **Output alpha is the selected picture's**, so cutting between an opaque clip and
  a transparent one cuts the transparency too, as a router would. The open contact
  is opaque. From v0.2.1 crosstalk on a keyed picture follows its coverage.
- **No presets**, and none in Resolume's own preset menu yet.
- **The OpenFX transition is barely tried in real hosts.** It has run in DaVinci
  Resolve Studio 21.1 on macOS only. Nothing has been tried in Vegas, Nuke or
  Natron, and the Windows and Linux builds haven't rendered in any host. It
  relies on the host reporting the transition's progress at times other than
  the frame being drawn, which Resolve does; a host that didn't would give a
  plain cut at Pull-in.
- **There's a browser demo** at [relay-demo.stoatworks-labs.com](https://relay-demo.stoatworks-labs.com).
  It's a port to a web page rather than the plugin itself: the shaders run in WebGL2
  and the relay's CPU half is rewritten in JavaScript. The page lists what it
  doesn't reproduce.

---

## About

The last group, **About**, carries a credit line (name, version, licence and
maker) and buttons that open this user guide, the project page, the source on
GitHub and the support page in your browser.

## Reporting something

[github.com/stoatworks-labs/relay/issues](https://github.com/stoatworks-labs/relay/issues).
A screenshot, your Resolume version, the settings, the composition's resolution
and frame rate, and the day's log are usually enough.
