<p align="center">
  <img src="docs/luma/hero.webp" alt="Luma on three phones: Today with its firefly, Fuel with its tree and jug, and the Lab's month of heartbeats, in front of gold-leaf sky and painted hills with Nami the fox running past" width="100%">
</p>

<p align="center"><b>Luma turns your WHOOP strap into a painted world that shows how you slept, trained and ate.</b><br>
Everything is worked out on your iPhone. No account, no server, no tracking.</p>

<p align="center">
  <a href="#the-scenes">Scenes</a> &nbsp;|&nbsp;
  <a href="#nami">Nami</a> &nbsp;|&nbsp;
  <a href="#the-lab">Lab</a> &nbsp;|&nbsp;
  <a href="#what-it-does">What it does</a> &nbsp;|&nbsp;
  <a href="#your-data">Your data</a> &nbsp;|&nbsp;
  <a href="#get-it">Get it</a> &nbsp;|&nbsp;
  <a href="#how-it-is-built">How it is built</a> &nbsp;|&nbsp;
  <a href="#credits">Credits</a>
</p>

## The scenes

Every picture is a reading. Glance at it and you know how the day stands; scroll and the numbers are underneath.

<p align="center">
  <img src="docs/luma/today.webp" alt="Today: a firefly against gold leaf, its lantern part full" width="24%">
  <img src="docs/luma/sleep.webp" alt="Sleep: a night sea under a mosaic moon, with an open door onto morning" width="24%">
  <img src="docs/luma/train.webp" alt="Train: a runner on painted hills under a spiral sun" width="24%">
  <img src="docs/luma/fuel.webp" alt="Fuel: a tree of golden fruit beside a jug of blue waves" width="24%">
</p>

- **Today** is a firefly. Its lantern is as full as your recovery, and its four wings turn from night to day as your
  sleep, training, food and water are done.
- **Sleep** is a sea drawn from last night. Troughs are deep sleep, crests are lying awake, and the door is waking up.
- **Train** has a sun that climbs as the week's sessions are done.
- **Fuel** has a jug that fills as you drink.

<img src="docs/luma/grass.webp" alt="Moving picture: Nami runs through long grass on a hill, leaving a trail of flattened blades that slowly rise; a rabbit hops by, and a finger brushes the grass" width="100%">

One wind runs through all of them. It bends the trees, moves the clouds and lifts the water, and after dark the stars come
out. The hills are covered in real grass, thousands of blades on each: every one bends in the gusts and swings back, parts
round paws and fingers, and slowly rises again behind them.

## Nami

<img src="docs/luma/friends.webp" alt="Nami the green fox with a wave for a tail, and fifteen friends: a red panda, a rabbit, an otter, a turtle, a ladybird, two owls, two butterflies, a songbird, a hummingbird, a sea horse, a dragon, a winged horse and a phoenix" width="100%">

Nami is a small fox with a wave for a tail, and lives inside the pictures: roaming the hills, swimming, going to look at
whatever catches its eye, and playing with the friends who pass through. Tap the picture and it comes to see. Nami never speaks
and never nags. If you would rather have the hills to yourself, there is a switch in Settings.

Every one of them is a body in the round with a skeleton of its own, made after the athlete's own pictures of them. They walk on
their own feet, turn to go another way, sit, sleep, swim and shake themselves dry. Ears flop, tails sway and wings beat, and they grow
smaller as they go up the hills.

<p align="center">
  <img src="docs/luma/nami-3d.webp" alt="Moving picture: Nami chases a red panda round a tree, waves, swims, shakes itself dry and hugs a heart, while a rabbit, a turtle and a butterfly go about their day" width="86%">
</p>

## The Lab

Your own numbers, looked at together, as shapes you can turn with a finger.

<p align="center">
  <img src="docs/luma/lab-night.webp" alt="Last night as a point inside a cloud of ordinary nights" width="19%">
  <img src="docs/luma/lab-land.webp" alt="Recovery as a landscape over sleep and strain" width="19%">
  <img src="docs/luma/lab-month.webp" alt="Four weeks of heart rate as mountains and valleys" width="19%">
  <img src="docs/luma/lab-clock.webp" alt="The daily rise and fall of heart rate as a ring" width="19%">
  <img src="docs/luma/lab-race.webp" alt="Four thousand simulated races stacked by finish time" width="19%">
</p>

| | |
|---|---|
| **Last night** | Whether HRV, resting heart rate and breathing sat together the way they usually do for you |
| **Sleep and strain** | What your mornings have been like after nights and days like this one |
| **Your month** | Four weeks of heartbeat, one strip a day |
| **Body clock** | The hours your heart is at its lowest and highest, and whether they are drifting |
| **Race odds** | Your HYROX race run 4,000 times from your own stations and splits |

## What it does

