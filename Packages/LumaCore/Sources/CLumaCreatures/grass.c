#include "lc.h"
#include "luma_grass.h"

typedef struct { float x, y, tall, half, lean, stiff, damp, phase; uint8_t r, g, b; } blade;
struct lc_grass {
    int n; float lx, ly, lw, lh, tall; blade *b;
    /// How far each leans, how fast that changes, how flat it lies, and how it is lit.
    float *a, *v, *p, *lit; float t;
};

static uint32_t word(const uint8_t **p) { const uint8_t *q = *p; *p += 2; return (uint32_t)q[0] | (uint32_t)q[1] << 8; }

lc_grass *lc_grass_read(const uint8_t *d, size_t size) {
    if (size < 14 || memcmp(d, "LGR1", 4)) return NULL;
    const uint8_t *p = d + 4; int n = (int)word(&p);
    if (n < 1 || size < 14 + (size_t)n * 12) return NULL;
    lc_grass *g = calloc(1, sizeof *g); if (!g) return NULL;
    g->n = n; g->lx = word(&p) / 10.0f; g->ly = word(&p) / 10.0f; g->lw = fmaxf(1, word(&p) / 10.0f); g->lh = fmaxf(1, word(&p) / 10.0f);
    g->b = calloc((size_t)n, sizeof(blade)); g->a = calloc((size_t)n * 4, sizeof(float));
    if (!g->b || !g->a) { lc_grass_free(g); return NULL; }
    g->v = g->a + n; g->p = g->v + n; g->lit = g->p + n;
    for (int i = 0; i < n; i++) {
        blade *b = &g->b[i]; b->x = word(&p) / 100.0f; b->y = word(&p) / 100.0f; b->tall = p[0] / 12.0f; b->half = p[1] / 100.0f; b->r = p[2]; b->g = p[3]; b->b = p[4];
        b->lean = (int8_t)p[5] / 100.0f; b->phase = p[7] / 40.0f; b->stiff = 34 + p[6] * 0.42f; b->damp = 2 * 0.17f * sqrtf(b->stiff); p += 8;
        if (i && b->y < b[-1].y) { lc_grass_free(g); return NULL; } // They stand in order, the farthest first.
        if (b->tall > g->tall) g->tall = b->tall;
        g->a[i] = b->lean; g->lit[i] = 1;
    }
    return g;
}
void lc_grass_free(lc_grass *g) { if (g) { free(g->b); free(g->a); free(g); } }
int lc_grass_count(const lc_grass *g) { return g->n; }
void lc_grass_span(const lc_grass *g, float *top, float *bottom, float *tall) { *top = g->b[0].y; *bottom = g->b[g->n - 1].y; *tall = g->tall; }
void lc_grass_blade(const lc_grass *g, int i, float *x, float *y, float *lean, float *flat) { if (i < 0 || i >= g->n) i = 0; *x = g->b[i].x; *y = g->b[i].y; *lean = g->a[i] - g->b[i].lean; *flat = g->p[i]; }

static inline int low(float x) { int i = (int)x; return i - (x < i); }
static inline float knot(int x, int y) { uint32_t h = (uint32_t)x * 374761393u + (uint32_t)y * 668265263u; h = (h ^ (h >> 13)) * 1274126177u; return (float)((h ^ (h >> 16)) & 0xffff) / 65535.0f; }
/// Smooth from place to place: where a gust is, and where it is not.
static inline float patch(float x, float y) {
    int i = low(x), j = low(y); float f = x - i, h = y - j; f = f * f * (3 - 2 * f); h = h * h * (3 - 2 * h);
    float u = knot(i, j) + (knot(i + 1, j) - knot(i, j)) * f, v = knot(i, j + 1) + (knot(i + 1, j + 1) - knot(i, j + 1)) * f; return u + (v - u) * h;
}

