#ifndef LC_INNER_H
#define LC_INNER_H
#include "luma_creatures.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

typedef struct { float x, y, z; } v3;
typedef struct { float w, x, y, z; } qt;
typedef struct { float m[12]; } m34;

static inline v3 V(float x, float y, float z) { v3 r = {x, y, z}; return r; }
static inline v3 add(v3 a, v3 b) { return V(a.x + b.x, a.y + b.y, a.z + b.z); }
static inline v3 sub(v3 a, v3 b) { return V(a.x - b.x, a.y - b.y, a.z - b.z); }
static inline v3 mul(v3 a, float k) { return V(a.x * k, a.y * k, a.z * k); }
static inline v3 mad(v3 a, v3 b, float k) { return V(a.x + b.x * k, a.y + b.y * k, a.z + b.z * k); }
static inline float dot(v3 a, v3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static inline v3 cross(v3 a, v3 b) { return V(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x); }
static inline float len(v3 a) { return sqrtf(dot(a, a)); }
static inline v3 nrm(v3 a) { float l = len(a); return l > 1e-7f ? mul(a, 1 / l) : V(0, 1, 0); }
static inline v3 mix3(v3 a, v3 b, float t) { return mad(a, sub(b, a), t); }
static inline float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static inline float lerp(float a, float b, float t) { return a + (b - a) * t; }
static inline float smooth(float a, float b, float x) { x = clampf((x - a) / (b - a), 0, 1); return x * x * (3 - 2 * x); }
static inline float wrapf(float a) { return atan2f(sinf(a), cosf(a)); }
static inline float to(float a, float b, float up, float down) { float d = b - a; return a + (d > up ? up : d < -down ? -down : d); }

static inline qt qmul(qt a, qt b) {
    qt r = {a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z, a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x, a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w};
    return r;
}
static inline qt qinv(qt a) { qt r = {a.w, -a.x, -a.y, -a.z}; return r; }
static inline v3 rot(qt q, v3 v) {
    v3 u = V(q.x, q.y, q.z), t = mul(cross(u, v), 2);
    return add(add(v, mul(t, q.w)), cross(u, t));
}
static inline qt qax(float x, float y, float z, float a) { float s = sinf(a / 2); qt r = {cosf(a / 2), x * s, y * s, z * s}; return r; }
/// Turned about y, then nodded about x, then tipped about z.
static inline qt qeul(float pitch, float yaw, float roll) { return qmul(qmul(qax(0, 1, 0, yaw), qax(1, 0, 0, pitch)), qax(0, 0, 1, roll)); }
static inline qt qnorm(qt q) { float l = sqrtf(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z); l = l > 1e-9f ? 1 / l : 0; qt r = {q.w * l, q.x * l, q.y * l, q.z * l}; if (l == 0) r.w = 1; return r; }
static inline qt qmix(qt a, qt b, float t) {
    float d = a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z, s = d < 0 ? -1.0f : 1.0f;
    qt r = {lerp(a.w, b.w * s, t), lerp(a.x, b.x * s, t), lerp(a.y, b.y * s, t), lerp(a.z, b.z * s, t)};
    return qnorm(r);
}
/// The shortest turn that takes one direction to another.
static inline qt qfrom(v3 a, v3 b) {
    v3 c = cross(a, b); float d = dot(a, b);
    if (d < -0.9999f) { v3 o = fabsf(a.x) < 0.8f ? cross(a, V(1, 0, 0)) : cross(a, V(0, 0, 1)); o = nrm(o); qt r = {0, o.x, o.y, o.z}; return r; }
    qt r = {1 + d, c.x, c.y, c.z}; return qnorm(r);
}
/// The turn that takes the axes to three given ones.
static inline qt qaxes(v3 x, v3 y, v3 z) {
    float t = x.x + y.y + z.z; qt q;
    if (t > 0) { float s = sqrtf(t + 1) * 2; q.w = s / 4; q.x = (y.z - z.y) / s; q.y = (z.x - x.z) / s; q.z = (x.y - y.x) / s; }
    else if (x.x > y.y && x.x > z.z) { float s = sqrtf(1 + x.x - y.y - z.z) * 2; q.w = (y.z - z.y) / s; q.x = s / 4; q.y = (y.x + x.y) / s; q.z = (z.x + x.z) / s; }
    else if (y.y > z.z) { float s = sqrtf(1 + y.y - x.x - z.z) * 2; q.w = (z.x - x.z) / s; q.x = (y.x + x.y) / s; q.y = s / 4; q.z = (z.y + y.z) / s; }
    else { float s = sqrtf(1 + z.z - x.x - y.y) * 2; q.w = (x.y - y.x) / s; q.x = (z.x + x.z) / s; q.y = (z.y + y.z) / s; q.z = s / 4; }
    return qnorm(q);
}
/// The same turn seen in a mirror that swaps left and right.
static inline qt qmirror(qt q) { qt r = {q.w, q.x, -q.y, -q.z}; return r; }

// What each bone is for. Anything rigid just goes where its parent goes.
enum {
    B_FIX = 0, B_ROOT = 1, B_SPINE = 2, B_CHEST = 3, B_NECK = 4, B_HEAD = 5, B_JAW = 6,
    B_FU = 10, B_FL = 11, B_FP = 12, B_HU = 14, B_HL = 15, B_HM = 16, B_HP = 17, B_LEG = 18,
    B_WING = 20, B_WING1 = 21, B_WING2 = 22, B_HIND = 23,
    B_TAIL = 30, B_EAR = 31, B_HAIR = 32, B_HOLD = 33
};
/// How a body gets about: on four legs or more, or carried by wings, fins or the air.
enum { PLAN_LEGS = 0, PLAN_WINGS = 1 };
// The numbers that make one kind of animal move unlike another.
enum {
    K_TALL = 0, K_REACH, K_HOP, K_PERIOD, K_WADDLE, K_WAG, K_WAGRATE, K_FLAP, K_AMP, K_LEAN, K_FOLD, K_UPRIGHT,
    K_INK_R, K_INK_G, K_INK_B, K_IRIS_R, K_IRIS_G, K_IRIS_B, K_EYEDARK, K_SHY, K_GLIDE, K_BUTTERFLY, K_SITLOW, K_SWAY,
    K_COUNT = 32
};
// What a surface is.
enum { M_SKIN = 0, M_EYE = 1, M_MOUTH = 2, M_GLOSS = 3, M_THIN = 4, M_GLOW = 5 };
// What is only there now and then.
enum { P_ALWAYS = 0, P_WEIGHTS = 1, P_HEART = 2, P_SNACK = 3 };

#define MAXB 96
#define MAXLEG 6

typedef struct { int parent, role, side, step; v3 at, tip; float stiff, damp, fall, blow; } bone;
typedef struct { v3 at, n; float u, v; uint8_t bi[4]; float bw[4]; uint8_t mat, prop; } vert;
typedef struct { v3 at, n, lie; float u, v; uint8_t bi[2]; float w, length; uint8_t dice; } hair;

struct lc_model {
    int nb, nv, nt, nh, plan;
    float k[K_COUNT];
    bone b[MAXB];
    vert *v; uint16_t *t; hair *h;
    int wide; uint8_t *skin[4]; int levels;
    int root, spine, chest, neck, head, jaw;
};

typedef struct {
    int u, l, m, p, hind; float side, off; v3 home; float l1, l2;
    v3 at, from; int swings; float began, k, lift;
} leg;

struct lc_pet {
    const lc_model *m;
    qt q[MAXB]; v3 p[MAXB]; m34 mat[MAXB];
    v3 tip[MAXB], vel[MAXB];
    leg legs[MAXLEG]; int nlegs;
    v3 pos, hip, lastPos, moved;
    float yaw, turn, speed, clock, t, along;
    // How far it is into each way of holding itself.
    float sit, lie, up, bow, wave, sniff, glad, wet, air, held, lift, hug, open, shake;
    float headYaw, headPitch, blink, blinkIn, blinkAgain, flick[2], flickIn, glanceIn, glanceYaw, glancePitch, flap, beat, gazeX, gazeY, mouth;
    float vh, pitch, wind, high, landing;
    int act; float seen;
    uint32_t dice; int fresh;
    // Drawing.
    float *sx, *sy, *sz, *sd, *sf; uint8_t *px; float *depth; int side;
};

float lc_dice(lc_pet *p);
#endif