<p align="center">
  <img src="docs/luma/recovery.webp" alt="The Recovery screen" width="24%">
  <img src="docs/luma/sleep-stages.webp" alt="Sleep stages through the night" width="24%">
  <img src="docs/luma/coach.webp" alt="The coach logging lunch and planning the week" width="24%">
  <img src="docs/luma/widgets.webp" alt="Home Screen widgets" width="24%">
</p>

- **Recovery, strain and sleep**, scored on the phone from the strap's own readings, each with what is behind it.
- **HYROX and running**: live sessions with a target for every station, race reports, and a finish time predicted from what
  you have actually done.
- **Workouts made for you**: say how long, what and where, and the coach writes one from your log and how you slept. Fill in
  each set as you go, double-tap the strap to tick it, and see what to lift next time. Or copy one in from pictures.
- **Strength**: photograph the whiteboard, check what was read, and it is logged. Progress is shown per lift and per muscle.
- **Food, water and supplements** by photo, by typing or from a widget.
- **A coach** that knows your log, plans around your week and can undo anything it did. It uses your own Claude key.
- **Live weather**: switch it on and the pictures have the sky you have: rain, settling snow, mist, storms, wind and nightfall.
- **Widgets, a Lock Screen card and Siri** for the things you do every day.
- **Honest gaps.** A missing reading is a dash, a cut-off night says so, and an estimate is called one.

Screens here are the app itself, running on made-up data.

## Your data

Your record stays in a database on your phone. There is no Luma server, no account and no tracking.

The parts that use Claude are off until you add your own key from Anthropic: the coach, reading a photo, the weekly review
and how Nami's nature grows. What each of them needs then goes straight from your phone to Anthropic. The only other thing Luma
looks up by itself is whether a newer build is out. Live weather is off until you switch it on; it sends
[Open-Meteo](https://open-meteo.com/) your area, rounded to about 10 km, and nothing else. [Privacy and security](docs/PRIVACY_SECURITY.md) covers the strap layer
underneath.

Luma is not a medical device and does not diagnose anything.

## Get it

You need an iPhone on iOS 17 or later and a WHOOP 5.0, MG or 4.0 strap of your own.

| | |
|---|---|
| **TestFlight** | Test builds go to invited testers. |
| **Sideload** | Download `Luma.ipa` from [Releases](https://github.com/ALatpate/hyroxlab/releases) and sign it with your own Apple ID through AltStore or SideStore. [Installing on iPhone](docs/IOS.md) |
| **Build it** | `brew install xcodegen && xcodegen generate`, open `Strand.xcodeproj` and run the **NOOPiOS** scheme. [Building](docs/BUILD.md) |

## How it is built

Luma is a layer of its own over [NOOP](https://github.com/ryanbr/noop), which talks to the strap.

| Part | What it is |
|---|---|
| [`Packages/LumaCore`](Packages/LumaCore) | The thinking: recovery reads, load, race model, training log, food, Nami's nature. Plain Swift that is tested without a phone. |
| [`Engine`](Engine) | Those same calculations in [Blood](https://github.com/anomalyco/blood), a new language, held to the same answer as the Swift bit for bit. The app asks this first and keeps the Swift as its backup. |
| [`Packages/LumaUI`](Packages/LumaUI) | Every screen, the painted scenes and the charts, in SwiftUI. |
| [`StrandiOS/Luma`](StrandiOS/Luma) | The bridge from those screens to the strap, the database and Apple Health. |
| [`LumaGallery`](LumaGallery) | A small app that shows every screen over made-up data, used to take the pictures on this page. |
| [`Packages/WhoopProtocol`](Packages/WhoopProtocol), [`WhoopStore`](Packages/WhoopStore), [`StrandAnalytics`](Packages/StrandAnalytics) | NOOP's strap layer: Bluetooth, storage and scoring. Unchanged here. |

[docs/LUMA.md](docs/LUMA.md) is the full guide: the layout, the rules every screen keeps to, and how a build is checked.
[AGENTS.md](AGENTS.md) and [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md) cover working on the repository.

## Credits

Luma would not exist without **[NOOP](https://github.com/ryanbr/noop)** and the people behind it, who worked out how to talk to
the strap and gave it away. This repository is a fork of it: [its own page is kept here](docs/NOOP.md), with the macOS and Android
apps, and everyone whose work it stands on is named in [ATTRIBUTION.md](ATTRIBUTION.md).

The painted world is drawn in the manner of Hokusai, Gustav Klimt, Grant Wood and René Magritte. The lettering is
[Federo](https://fonts.google.com/specimen/Federo), under the SIL Open Font License.

Luma and NOOP are independent and unofficial. They are not affiliated with, endorsed by or connected to WHOOP, Inc., whose name
is used only to say which strap they work with. The same goes for HYROX. See [DISCLAIMER.md](DISCLAIMER.md).

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE): free to use, change and share for anything that is not commercial.
Required Notice: Copyright 2026 NoopApp.
