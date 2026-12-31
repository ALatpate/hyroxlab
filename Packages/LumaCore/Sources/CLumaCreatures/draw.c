#include "lc.h"

// Drawing one. Twice as fine as it is shown, then brought down, so that edges are smooth. The light is the
// scenes' own: from the upper left, in three soft tones like a wood-block print, with a line of ink round it.

#define NOD 0.42f            // How far the reader looks down on it.
#define PI_ 3.14159265f

typedef struct { float mr, mg, mb, ar, ag, ab; } tone;
typedef struct {
    lc_pet *p; const lc_model *m; int w; int x0, y0, x1, y1;
    const uint8_t *skin; int sw;
    tone tones[33][9];
    float shut, gazeX, gazeY, glad, mouth, dim[3];
} pen;

static float smoothf(float a, float b, float x) { return smooth(a, b, x); }

static void tones(pen *c, float dusk) {
    c->dim[0] = 1 - 0.40f * dusk; c->dim[1] = 1 - 0.30f * dusk; c->dim[2] = 1 - 0.06f * dusk;
    for (int i = 0; i <= 32; i++) for (int j = 0; j <= 8; j++) {
        float d = i / 32.0f, f = j / 8.0f, a = smoothf(0.26f, 0.52f, d), b = smoothf(0.62f, 0.86f, d), r = powf(1 - f, 3) * 0.30f * smoothf(0.2f, 0.8f, d);
        float k = clampf(a * 0.85f + 0.15f * d, 0, 1), hi = b * 0.6f; tone *t = &c->tones[i][j];
        float s[3] = {0.54f, 0.60f, 0.72f}, w[3] = {0.05f, 0.045f, 0}, rim[3] = {0.95f, 0.72f, 0.30f}, mu[3], ad[3];
        for (int q = 0; q < 3; q++) { float base = s[q] + (1 - s[q]) * k; mu[q] = (base * (1 - hi) + 1.14f * hi) * c->dim[q]; ad[q] = (w[q] * hi + rim[q] * r) * 255 * c->dim[q]; }
        t->mr = mu[0]; t->mg = mu[1]; t->mb = mu[2]; t->ar = ad[0]; t->ag = ad[1]; t->ab = ad[2];
    }
}

static inline uint8_t byte_(float x) { return (uint8_t)(x < 0 ? 0 : x > 255 ? 255 : x); }

static inline void sample(const pen *c, float u, float v, float *o) {
    float x = u * c->sw - 0.5f, y = v * c->sw - 0.5f; int xi = (int)floorf(x), yi = (int)floorf(y); float fx = x - xi, fy = y - yi;
    if (xi < 0) xi = 0; if (yi < 0) yi = 0; if (xi > c->sw - 2) xi = c->sw - 2; if (yi > c->sw - 2) yi = c->sw - 2;
    const uint8_t *a = c->skin + (yi * c->sw + xi) * 4, *b = a + c->sw * 4;
    float w0 = (1 - fx) * (1 - fy), w1 = fx * (1 - fy), w2 = (1 - fx) * fy, w3 = fx * fy;
    for (int i = 0; i < 3; i++) o[i] = a[i] * w0 + a[i + 4] * w1 + b[i] * w2 + b[i + 4] * w3;
}

/// An eye, painted afresh each time: u and v run from -1 to 1 across it. False where there is none.
static int eye(const pen *c, float u, float v, float side, float *o) {
    const float *k = c->m->k; u *= side;
    float open = 1 - c->shut, x2 = 1 - u * u; if (x2 < 0) x2 = 0;
    float top = 0.82f * sqrtf(fmaxf(0, 1 - powf(u * 0.98f + 0.04f, 2))) + 0.10f * u, bot = -0.82f * sqrtf(x2);
    float lid = lerp(lerp(-0.42f, -0.12f, c->glad) + lerp(-0.18f, 0.42f, c->glad) * x2, top, open), low = lerp(bot, lid - 0.02f, c->shut * 0.98f);
    if (fabsf(u) > 0.98f || v > lid + 0.15f || v < low - 0.07f) return 0;
    float ink[3] = {k[K_INK_R] * 90, k[K_INK_G] * 90, k[K_INK_B] * 90};
    for (int i = 0; i < 3; i++) o[i] = ink[i];
    if (v < low || v > lid || open < 0.08f) return 1;
    float gu = u - c->gazeX * side * 0.15f, gv = v - c->gazeY * 0.15f, r = sqrtf(gu * gu + gv * gv * 0.85f);
    float iris[3] = {k[K_IRIS_R], k[K_IRIS_G], k[K_IRIS_B]}, a = smoothf(-0.55f, 0.45f, gv);
    float white[3] = {252, 245, 230}, dark = k[K_EYEDARK];
    float q = smoothf(0.86f, 0.80f, r), w = smoothf(0.72f, 0.66f, r), e = smoothf(0.46f + 0.24f * dark, 0.38f + 0.24f * dark, r);
    // The light is where the light is, whichever eye it is.
    float g1 = smoothf(0.26f, 0.21f, hypotf(gu * side + 0.25f, gv - 0.30f)), g2 = smoothf(0.12f, 0.09f, hypotf(gu * side - 0.25f, gv + 0.30f)), shade = lerp(0.64f, 1, smoothf(0, 0.24f, lid - v));
    for (int i = 0; i < 3; i++) {
        float x = lerp(white[i], ink[i], q); x = lerp(x, iris[i] * lerp(255, 105, a), w); x = lerp(x, i == 0 ? 14 : 8, e); x = lerp(x, 255, g1); x = lerp(x, 255, g2);
        o[i] = x * shade * c->dim[i];
    }
    return 1;
}

