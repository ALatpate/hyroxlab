#include "lc.h"

// Reading a body, and making an animal of it.

typedef struct { const uint8_t *p, *end; int bad; } reader;
static void take(reader *r, void *to, size_t n) { if ((size_t)(r->end - r->p) < n) { r->bad = 1; memset(to, 0, n); return; } memcpy(to, r->p, n); r->p += n; }
/// A number no body has any use for is not a number.
static float f32(reader *r) { float f; take(r, &f, 4); return isfinite(f) && fabsf(f) < 2000 ? f : 0; }
static int i16(reader *r) { int16_t v; take(r, &v, 2); return v; }
static int u16(reader *r) { uint16_t v; take(r, &v, 2); return v; }
static int u8(reader *r) { uint8_t v; take(r, &v, 1); return v; }
static int i8(reader *r) { int8_t v; take(r, &v, 1); return v; }
static v3 at16(reader *r) { float x = i16(r) / 6000.0f, y = i16(r) / 6000.0f, z = i16(r) / 6000.0f; return V(x, y, z); }
static v3 dir8(reader *r) { float x = i8(r), y = i8(r), z = i8(r); return nrm(V(x, y, z)); }

lc_model *lc_model_read(const uint8_t *data, size_t size, const uint8_t *skin, int wide) {
    reader r = {data, data + size, 0};
    char magic[4]; take(&r, magic, 4);
    if (r.bad || memcmp(magic, "LCR1", 4) || wide < 16 || wide > 4096 || (wide & (wide - 1))) return NULL;
    lc_model *m = calloc(1, sizeof *m);
    if (!m) return NULL;
    m->nb = u16(&r); m->nv = u16(&r); m->nt = u16(&r); m->nh = u16(&r); m->plan = u16(&r); (void)u16(&r);
    if (r.bad || m->nb < 1 || m->nb > MAXB || m->nv < 3 || m->nt < 1) { free(m); return NULL; }
    for (int i = 0; i < K_COUNT; i++) m->k[i] = clampf(f32(&r), -20, 20);
    m->k[K_TALL] = clampf(m->k[K_TALL], 0.1f, 6); m->k[K_REACH] = clampf(m->k[K_REACH], 0.1f, 8); m->k[K_PERIOD] = clampf(m->k[K_PERIOD], 0.1f, 6);
    m->root = m->spine = m->chest = m->neck = m->head = m->jaw = -1;
    for (int i = 0; i < m->nb; i++) {
        bone *b = &m->b[i];
        b->parent = i16(&r); b->role = u8(&r); b->side = i8(&r); b->step = u8(&r); (void)u8(&r);
        b->at.x = f32(&r); b->at.y = f32(&r); b->at.z = f32(&r); b->tip.x = f32(&r); b->tip.y = f32(&r); b->tip.z = f32(&r);
        b->stiff = clampf(f32(&r), -10, 900); b->damp = clampf(f32(&r), 0, 90); b->fall = clampf(f32(&r), -90, 90); b->blow = clampf(f32(&r), -90, 90);
        float *at[] = {&b->at.x, &b->at.y, &b->at.z, &b->tip.x, &b->tip.y, &b->tip.z};
        for (int k = 0; k < 6; k++) *at[k] = clampf(*at[k], -6, 6);
        if (b->parent >= i || (i > 0 && b->parent < 0)) r.bad = 1;
        switch (b->role) {
            case B_ROOT: m->root = i; break; case B_SPINE: m->spine = i; break; case B_CHEST: m->chest = i; break;
            case B_NECK: m->neck = i; break; case B_HEAD: m->head = i; break; case B_JAW: m->jaw = i; break;
        }
    }
    m->v = calloc((size_t)m->nv, sizeof(vert)); m->t = calloc((size_t)m->nt * 3, 2); m->h = calloc((size_t)m->nh + 1, sizeof(hair));
    if (!m->v || !m->t || !m->h) { lc_model_free(m); return NULL; }
    for (int i = 0; i < m->nv; i++) {
        vert *v = &m->v[i];
        v->at = at16(&r); v->n = dir8(&r); v->mat = (uint8_t)u8(&r);
        v->u = u16(&r) / 65535.0f; v->v = u16(&r) / 65535.0f;
        float all = 0;
        for (int k = 0; k < 4; k++) { v->bi[k] = (uint8_t)u8(&r); if (v->bi[k] >= m->nb) r.bad = 1; }
        for (int k = 0; k < 4; k++) { v->bw[k] = u8(&r); all += v->bw[k]; }
        for (int k = 0; k < 4; k++) v->bw[k] = all > 0 ? v->bw[k] / all : k == 0;
        v->prop = (uint8_t)u8(&r); (void)u8(&r);
    }
    for (int i = 0; i < m->nt * 3; i++) { m->t[i] = (uint16_t)u16(&r); if (m->t[i] >= m->nv) r.bad = 1; }
    for (int i = 0; i < m->nh; i++) {
        hair *h = &m->h[i];
        h->at = at16(&r); h->n = dir8(&r); h->lie = dir8(&r); h->u = u16(&r) / 65535.0f; h->v = u16(&r) / 65535.0f;
        h->bi[0] = (uint8_t)u8(&r); h->bi[1] = (uint8_t)u8(&r); h->w = u8(&r) / 255.0f; h->length = u8(&r) / 1000.0f; h->dice = (uint8_t)u8(&r); (void)u8(&r);
        if (h->bi[0] >= m->nb || h->bi[1] >= m->nb) r.bad = 1;
    }
    if (r.bad || m->root < 0 || m->head < 0) { lc_model_free(m); return NULL; }
    if (m->chest < 0) m->chest = m->root;
    // The skin, and smaller copies of it for when the animal is far away.
    m->wide = wide;
    for (int l = 0, w = wide; l < 4 && w >= 16; l++, w /= 2) {
        uint8_t *s = m->skin[l] = malloc((size_t)w * (size_t)w * 4);
        if (!s) { lc_model_free(m); return NULL; }
        m->levels = l + 1;
        if (l == 0) { memcpy(s, skin, (size_t)w * (size_t)w * 4); continue; }
        const uint8_t *b = m->skin[l - 1]; int bw = w * 2;
        for (int y = 0; y < w; y++) for (int x = 0; x < w; x++) for (int c = 0; c < 4; c++) {
            int a = (y * 2 * bw + x * 2) * 4 + c;
            s[(y * w + x) * 4 + c] = (uint8_t)((b[a] + b[a + 4] + b[a + bw * 4] + b[a + bw * 4 + 4] + 2) / 4);
        }
    }
    return m;
}

