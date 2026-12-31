#ifndef LUMA_CREATURES_H
#define LUMA_CREATURES_H
#include <stddef.h>
#include <stdint.h>

// The animals of the painted scenes, in the round: a skeleton that walks, sits, flies and swims, and the
// drawing of it into a small picture. No platform code, so that what is checked on a computer is what the
// phone shows. Lengths are the animal's own: Nami stands about two high. x is to the right, y up, z
// towards the reader.

/// A body and its painted skin: read once, and shared by every animal of its kind.
typedef struct lc_model lc_model;
/// One animal.
typedef struct lc_pet lc_pet;

enum {
    LC_STAND = 0, LC_SIT, LC_SLEEP, LC_WAVE, LC_STRETCH, LC_LIFT, LC_DRINK, LC_GLAD, LC_HUG, LC_SHAKE,
    LC_HELD, LC_FALL, LC_PECK, LC_FLY, LC_SNIFF, LC_BEG
};

typedef struct {
    /// Ground covered since the last step.
    float dx, dz;
    /// The way it faces: 0 is towards the reader, a quarter turn is to the right.
    float yaw;
    /// How far off the ground, and how fast that is changing.
    float high, vh;
    int act;
    /// 0 dreamy to 1 all go.
    float pace;
    /// Whether something has its eye, and where that is from its feet.
    int looks;
    float lx, ly, lz;
    /// The wind across the picture, -1 to 1.
    float wind;
    /// 0 on land to 1 afloat.
    float wet;
    /// 0 to 1: how pleased it is.
    float happy;
} lc_drive;

/// Nil when the file is not a body. `skin` is RGBA, `wide` by `wide`, and is copied.
lc_model *lc_model_read(const uint8_t *data, size_t size, const uint8_t *skin, int wide);
void lc_model_free(lc_model *m);
/// How tall it stands, and how far its picture reaches from the middle of its feet.
float lc_model_tall(const lc_model *m);
float lc_model_reach(const lc_model *m);

lc_pet *lc_pet_new(const lc_model *m, uint32_t seed);
void lc_pet_free(lc_pet *p);
void lc_step(lc_pet *p, const lc_drive *d, float dt);
/// Draws it into `out`, `side` by `side`, RGBA with alpha multiplied in, top row first. The middle of its
/// feet is at `cx`, `cy` from the top left, and one of its own lengths is `scale` pixels. `dusk` 0 to 1 is
/// how dark it is.
void lc_draw(lc_pet *p, uint8_t *out, int side, float cx, float cy, float scale, float dusk);
/// For the tests: where a foot is, and whether it is on the ground. False when there is no such foot.
int lc_foot(const lc_pet *p, int i, float *x, float *y, float *z, int *down);
#endif
