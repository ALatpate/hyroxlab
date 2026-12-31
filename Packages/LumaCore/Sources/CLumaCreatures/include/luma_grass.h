#ifndef LUMA_GRASS_H
#define LUMA_GRASS_H
#include <stddef.h>
#include <stdint.h>

// The grass on the painted hills. Every blade is a weight on a spring of its own stiffness: the wind leans on
// it, feet press it down and push it aside, and it comes back, a little too far at first. Positions are the
// picture's own: 390 wide, y downwards.

typedef struct lc_grass lc_grass;

/// Something that moves through it: a body, a paw or a finger.
typedef struct {
    float x, y;
    /// How far it reaches to each side, and up and down the picture.
    float wide, deep;
    /// How fast it goes across the picture, and how hard it presses, 0 to 1.
    float vx, weight;
} lc_tread;

typedef struct {
    /// The wind at evenly spaced places from the left of the picture to the right, -1 to 1.
    const float *wind; int winds;
    const lc_tread *treads; int count;
    /// Seconds, how far the wind has travelled, and the wind in the middle: what the land under it is lit by.
    float t, flow, blow;
} lc_weather;

/// Nil when the file is not a meadow. `seed` makes no two evenings alike.
lc_grass *lc_grass_read(const uint8_t *data, size_t size);
void lc_grass_free(lc_grass *g);
int lc_grass_count(const lc_grass *g);
/// The heights in the picture its first and its last blade stand at, and the tallest blade.
void lc_grass_span(const lc_grass *g, float *top, float *bottom, float *tall);
void lc_grass_step(lc_grass *g, const lc_weather *w, float dt);
/// Draws the blades that stand from `from` down to `to` into `out`, RGBA with alpha multiplied in and the top row
/// first: `wide` by `high` pixels, `scale` to one of the picture's, its top edge at `top`.
void lc_grass_draw(const lc_grass *g, uint8_t *out, int wide, int high, float scale, float top, float from, float to);
/// For the tests: how far a blade leans, and how flat it lies.
void lc_grass_blade(const lc_grass *g, int i, float *x, float *y, float *lean, float *flat);
#endif
