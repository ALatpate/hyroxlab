# Luma's calculations in Blood

A trial of [Blood](https://github.com/anomalyco/blood) 0.0.28, a pre-alpha language. Nothing here is in the app.

- `lib/` holds the calculations: statistics, the Lab's models, repeats from the wrist, beats in the ECG trace, load,
  running, the race simulation and the wind.
- `judge/` runs each beside the Swift original in `Packages/LumaCore` on made-up inputs. An answer counts as the same
  only when every bit is, and the run fails on the first that is not.

`.github/workflows/blood-trial.yml` runs both on Linux and on an Apple-chip Mac, and links the library for iPhone. The
runner can read this repository and nothing else.

What cannot move, as of this version: Home Screen widgets, the Lock Screen card, Siri, Apple Health and Bluetooth, for
which Blood has no bindings. Its iPhone screen kit (`ui.ios`) draws a picture only as an upright rectangle, so the
painted scenes, whose leaves bend and whose animals turn, and the 3D charts have no equivalent in it.