void lc_model_free(lc_model *m) {
    if (!m) return;
    free(m->v); free(m->t); free(m->h);
    for (int i = 0; i < 4; i++) free(m->skin[i]);
    free(m);
}
float lc_model_tall(const lc_model *m) { return m->k[K_TALL]; }
float lc_model_reach(const lc_model *m) { return m->k[K_REACH]; }

float lc_dice(lc_pet *p) {
    p->dice ^= p->dice << 13; p->dice ^= p->dice >> 17; p->dice ^= p->dice << 5;
    return (float)(p->dice >> 8) / 16777216.0f;
}

static float apart(const lc_model *m, int a, int b) { return a < 0 || b < 0 ? 0.1f : len(sub(m->b[a].at, m->b[b].at)); }

lc_pet *lc_pet_new(const lc_model *m, uint32_t seed) {
    lc_pet *p = calloc(1, sizeof *p);
    if (!p) return NULL;
    p->m = m; p->dice = seed * 2654435761u | 1u;
    for (int i = 0; i < 6; i++) lc_dice(p);
    p->fresh = 1; p->blinkIn = 1 + lc_dice(p) * 3; p->flickIn = 1 + lc_dice(p) * 3; p->glanceIn = lc_dice(p) * 2; p->flap = lc_dice(p) * 6;
    p->t = lc_dice(p) * 20; p->act = -1;
    for (int i = 0; i < m->nb; i++) { p->q[i].w = 1; p->p[i] = m->b[i].at; }
    for (int i = 0; i < m->nb && p->nlegs < MAXLEG && m->plan == PLAN_LEGS; i++) {
        int hind = m->b[i].role == B_HU;
        if (!hind && m->b[i].role != B_FU) continue;
        leg *l = &p->legs[p->nlegs++];
        l->u = i; l->l = l->m = l->p = -1; l->hind = hind; l->side = m->b[i].side; l->off = m->b[i].stiff;
        for (int at = i, j = i + 1; j < m->nb; j++) if (m->b[j].parent == at) {
            int r = m->b[j].role;
            if (r == B_FL || r == B_HL) l->l = j; else if (r == B_HM) l->m = j; else if (r == B_FP || r == B_HP) l->p = j; else continue;
            at = j;
        }
        if (l->l < 0 || l->p < 0) { p->nlegs--; continue; }
        int base = m->b[i].parent;
        l->home = sub(m->b[l->p].at, m->b[base].at); l->home.y = 0;
        l->l1 = apart(m, l->u, l->l); l->l2 = apart(m, l->l, l->m >= 0 ? l->m : l->p);
    }
    p->sx = malloc((size_t)m->nv * 5 * sizeof(float));
    if (!p->sx) { free(p); return NULL; }
    p->sy = p->sx + m->nv; p->sz = p->sy + m->nv; p->sd = p->sz + m->nv; p->sf = p->sd + m->nv;
    return p;
}

void lc_pet_free(lc_pet *p) { if (p) { free(p->sx); free(p->px); free(p->depth); free(p); } }

int lc_foot(const lc_pet *p, int i, float *x, float *y, float *z, int *down) {
    if (i < 0 || i >= p->nlegs) return 0;
    const leg *l = &p->legs[i];
    *x = l->at.x; *y = l->lift; *z = l->at.z; *down = !l->swings;
    return 1;
}