void lc_grass_step(lc_grass *g, const lc_weather *w, float dt) {
    if (!(dt > 0)) return;
    dt = fminf(dt, 0.1f); g->t += dt; if (g->t > 3600) g->t -= 3600;
    float t = clampf(w->t, 0, 1e6f), flow = clampf(w->flow, -1e5f, 1e5f), blow = clampf(w->blow, -1.5f, 1.5f); if (!isfinite(w->t)) t = 0; if (!isfinite(w->flow)) flow = 0; if (!isfinite(w->blow)) blow = 0;
    int steps = (int)ceilf(dt * 90); float h = dt / steps, up = 1 - expf(-dt * 20), down = 1 - expf(-dt * 0.72f);
    lc_tread tr[24]; int nt = 0;
    for (int i = 0; i < w->count && nt < 24; i++) { lc_tread q = w->treads[i]; if (isfinite(q.x + q.y + q.wide + q.deep + q.vx + q.weight) && q.weight > 0 && q.wide > 0.1f && q.deep > 0.1f) { q.weight = fminf(1, q.weight); q.vx = clampf(q.vx, -400, 400); tr[nt++] = q; } }
    for (int i = 0; i < g->n; i++) {
        const blade *b = &g->b[i]; float wind = 0;
        if (w->winds > 1) { float f = clampf(b->x / 390 * (w->winds - 1), 0, w->winds - 1.001f); int k = (int)f; wind = w->wind[k] + (w->wind[k + 1] - w->wind[k]) * (f - k); wind = isfinite(wind) ? clampf(wind, -2, 2) : 0; }
        // Gusts run over the hills in patches, and each blade shivers in its own time.
        float gust = patch(b->x / 44 - flow * 1.15f, b->y / 17 + 3), fine = patch(b->x / 13 - flow * 3.1f, b->y / 7 + 40);
        float want = b->lean + wind * (0.22f + 0.95f * gust * gust + 0.28f * (fine - 0.5f)) + fabsf(wind) * 0.09f * sinf(g->t * (6.5f + b->phase * 0.35f) + b->phase * 7), press = 0, kick = 0;
        for (int j = 0; j < nt; j++) {
            const lc_tread *q = &tr[j]; float dx = (b->x - q->x) / q->wide, dy = (b->y - q->y) / q->deep; if (dx > 1.6f || dx < -1.6f || dy > 1.6f || dy < -1.6f) continue;
            float d = sqrtf(dx * dx + dy * dy); if (d > 1.6f) continue;
            // Right under it, flat; beside it, pushed away; and drawn along the way it goes.
            float near = clampf(1.6f - d, 0, 1) * q->weight, under = clampf(1.25f - d, 0, 1) / 1.25f * q->weight;
            press = fmaxf(press, under * 1.15f); kick += (dx < 0 ? -1.0f : 1.0f) * near * (0.35f + 0.65f * fminf(1, fabsf(dx) * 2)) * 0.95f + clampf(q->vx / 120, -1, 1) * near * 0.95f;
        }
        press = fminf(1, press); g->p[i] += (press - g->p[i]) * (press > g->p[i] ? up : down);
        want += clampf(kick, -1.3f, 1.3f);
        for (int s = 0; s < steps; s++) { g->v[i] += ((want - g->a[i]) * b->stiff - g->v[i] * b->damp) * h; g->a[i] += g->v[i] * h; }
        if (g->a[i] > 1.4f) { g->a[i] = 1.4f; g->v[i] *= -0.2f; } else if (g->a[i] < -1.4f) { g->a[i] = -1.4f; g->v[i] *= -0.2f; }
        // The same light as falls on the painted land: bands of wind, and now and then a cloud's shadow.
        float px = (b->x - g->lx) / g->lw, py = 1 - (b->y - g->ly) / g->lh, band = sinf(px * 9 + py * 5 - flow * 1.7f + 1.2f * sinf(py * 8 + t * 0.35f)), shade = sinf(px * 3 - flow * 0.32f + 1.3f * sinf(py * 2.2f + 0.7f));
        g->lit[i] = 1 + (0.05f + 0.17f * fabsf(blow)) * smooth(0.45f, 1, band) - 0.20f * smooth(0.30f, 0.95f, shade);
    }
}

static inline void dot_(uint8_t *q, float cover, const int *c) {
    int k = (int)(cover * 256); if (k > 256) k = 256; int o = 256 - k;
    q[0] = (uint8_t)((q[0] * o + c[0] * k) >> 8); q[1] = (uint8_t)((q[1] * o + c[1] * k) >> 8); q[2] = (uint8_t)((q[2] * o + c[2] * k) >> 8); q[3] = (uint8_t)((q[3] * o + 255 * k + 128) >> 8);
}
/// Near enough, for angles up to a right one.
static inline float sin_(float a) { float q = a * a; return a * (1 - q * (0.1666f - q * 0.0081f)); }
static inline float cos_(float a) { float q = a * a; return 1 - q * (0.5f - q * (0.04160f - q * 0.00128f)); }