static int mouth(const pen *c, float u, float v, float *o) {
    const float *k = c->m->k; float ax = fabsf(u), smile = 0.30f - 1.36f * ax * (1 - ax) + 0.35f * ax * ax, open = c->mouth, d = fabsf(v - smile);
    int a = (ax < 0.80f && d < 0.10f * (1.1f - ax)) || (ax < 0.05f && v > smile && v < 0.95f);
    float w = 0.46f, bot = smile - open * 1.05f * sqrtf(fmaxf(0, 1 - (ax / w) * (ax / w)));
    for (int i = 0; i < 3; i++) o[i] = k[K_INK_R + i] * 80;
    if (ax < w && v > bot && v < smile && open > 0.05f) {
        float tx = u / 0.33f, ty = (v - (smile - open * 0.95f)) / (0.42f * open + 0.01f), t = tx * tx + ty * ty < 1;
        o[0] = t ? 238 : 118; o[1] = t ? 116 : 22; o[2] = t ? 98 : 22; for (int i = 0; i < 3; i++) o[i] *= c->dim[i]; return 1;
    }
    if (open > 0.05f && ax < w + 0.07f && v < smile && v > bot - 0.10f) return 1;
    return a;
}

typedef struct { float x, y, z, d, f, u, v; } pt;

static void tri(pen *c, pt a, pt b, pt e, int mat, float side, const float *flat) {
    const float far = 20000; // Nothing this far off is in the picture, and nothing that is not a number is anywhere.
    if (!(fabsf(a.x) < far && fabsf(a.y) < far && fabsf(b.x) < far && fabsf(b.y) < far && fabsf(e.x) < far && fabsf(e.y) < far)) return;
    float area = (b.x - a.x) * (e.y - a.y) - (b.y - a.y) * (e.x - a.x);
    if (area > -0.001f && area < 0.001f) return;
    if (area < 0) { pt q = b; b = e; e = q; area = -area; }
    int x0 = (int)floorf(fminf(a.x, fminf(b.x, e.x))), x1 = (int)ceilf(fmaxf(a.x, fmaxf(b.x, e.x))), y0 = (int)floorf(fminf(a.y, fminf(b.y, e.y))), y1 = (int)ceilf(fmaxf(a.y, fmaxf(b.y, e.y)));
    int w = c->w; if (x0 < 0) x0 = 0; if (y0 < 0) y0 = 0; if (x1 > w - 1) x1 = w - 1; if (y1 > w - 1) y1 = w - 1; if (x0 > x1 || y0 > y1) return;
    if (x0 < c->x0) c->x0 = x0; if (y0 < c->y0) c->y0 = y0; if (x1 > c->x1) c->x1 = x1; if (y1 > c->y1) c->y1 = y1;
    float inv = 1 / area, ax = (b.y - e.y) * inv, ay = (e.x - b.x) * inv, bx = (e.y - a.y) * inv, by = (a.x - e.x) * inv;
    float *depth = c->p->depth; uint8_t *px = c->p->px;
    for (int y = y0; y <= y1; y++) {
        float py = y + 0.5f, wa = ax * (x0 + 0.5f - b.x) + ay * (py - b.y), wb = bx * (x0 + 0.5f - e.x) + by * (py - e.y);
        // The first point's share is measured from the far edge, the second's from its own.
        for (int x = x0; x <= x1; x++, wa += ax, wb += bx) {
            float wc = 1 - wa - wb; if (wa < 0 || wb < 0 || wc < 0) continue;
            float z = a.z * wa + b.z * wb + e.z * wc; int i = y * w + x; if (z <= depth[i]) continue;
            float o[3];
            if (flat) { o[0] = flat[0]; o[1] = flat[1]; o[2] = flat[2]; }
            else {
                float u = a.u * wa + b.u * wb + e.u * wc, v = a.v * wa + b.v * wb + e.v * wc;
                if (mat == M_EYE) { if (!eye(c, u * 2 - 1, v * 2 - 1, side, o)) continue; }
                else if (mat == M_MOUTH) { if (!mouth(c, u * 2 - 1, v * 2 - 1, o)) continue; }
                else {
                    sample(c, u, v, o);
                    if (mat != M_GLOW) {
                        float d = a.d * wa + b.d * wb + e.d * wc, f = a.f * wa + b.f * wb + e.f * wc;
                        const tone *t = &c->tones[(int)(clampf(d, 0, 1) * 32 + 0.5f)][(int)(clampf(f, 0, 1) * 8 + 0.5f)];
                        o[0] = o[0] * t->mr + t->ar; o[1] = o[1] * t->mg + t->ag; o[2] = o[2] * t->mb + t->ab;
                        if (mat == M_GLOSS) { float g = smoothf(0.93f, 0.985f, d) * 170; o[0] += g; o[1] += g; o[2] += g; }
                    }
                }
            }
            depth[i] = z; uint8_t *q = px + i * 4; q[0] = byte_(o[0]); q[1] = byte_(o[1]); q[2] = byte_(o[2]); q[3] = 255;
        }
    }
}

