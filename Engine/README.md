# The Blood engine

Luma's plain-number calculations in [Blood](https://github.com/anomalyco/blood) 0.0.28, a pre-alpha language.

- `blood/` holds them: statistics, the Lab's models, repeats from the wrist, beats in the ECG trace, load and fitness,
  sleep need, running, the record of the night, the race simulation and the wind.
- `judge/` runs the app's own functions in `Packages/LumaCore` twice over made-up inputs, asked of the engine and of
  Swift. An answer counts as the same only when every bit is, and one that is not fails the run. It also asks from many
  threads at once, and makes one call fail to see that Swift takes over.

**How the app uses it.** Each function in LumaCore asks the engine first and has the same calculation in Swift below.
Swift answers when the engine is not linked in, on iOS before 17.4, when the engine does not pass the check at start
(`LumaEngine.start`), and for good from the first call that is cut short. Settings, Data check says which is in use.

**How it is built.** `.github/workflows/luma-engine.yml` compiles it on a runner that can read this repository and
nothing else, judges it on Linux and on an Apple-chip Mac, runs all of LumaCore's tests with it on, and only then keeps
the iPhone library on the `engine-lib` branch, under the hash of `blood/`. The release build takes the library whose hash
is that of its own sources, and is built without one when there is none.

After changing an export, run `Tools/luma_engine_header.py`. After changing what one answers, change the Swift beside it
in the same commit, and raise the version in `luma.blood` and `Engine.swift` when the two sets no longer fit.

**What stays in Swift.** Text, dates and stored records; the screens and widgets; Apple Health, Siri and the strap's
Bluetooth, for which Blood has no bindings. Its iPhone screen kit draws a picture only as an upright rectangle, so the
painted scenes and the 3D charts have no equivalent in it.