void lc_grass_draw(const lc_grass *g, uint8_t *out, int wide, int high, float scale, float top, float from, float to) {
    if (wide < 1 || high < 1 || wide > 4096 || high > 4096) return;
    memset(out, 0, (size_t)wide * (size_t)high * 4);
    if (!(scale > 0) || !(scale < 20) || !(fabsf(top) < 1e4f)) return;
    // The first that stands low enough.
    int lo = 0, hi = g->n; while (lo < hi) { int m = (lo + hi) / 2; if (g->b[m].y < from) lo = m + 1; else hi = m; }
    for (int i = lo; i < g->n && g->b[i].y < to; i++) {
        const blade *b = &g->b[i]; float a = g->a[i], p = g->p[i], l = b->tall * scale; int parts = l < 8 ? 3 : l < 18 ? 4 : 6; l /= parts; float x = b->x * scale, y = (b->y - top) * scale, half = b->half * scale;
        // Pressed flat it lies the way it was pushed.
        float flat = a + (a < 0 ? -1 : 1) * p * 1.15f; if (flat > 1.52f) flat = 1.52f; if (flat < -1.52f) flat = -1.52f;
        // Leaning towards the light it shines, the way a field does in the wind; trodden it is dull.
        float shine = g->lit[i] * (1 + 0.20f * clampf(a, -0.4f, 1)) * (1 - 0.16f * p), sa = 0, ca = 1;
        for (int k = 0; k < parts; k++) {
            float s = (k + 0.5f) / parts, at = clampf(flat * (0.25f + 0.95f * s), -1.56f, 1.56f); sa = sin_(at); ca = cos_(at);
            float x2 = x + sa * l, y2 = y - ca * l, w0 = half * (1 - 0.82f * (float)k / parts), w1 = half * (1 - 0.82f * (float)(k + 1) / parts), tone = shine * (0.70f + 0.46f * s), cb[3] = {b->r * tone, b->g * tone, b->b * tone * (1 - 0.06f * s)}; int c[3] = {cb[0] > 255 ? 255 : (int)cb[0], cb[1] > 255 ? 255 : (int)cb[1], cb[2] > 255 ? 255 : (int)cb[2]};
            float dx = x2 - x, dy = y2 - y;
            if (fabsf(dy) >= fabsf(dx)) { // Up it goes, a row at a time.
                float ya = fminf(y, y2), yb = fmaxf(y, y2); int r0 = low(ya), r1 = low(yb);
                for (int r = r0 < 0 ? 0 : r0; r <= r1 && r < high; r++) {
                    float u0 = fmaxf(ya, (float)r), u1 = fminf(yb, r + 1.0f), part = u1 - u0; if (part <= 0) continue;
                    float f = ((u0 + u1) / 2 - y) / dy, cx = x + dx * f, w = w0 + (w1 - w0) * f; int c0 = low(cx - w), c1 = low(cx + w);
                    for (int q = c0 < 0 ? 0 : c0; q <= c1 && q < wide; q++) { float in = fminf(cx + w, q + 1.0f) - fmaxf(cx - w, (float)q); if (in > 0) dot_(out + ((size_t)r * wide + q) * 4, in * part, c); }
                }
            } else {
                float xa = fminf(x, x2), xb = fmaxf(x, x2); int q0 = low(xa), q1 = low(xb);
                for (int q = q0 < 0 ? 0 : q0; q <= q1 && q < wide; q++) {
                    float u0 = fmaxf(xa, (float)q), u1 = fminf(xb, q + 1.0f), part = u1 - u0; if (part <= 0) continue;
                    float f = ((u0 + u1) / 2 - x) / dx, cy = y + dy * f, w = w0 + (w1 - w0) * f; int r0 = low(cy - w), r1 = low(cy + w);
                    for (int r = r0 < 0 ? 0 : r0; r <= r1 && r < high; r++) { float in = fminf(cy + w, r + 1.0f) - fmaxf(cy - w, (float)r); if (in > 0) dot_(out + ((size_t)r * wide + q) * 4, in * part, c); }
                }
            }
            x = x2; y = y2;
        }
    }
}