static inline v3 carry(const float *m, v3 a) { return V(m[0] * a.x + m[1] * a.y + m[2] * a.z + m[3], m[4] * a.x + m[5] * a.y + m[6] * a.z + m[7], m[8] * a.x + m[9] * a.y + m[10] * a.z + m[11]); }
static inline v3 swing(const float *m, v3 a) { return V(m[0] * a.x + m[1] * a.y + m[2] * a.z, m[4] * a.x + m[5] * a.y + m[6] * a.z, m[8] * a.x + m[9] * a.y + m[10] * a.z); }

void lc_draw(lc_pet *p, uint8_t *out, int side, float cx, float cy, float scale, float dusk) {
    const lc_model *m = p->m; int w = side * 2;
    memset(out, 0, (size_t)side * (size_t)side * 4);
    if (side < 4 || side > 1024 || !(scale > 0) || !(scale < 2000)) return;
    if (p->side != side) {
        free(p->px); free(p->depth); p->px = malloc((size_t)w * (size_t)w * 4); p->depth = malloc((size_t)w * (size_t)w * sizeof(float)); p->side = side;
        if (!p->px || !p->depth) { free(p->px); free(p->depth); p->px = NULL; p->depth = NULL; p->side = 0; return; }
    }
    memset(p->px, 0, (size_t)w * (size_t)w * 4);
    for (int i = 0; i < w * w; i++) p->depth[i] = -1e9f;
    pen c; c.p = p; c.m = m; c.w = w; c.x0 = c.y0 = w; c.x1 = c.y1 = -1;
    tones(&c, clampf(dusk, 0, 1));
    float sc = scale * 2, ox = cx * 2, oy = cy * 2, cp = cosf(NOD), sp = sinf(NOD);
    int level = 0; float tight = m->k[K_REACH] * 2 * sc * 1.1f; for (int s = m->wide; level + 1 < m->levels && s > tight * 1.5f; s /= 2) level++;
    c.skin = m->skin[level]; c.sw = m->wide >> level;
    float shut = p->blink > 0 ? sinf(PI_ * p->blink) * 1.15f : 0; int asleep = p->act == LC_SLEEP && p->lie > 0.4f;
    c.shut = clampf(fmaxf(shut, fmaxf(smooth(0.35f, 0.75f, p->glad), asleep ? 1 : 0)), 0, 1); c.glad = p->glad > 0.5f ? 1 : 0; c.gazeX = p->gazeX; c.gazeY = p->gazeY; c.mouth = p->mouth;
    v3 L = nrm(V(-0.48f, 0.78f, 0.42f)), E = V(0, sp, cp);
    float shown[4] = {1, smooth(0, 0.6f, p->lift), smooth(0.2f, 0.8f, p->hug), smooth(0.4f, 0.9f, p->up) * (p->lift < 0.1f && p->hug < 0.1f)};

    for (int i = 0; i < m->nv; i++) {
        const vert *v = &m->v[i]; v3 a = V(0, 0, 0), n = V(0, 0, 0);
        for (int k = 0; k < 4; k++) { float g = v->bw[k]; if (g <= 0) continue; const float *q = p->mat[v->bi[k]].m; a = mad(a, carry(q, v->at), g); n = mad(n, swing(q, v->n), g); }
        n = nrm(n);
        p->sx[i] = ox + a.x * sc; p->sy[i] = oy - (a.y * cp - a.z * sp) * sc; p->sz[i] = a.z * cp + a.y * sp; p->sd[i] = dot(n, L) * 0.5f + 0.5f; p->sf[i] = dot(n, E);
    }
    // Small dark dabs where feet press the ground.
    if (p->high < 0.02f && p->wet < 0.3f) for (int i = 0; i < p->nlegs; i++) {
        const leg *l = &p->legs[i]; if (l->lift > 0.05f || (!l->hind && p->up > 0.5f)) continue;
        v3 a = sub(l->at, p->pos); float x = ox + a.x * sc, y = oy + a.z * sp * sc, r = 0.12f * m->b[m->chest].at.y / 0.62f * sc; float k[3] = {8, 26, 32};
        pt q[13]; for (int j = 0; j < 12; j++) { float t = j * PI_ / 6; pt e = {x + cosf(t) * r, y + sinf(t) * r * 0.45f, -50, 0, 0, 0, 0}; q[j] = e; } pt o = {x, y, -50, 0, 0, 0, 0};
        for (int j = 0; j < 12; j++) tri(&c, o, q[j], q[(j + 1) % 12], M_SKIN, 1, k);
    }
    for (int i = 0; i < m->nt; i++) {
        int a = m->t[i * 3], b = m->t[i * 3 + 1], e = m->t[i * 3 + 2]; const vert *va = &m->v[a]; int mat = va->mat;
        if (va->prop && shown[va->prop & 3] < 0.3f) continue;
        float area = (p->sx[b] - p->sx[a]) * (p->sy[e] - p->sy[a]) - (p->sy[b] - p->sy[a]) * (p->sx[e] - p->sx[a]);
        if (area >= 0 && mat != M_THIN) continue;
        pt q[3]; int id[3] = {a, b, e};
        for (int j = 0; j < 3; j++) { int k = id[j]; float f = p->sf[k], d = p->sd[k]; if (mat == M_THIN) { if (area >= 0) { d = 1 - d; f = -f; } d = 0.30f + 0.62f * d; f = fmaxf(f, 0.45f); } pt o = {p->sx[k], p->sy[k], p->sz[k], d, f, m->v[k].u, m->v[k].v}; q[j] = o; }
        if (mat == M_EYE || mat == M_MOUTH) for (int j = 0; j < 3; j++) q[j].z += 0.012f;
        tri(&c, q[0], q[1], q[2], mat, va->at.x >= 0 ? 1 : -1, NULL);
    }
    // Hair by hair along the edges, and a few across it, laid the way the fur lies and stirred by the wind.
    float px1 = sc; int each = px1 > 90 ? 1 : px1 > 55 ? 2 : px1 > 34 ? 3 : 0;
    if (each) for (int i = 0; i < m->nh; i++) {
        const hair *h = &m->h[i]; if (h->dice % each) continue;
        const float *ma = p->mat[h->bi[0]].m, *mb = p->mat[h->bi[1]].m; v3 n = nrm(add(mul(swing(ma, h->n), h->w), mul(swing(mb, h->n), 1 - h->w))); float f = dot(n, E);
        if (f < -0.30f || (f > 0.46f && h->dice > 60)) continue;
        v3 a = add(mul(carry(ma, h->at), h->w), mul(carry(mb, h->at), 1 - h->w)), lie = add(mul(swing(ma, h->lie), h->w), mul(swing(mb, h->lie), 1 - h->w));
        float r = h->dice / 255.0f, l = h->length * (0.65f + 0.7f * r), s = sinf(p->t * 4 + a.x * 7 + a.y * 5) * 0.12f + p->wind * 0.35f;
        v3 dir = nrm(add(mad(mul(n, 0.42f), lie, 0.95f), V(s, 0, 0))), tip = mad(a, dir, l); a = mad(a, dir, -l * 0.25f);
        float ax = ox + a.x * sc, ay = oy - (a.y * cp - a.z * sp) * sc, bx = ox + tip.x * sc, by = oy - (tip.y * cp - tip.z * sp) * sc, dx = bx - ax, dy = by - ay, q = sqrtf(dx * dx + dy * dy); if (q < 0.8f) continue;
        float wd = clampf(0.013f * sc, 0.8f, 2.2f) / q, z = a.z * cp + a.y * sp, z2 = tip.z * cp + tip.y * sp, o[3]; sample(&c, h->u, h->v, o);
        const tone *t = &c.tones[(int)(clampf(dot(n, L) * 0.5f + 0.5f, 0, 1) * 32 + 0.5f)][(int)(clampf(f, 0, 1) * 8 + 0.5f)]; float k = 0.86f + 0.30f * r;
        o[0] = clampf((o[0] * t->mr + t->ar) * k, 0, 255); o[1] = clampf((o[1] * t->mg + t->ag) * k, 0, 255); o[2] = clampf((o[2] * t->mb + t->ab) * k, 0, 255);
        pt A = {ax - dy * wd, ay + dx * wd, z + 0.004f, 0, 0, 0, 0}, B = {ax + dy * wd, ay - dx * wd, z + 0.004f, 0, 0, 0, 0}, T = {bx, by, z2 + 0.004f, 0, 0, 0, 0};
        tri(&c, A, B, T, M_SKIN, 1, o);
    }

    // Down to size, with the ink.
    float ink[3] = {m->k[K_INK_R] * 255 * c.dim[0], m->k[K_INK_G] * 255 * c.dim[1], m->k[K_INK_B] * 255 * c.dim[2]}; int thick = sc > 70 ? 2 : 1;
    int x0 = c.x0 - 3, y0 = c.y0 - 3, x1 = c.x1 + 3, y1 = c.y1 + 3; if (x0 < 2) x0 = 2; if (y0 < 2) y0 = 2; if (x1 > w - 3) x1 = w - 3; if (y1 > w - 3) y1 = w - 3;
    float water = p->wet > 0.02f && p->high < 0.02f ? p->wet : 0, surface = oy - 0.02f * sc;
    for (int y = y0 & ~1; y <= y1; y += 2) for (int x = x0 & ~1; x <= x1; x += 2) {
        float r = 0, g = 0, b = 0, a = 0;
        for (int j = 0; j < 4; j++) {
            int xx = x + (j & 1), yy = y + (j >> 1); if (xx < 2 || yy < 2 || xx > w - 3 || yy > w - 3) continue;
            int i = yy * w + xx; const uint8_t *q = p->px + i * 4; float z = p->depth[i], fade = 1;
            // Under the water there is only what shows through it.
            if (water > 0) { float line = surface + sinf(xx * 0.09f + p->t * 3.2f) * 1.6f + (1 - water) * 0.5f * sc; if (yy > line) fade = clampf(1 - (yy - line) / 5, 0.0f, 1) * 0.85f; }
            if (fade <= 0) continue;
            if (q[3]) {
                float over = 0;
                if (z > -40) { float n = p->depth[i - thick], s = p->depth[i + thick], e = p->depth[i - w * thick], o = p->depth[i + w * thick]; float most = fmaxf(fmaxf(n, s), fmaxf(e, o)); over = clampf((most - z - 0.10f) * 7, 0, 0.62f); }
                else { a += 0.42f * fade; r += q[0] * 0.42f * fade; g += q[1] * 0.42f * fade; b += q[2] * 0.42f * fade; continue; }
                r += (q[0] + (ink[0] - q[0]) * over) * fade; g += (q[1] + (ink[1] - q[1]) * over) * fade; b += (q[2] + (ink[2] - q[2]) * over) * fade; a += fade;
            } else {
                int near = 0; for (int k = 1; k <= thick && !near; k++) near = p->depth[i - k] > -40 || p->depth[i + k] > -40 || p->depth[i - w * k] > -40 || p->depth[i + w * k] > -40;
                if (near) { float k = 0.80f * fade; r += ink[0] * k; g += ink[1] * k; b += ink[2] * k; a += k; }
            }
        }
        if (a <= 0) continue;
        uint8_t *o = out + ((y / 2) * side + x / 2) * 4; o[0] = byte_(r / 4 + 0.5f); o[1] = byte_(g / 4 + 0.5f); o[2] = byte_(b / 4 + 0.5f); o[3] = byte_(a * 63.75f + 0.5f);
    }
}
