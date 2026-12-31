# The animals

Nami and her fifteen friends as bodies in the round. Each is described in `animals.py` as rounded shapes on a skeleton
with a rule for its colours; `kit.py` melts the shapes into one skin, thins it, unwraps it, paints it and lays its fur.
Wings, shells and ears carry the athlete's own drawings, cut out along their edges.

What moves and draws them is `Packages/LumaCore/Sources/CLumaCreatures`, plain C with nothing of the phone in it, so
what is filmed on a computer is what the phone shows, pixel for pixel.

```
pip install numpy numba scipy scikit-image pillow xatlas fast_simplification
LUMA_SHEETS=<folder> python3 animals.py ../../Packages/LumaUI/Sources/LumaUI/Creatures [names]
```

`LUMA_SHEETS` holds the three sheets of drawings as `sheet0.png` to `sheet2.png`. They are not in the repository; the
finished bodies are.

The grass on the painted hills is sown from the paint itself, into `name.lgr`, one short record for a blade:

```
python3 meadow.py ../../Packages/LumaUI/Sources/LumaUI/Painted [today train fuel sleep lab]
```

- `look.py` runs the C code from Python: `Pet(folder, name)`, `.step(...)`, `.draw(...)`; and `Meadow(folder, name)` for the grass.
- `stage.py` films animals in a painted scene (needs `ffmpeg`).
- Each animal is two files: `name.lcr`, its body, read by `lc_model_read` in `body.c`, and `name.webp`, its skin.
