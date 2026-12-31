#include "lc.h"

// How they move. Feet are put down and stay where they were put; tails, ears, manes and ribbons hang from
// what carries them and are late for everything it does; heads look before the body follows.

#define PI 3.14159265f

static v3 ahead(float yaw) { return V(sinf(yaw), 0, cosf(yaw)); }
static v3 across(float yaw) { return V(cosf(yaw), 0, -sinf(yaw)); }
/// A place `x` to its left and `z` ahead of a spot on the ground.
static v3 beside(float yaw, float x, float z, v3 o) { v3 r = add(o, add(mul(across(yaw), x), mul(ahead(yaw), z))); r.y = 0; return r; }

/// Puts a bone where its parent carries it, turned as asked.
static void set(lc_pet *p, int i, qt q) {
    if (i < 0) return;
    const bone *b = p->m->b; int a = b[i].parent;
    p->q[i] = q;
    if (a >= 0) p->p[i] = add(p->p[a], rot(p->q[a], sub(b[i].at, b[a].at)));
}

/// Turns a bone so that the next one along lies in a given direction.
static qt aim(const lc_pet *p, int i, int next, v3 dir, qt base) {
    v3 r = nrm(sub(p->m->b[next].at, p->m->b[i].at));
    return qmul(base, qfrom(r, rot(qinv(base), nrm(dir))));
}

/// Where the joint between two bones goes, and the end pulled in when it is out of reach.
static v3 bend(v3 a, v3 *b, float l1, float l2, v3 pole) {
    v3 d = sub(*b, a); float l = len(d), most = (l1 + l2) * 0.999f;
    if (l > most) { *b = mad(a, d, most / l); l = most; }
    float least = fabsf(l1 - l2) + 0.02f; if (l < least) l = least;
    v3 u = nrm(d); float c = clampf((l1 * l1 + l * l - l2 * l2) / (2 * l1 * l), -1, 1);
    v3 q = nrm(mad(pole, u, -dot(pole, u)));
    return mad(mad(a, u, l1 * c), q, l1 * sqrtf(1 - c * c));
}

static void shift(lc_pet *p, v3 by) {
    p->pos = add(p->pos, by); p->hip = add(p->hip, by);
    for (int i = 0; i < p->nlegs; i++) { p->legs[i].at = add(p->legs[i].at, by); p->legs[i].from = add(p->legs[i].from, by); }
    for (int i = 0; i < p->m->nb; i++) { p->tip[i] = add(p->tip[i], by); p->p[i] = add(p->p[i], by); }
}

// MARK: Eyes, mouth and where it looks

static void face(lc_pet *p, const lc_drive *d, float dt, v3 eye, float body) {
    const lc_model *m = p->m;
    int bird = m->plan == PLAN_WINGS && m->k[K_BUTTERFLY] < 0.5f;
    float hy = 0, hp = -0.10f;
    p->glanceIn -= dt;
    if (p->glanceIn <= 0) {
        // Round about, and more often than not at whoever is reading.
        p->glanceIn = 1.2f + lc_dice(p) * 3.6f * (1.4f - d->pace);
        float home = wrapf(-body);
        p->glanceYaw = lc_dice(p) < 0.55f ? home + (lc_dice(p) - 0.5f) * 0.5f : (lc_dice(p) - 0.5f) * 1.9f;
        p->glancePitch = -0.13f + (lc_dice(p) - 0.6f) * 0.34f;
    }
    float asleep = p->lie * (d->act == LC_SLEEP);
    if (d->looks) {
        v3 l = sub(V(p->pos.x + d->lx, d->ly, p->pos.z + d->lz), eye);
        hy = clampf(wrapf(atan2f(l.x, l.z) - body), -1.25f, 1.25f); hp = clampf(-0.06f - atan2f(l.y, sqrtf(l.x * l.x + l.z * l.z)), -0.62f, 0.5f);
    } else if (p->speed < 0.5f) { hy = clampf(p->glanceYaw, -1.15f, 1.15f); hp = p->glancePitch; }
    else hy = clampf(p->turn * 0.45f, -0.9f, 0.9f) + clampf(wrapf(-body), -0.35f, 0.35f);
    // A hand on it, or something good: up and leaning.
    hp = lerp(hp, -0.24f, p->glad); hp = lerp(hp, 0.72f, p->sniff);
    hy = lerp(hy, 0.55f, asleep); hp = lerp(hp, 0.30f, asleep);
    p->gazeX += (clampf((hy - p->headYaw) * 1.3f, -1, 1) - p->gazeX) * fminf(1, dt * 14);
    p->gazeY += (clampf(-(hp - p->headPitch) * 1.3f, -1, 1) - p->gazeY) * fminf(1, dt * 14);
    // Birds turn their heads in one quick move and hold still; the rest take their time.
    float quick = bird ? 15 : 5.5f + 4 * d->pace;
    p->headYaw += (hy - p->headYaw) * fminf(1, dt * quick); p->headPitch += (hp - p->headPitch) * fminf(1, dt * quick);
    // Blinks, now and then two together.
    p->blinkIn -= dt;
    if (p->blinkIn <= 0) { p->blink = 1; p->blinkIn = lc_dice(p) < 0.2f ? 0.28f : 1.6f + lc_dice(p) * 4; }
    p->blink = fmaxf(0, p->blink - dt * 5.6f);
    float say = p->speed > 1.2f ? 0.95f : d->act == LC_SLEEP ? 0 : 0.68f + 0.3f * p->glad;
    say += (p->sniff < 0.3f && d->act != LC_SLEEP ? 0.10f : 0) * sinf(p->t * (p->speed > 1 ? 9.0f : 2.6f)); if (p->sniff > 0.3f) say = 0.1f;
    p->mouth += (say - p->mouth) * fminf(1, dt * 6);
}

// MARK: What hangs and trails

static void trail(lc_pet *p, const lc_drive *d, float dt, float go, float run) {
    const lc_model *m = p->m; const bone *b = m->b;
    p->flickIn -= dt;
    if (p->flickIn <= 0) { p->flick[lc_dice(p) < 0.5f] = 1; p->flickIn = 1.2f + lc_dice(p) * 4; }
    p->flick[0] *= expf(-dt * 6); p->flick[1] *= expf(-dt * 6);
    float gait = p->clock * 2 * PI, happy = clampf(d->happy + p->glad * 0.6f, 0, 1), asleep = d->act == LC_SLEEP ? p->lie : 0;
    float stream = m->plan == PLAN_WINGS ? p->t * m->k[K_WAGRATE] : go > 0.5f ? gait : p->t * m->k[K_WAGRATE] * (1 + happy * 2.6f);
    for (int i = 0; i < m->nb; i++) {
        int role = b[i].role; if (role < B_TAIL) continue;
        int a = b[i].parent; float k = b[i].step, s = b[i].side;
        p->p[i] = add(p->p[a], rot(p->q[a], sub(b[i].at, b[a].at)));
        qt e = {1, 0, 0, 0};
        if (role == B_TAIL) {
            float wag = m->k[K_WAG] * (1 + happy * 1.2f) * (1 - 0.8f * asleep), roll = m->k[K_SWAY];
            float yaw = wag * sinf(stream - k * 0.6f) + (0.34f * asleep) + clampf(-p->turn * 0.10f, -0.25f, 0.25f);
            float pitch = roll * sinf(stream * 1.0f - k * 0.75f + 0.8f) + (k < 1 ? -(0.06f * go + 0.40f * run) + 0.10f * p->sit + 0.45f * asleep : 0) + 0.03f * sinf(p->t * 1.6f - k * 0.8f);
            if (p->wet > 0.3f && k < 1) pitch += 0.25f * p->wet;
            e = qeul(pitch * (1 - 0.8f * asleep), yaw * (1 - 0.7f * asleep), yaw * 0.25f);
            if (k < 1 && asleep > 0) e = qmul(e, qax(0, 0, 1, -1.25f * asleep));
        } else if (role == B_EAR) {
            float f = p->flick[s > 0] * sinf(p->t * 34) * 0.30f, listen = d->looks ? 0.10f : 0;
            e = qeul(-0.10f * go - 0.30f * run - 0.34f * asleep - 0.16f * p->glad + listen + 0.03f * sinf(p->t * 1.3f + s) + f * 0.4f, s * f, -s * (0.05f * go + 0.12f * run + 0.22f * asleep + 0.10f * p->glad) + f * 0.4f);
        } else if (role == B_HAIR) e = qeul(0.06f * sinf(p->t * 2.1f - k * 0.8f + s), 0.05f * sinf(p->t * 1.7f - k), 0);
        qt base = qmul(p->q[a], e);
        v3 rest = sub(b[i].tip, b[i].at); float l = len(rest); if (l < 1e-4f) { p->q[i] = base; continue; }
        v3 way = rot(base, mul(rest, 1 / l)), home = mad(p->p[i], way, l);
        if (p->fresh || len(sub(p->tip[i], home)) > l * 6) { p->tip[i] = home; p->vel[i] = V(0, 0, 0); }
        int n = (int)ceilf(dt * 200); if (n < 1) n = 1; if (n > 24) n = 24;
        float h = dt / n;
        v3 air = V(p->wind * b[i].blow * (1 + 0.35f * sinf(p->t * 5.3f + k)), -b[i].fall, 0.25f * p->wind * b[i].blow * sinf(p->t * 2.3f + k * 1.1f));
        for (int j = 0; j < n; j++) {
            v3 f = add(add(mul(sub(home, p->tip[i]), b[i].stiff), mul(p->vel[i], -b[i].damp)), air);
            p->vel[i] = mad(p->vel[i], f, h); p->tip[i] = mad(p->tip[i], p->vel[i], h);
        }
        v3 dir = nrm(sub(p->tip[i], p->p[i])); float c = dot(dir, way), most = role == B_HAIR ? 1.35f : role == B_EAR ? 0.8f : 0.95f;
        if (c < cosf(most)) { // No further than it can bend.
            v3 side = nrm(mad(dir, way, -c)); dir = add(mul(way, cosf(most)), mul(side, sinf(most))); p->vel[i] = mul(p->vel[i], 0.7f);
        }
        p->tip[i] = mad(p->p[i], dir, l);
        p->q[i] = qmul(qfrom(way, dir), base);
    }
}

// MARK: On legs

static void legs(lc_pet *p, const lc_drive *d, float dt) {
    const lc_model *m = p->m; const bone *b = m->b;
    int ci = m->chest, pi = m->root, bug = p->nlegs > 4;
    v3 rc = b[ci].at, rp = b[pi].at;
    float g = rc.y / 0.62f, L = fmaxf(0.05f, rc.z - rp.z), t = p->t, s = p->speed, hop = m->k[K_HOP];
    float u = s / sqrtf(fmaxf(0.1f, g)), go = smooth(0.05f, 0.5f, u), trot = smooth(0.95f, 1.6f, u), run = smooth(2.3f, 3.2f, u);
    if (hop > 0) { trot = go; run = go * 0.55f; }
    if (bug) { trot = 0; run = 0; }
    float S = p->sit * p->sit * (3 - 2 * p->sit), U = p->up * p->up * (3 - 2 * p->up), Lie = p->lie * p->lie * (3 - 2 * p->lie), Bow = p->bow * p->bow * (3 - 2 * p->bow);
    float A = p->air, H = p->held, W = p->wet, high = p->high;
    float l = L * (1 - 0.22f * S - 0.12f * Lie), yaw = p->yaw;

    // The hips follow the shoulders, so the body bends through a turn.
    v3 c0 = mad(p->pos, ahead(yaw), L * 0.5f); c0.y = 0;
    v3 back = sub(c0, p->hip); back.y = 0; if (len(back) < 1e-4f) back = ahead(yaw);
    float by = atan2f(back.x, back.z), crook = clampf(wrapf(yaw - by), -0.62f, 0.62f);
    by = yaw - crook * (1 - 0.6f * S); p->hip = mad(c0, ahead(by), -l);

    // Steps. Walk, trot and run share one clock; pairs of feet slide from four beats to two.
    float per = lerp(lerp(lerp(0.86f, 0.50f, trot), 0.40f, run) * lerp(1.12f, 1, smooth(0, 0.8f, u)), 0.46f, hop) * sqrtf(g) * m->k[K_PERIOD];
    float duty = lerp(lerp(lerp(0.64f, 0.48f, trot), 0.36f, run), 0.40f, hop);
    int free_ = A > 0.5f || H > 0.3f || W > 0.6f, restless = 0, swinging = 0;
    v3 homes[MAXLEG]; float phase[MAXLEG];
    for (int i = 0; i < p->nlegs; i++) {
        leg *q = &p->legs[i];
        float x = q->home.x, z = q->home.z;
        if (q->hind) { z += (0.20f * S + 0.13f * U - 0.02f * Lie) * g; x *= 1 + 0.12f * S + 0.15f * Lie + 0.30f * U; homes[i] = beside(by, x, z, p->hip); }
        else { z += 0.02f * g * S + 0.30f * g * Bow + 0.16f * g * Lie; x *= 1 + 0.08f * S; homes[i] = beside(yaw, x, z, c0); }
        float o = q->off;
        if (!bug) {
            int right = q->side < 0;
            float walk = q->hind ? (right ? 0.5f : 0) : (right ? 0.75f : 0.25f), tr = q->hind ? (right ? 0.5f : 0) : (right ? 1 : 0.5f), rn = q->hind ? (right ? 0.14f : 0) : (right ? 0.74f : 0.62f);
            o = lerp(lerp(walk, tr, trot), rn, run);
            if (hop > 0) o = lerp(o, q->hind ? (right ? 0.45f : 0.42f) : (right ? 0.09f : 0), go * hop);
        }
        phase[i] = o;
        if (len(sub(homes[i], q->at)) > 0.085f * g) restless = 1;
        if (q->swings) swinging = 1;
    }
    if ((u > 0.06f || restless || swinging) && !free_) p->clock += dt / per;
    if (p->clock > 4096) p->clock -= 4096;
    for (int i = 0; i < p->nlegs; i++) {
        leg *q = &p->legs[i];
        float ph = p->clock - phase[i]; ph -= floorf(ph);
        v3 home = homes[i];
        if (free_) { q->at = home; q->from = home; q->swings = 0; q->lift = 0; q->k = 0; continue; }
        int fore_up = !q->hind && U > 0.3f;
        if (fore_up) { q->at = home; q->swings = 0; q->lift = 0; q->k = 0; continue; }
        int swing = ph >= duty && (u > 0.06f || q->swings || len(sub(home, q->at)) > 0.055f * g);
        if (swing) {
            if (!q->swings) { q->swings = 1; q->from = q->at; q->began = ph; }
            float k = clampf((ph - q->began) / fmaxf(0.02f, 1 - q->began), 0, 1), left = (1 - ph) * per, yw = (q->hind ? by : yaw) + p->turn * left * 0.8f, reach = s * per * duty * 0.5f;
            v3 to_ = home; v3 vel = p->moved;
            // Where the ground will be when the foot comes down.
            to_ = mad(to_, vel, left); to_ = mad(to_, s > 0.02f ? mul(vel, 1 / fmaxf(s, 0.02f)) : ahead(yw), reach); to_.y = 0;
            float e = k * k * (3 - 2 * k);
            q->at = mix3(q->from, to_, e);
            q->lift = sinf(PI * powf(k, 0.85f)) * lerp(lerp(lerp(0.085f, 0.13f, trot), 0.17f, run), 0.16f, hop) * g * clampf(0.35f + u, 0.4f, 1) * (bug ? 0.8f : 1); q->k = k;
        } else { q->swings = 0; q->lift *= powf(0.0001f, dt * 6); q->k = 0; }
        // Never left behind.
        v3 far = sub(q->at, home); float f = len(far), most = 0.75f * g + s * per * 0.5f;
        if (f > most) q->at = mad(home, far, most / f);
    }

    // The trunk.
    float c2 = p->clock * 2 * PI, breath = sinf(t * (Lie > 0.5f ? 1.35f : 2.1f)) * (Lie > 0.5f ? 0.012f : 0.006f) * g;
    float bob = go * lerp(0.012f, 0.030f, trot) * (1 - run) * (1 - hop) * g, leap = run * 0.055f * (1 - hop) * g, bound = hop * go * (0.13f + 0.05f * u) * g;
    float dip = p->landing * 0.22f * g, ch = p->clock - floorf(p->clock);
    float cy = rc.y - 0.035f * g * go - 0.045f * g * S - 0.50f * rc.y * Bow - 0.46f * rc.y * Lie - 0.12f * g * p->sniff * (1 - S) + breath - bob * cosf(2 * c2 + 1.2f) + leap * sinf(c2 + 0.4f) + bound * (0.5f + 0.5f * cosf(2 * PI * (ch - 0.86f))) - dip;
    float py = rp.y - 0.035f * g * go - (0.335f + m->k[K_SITLOW]) * g * S + 0.05f * g * Bow - 0.54f * rp.y * Lie + breath - bob * cosf(2 * c2 + 2.6f) + leap * sinf(c2 - 1) + 0.02f * g * p->sniff + bound * (0.5f + 0.5f * cosf(2 * PI * (ch - 0.02f))) - dip * 0.8f;
    // Afloat it lies low and level, nose up.
    float swim = W * (1 - A);
    cy = lerp(cy, rc.y * 0.26f + 0.015f * sinf(t * 3.1f) * g, swim); py = lerp(py, rp.y * 0.12f + 0.015f * sinf(t * 3.1f - 1) * g, swim);
    cy += high; py += high;
    float th0 = atan2f(rc.y - rp.y, L), th = atan2f(cy - py, l);
    // Leaping it points where it is going.
    th += A * (1 - H) * clampf(p->vh * 0.16f, -0.5f, 0.5f);
    float up = lerp(th, 1.12f + 0.03f * sinf(t * 2), U), body = sqrtf(l * l + (cy - py) * (cy - py)); body = lerp(body, L * 0.95f, U);
    v3 P = p->hip; P.y = py; v3 C = add(P, add(mul(ahead(lerp(by, yaw, 0.5f)), cosf(up) * body), V(0, sinf(up) * body, 0)));
    if (U < 0.01f && H < 0.01f && A < 0.01f) { C = c0; C.y = cy; }
    if (H > 0) { // Hanging by the scruff.
        float a2 = 1.30f + p->pitch * 0.5f; v3 C2 = p->pos; C2.y = high + rc.y + 0.32f * g; C2 = mad(C2, ahead(yaw), 0.05f);
        v3 P2 = sub(C2, mul(add(mul(ahead(yaw), cosf(a2)), V(0, sinf(a2), 0)), L)); C = mix3(C, C2, H); P = mix3(P, P2, H); up = lerp(up, a2, H);
    }
    float pitch = -(up - th0), roll = go * (1 - run) * (0.045f + m->k[K_WADDLE]) * sinf(c2 + 0.7f) + 0.05f * Lie + 0.42f * p->shake * sinf(t * 44), sway = 0.05f * go * (1 - trot) * sinf(c2);
    pitch += run * 0.10f * sinf(c2 + 1.2f) * (1 - hop) + hop * go * 0.30f * sinf(2 * PI * (ch - 0.80f));
    qt pq = qeul(pitch * lerp(1.04f, 0.34f, U) - 0.10f * S * (1 - U), by - sway, roll), cq = qeul(pitch * lerp(0.75f, 0.92f, U), yaw + sway, -roll * 0.8f);
    p->q[pi] = pq; p->p[pi] = P;
    // Everything between hips and shoulders curves from one to the other.
    if (m->spine >= 0) { p->q[m->spine] = qmix(pq, cq, 0.5f); p->p[m->spine] = mix3(P, C, 0.5f); p->p[m->spine].y += (0.01f + run * 0.035f * sinf(c2 + 2.2f)) * g - 0.03f * Bow; }
    if (ci != pi) { p->q[ci] = cq; p->p[ci] = C; }

    v3 eye = C; eye.y += 0.5f * g;
    face(p, d, dt, eye, yaw);
    float hy = p->headYaw, hp = p->headPitch, asleep = d->act == LC_SLEEP ? Lie : 0;
    set(p, m->neck, qeul(pitch * 0.3f * (1 - U) + hp * 0.35f + 0.42f * p->sniff + run * 0.12f + 0.95f * asleep + 0.10f * Lie, yaw + hy * 0.42f, 0));
    set(p, m->head, qeul(hp + 0.03f * go * sinf(2 * c2 + 0.4f) + 0.05f * sinf(t * 13) * p->sniff * (d->act == LC_DRINK ? 1.4f : 0.5f) + hop * go * -0.12f * sinf(2 * PI * (ch - 0.80f)), yaw + hy,
                        sinf(t * 0.7f) * 0.03f - hy * 0.08f + p->glad * 0.10f * sinf(t * 2.2f) - 0.10f * p->wave * (sinf(yaw) > 0 ? 1.0f : -1.0f) + 0.16f * asleep + 0.55f * p->shake * sinf(t * 44 - 0.9f)));

    // Legs, from the ground up.
    for (int i = 0; i < p->nlegs; i++) {
        leg *q = &p->legs[i];
        float yw = q->hind ? by : yaw; qt yq = qeul(0, yw, 0); v3 f = ahead(yw), out = mul(across(yw), q->side);
        v3 paw = q->at; paw.y = q->lift + (free_ ? high : 0);
        float curl = q->swings ? sinf(PI * fminf(1, q->k * 1.12f)) : 0;
        set(p, q->u, q->hind ? pq : cq);
        v3 a = p->p[q->u]; float whole = q->l1 + q->l2 + (q->m >= 0 ? 0.14f * g : 0.05f * g);
        // Off the ground: gathered under it going up, reaching for the ground coming down.
        if (A > 0.01f && H < 0.99f) {
            float rise = clampf(p->vh * 0.5f, -1, 1); v3 k = mad(a, f, (q->hind ? -0.26f * rise - 0.02f : 0.20f * rise + 0.06f) * g); k.y = a.y - whole * (0.70f - 0.12f * fabsf(rise));
            paw = mix3(paw, k, A * (1 - H));
        }
        if (H > 0.01f) { v3 k = mad(a, f, 0.05f * sinf(t * 4.5f + i * 1.7f) + (q->hind ? 0.02f : 0.10f)); k.y = a.y - whole * 0.93f; paw = mix3(paw, k, H); }
        if (swim > 0.01f) { v3 k = mad(a, f, 0.14f * g * sinf(t * 7 + i * PI)); k.y = a.y - whole * (0.72f + 0.12f * cosf(t * 7 + i * PI)); paw = mix3(paw, k, swim); }
        if (!q->hind) {
            v3 side = across(yaw), fc = rot(cq, V(0, 0, 1)), uc = rot(cq, V(0, 1, 0)); (void)uc;
            if (U > 0.01f) { // Sitting up, with its hands free.
                v3 rest_ = mad(mad(mad(C, ahead(yaw), 0.30f * g), side, q->side * 0.13f * g), V(0, 1, 0), -0.10f * g + 0.01f * sinf(t * 2 + i));
                v3 hold = mad(mad(mad(C, ahead(yaw), 0.335f * g), side, q->side * (0.075f + 0.075f * p->hug) * g), V(0, 1, 0), (0.035f + 0.02f * sinf(t * 3)) * g);
                float pump = 0.5f - 0.5f * cosf(t * 4.6f); v3 weights = mad(mad(mad(C, ahead(yaw), 0.30f * g), side, q->side * (0.36f + 0.02f * pump) * g), V(0, 1, 0), (-0.10f + 0.34f * pump) * g);
                v3 k = mix3(mix3(rest_, hold, fmaxf(p->hug, m->k[K_UPRIGHT] > 0.5f && p->lift < 0.1f ? 1 : 0)), weights, p->lift);
                paw = mix3(paw, k, U);
            }
            if (p->wave > 0.01f && q->side * sinf(yaw) <= 0.0001f + 0.2f * (q->side > 0)) {
float w = sinf(t * 8.5f) * p->wave; v3 k = mad(mad(mad(C, ahead(yaw), 0.12f * g), side, q->side * (0.56f + 0.06f * w) * g), V(0, 1, 0), (0.17f - 0.10f * w) * g);
                paw = mix3(paw, k, p->wave * p->wave * (3 - 2 * p->wave));
            }
            (void)fc;
            float loose = fmaxf(fmaxf(A, U), fmaxf(p->wave, fmaxf(H, swim)));
            float bk = clampf(dot(sub(a, paw), f), -0.4f, 0.4f); v3 w = paw; w.y += (0.09f * (1 - loose) + curl * 0.05f) * g * (bug ? 0.5f : 1); w = mad(w, f, -(0.035f * (1 - loose) + curl * 0.05f) * g * (bug ? 0 : 1));
            if (!q->swings && bk > 0.08f && loose < 0.5f && !bug) { w.y += (bk - 0.08f) * 0.35f; w = mad(w, f, (bk - 0.08f) * 0.15f); }
            v3 pole = bug ? add(mul(out, 0.6f), V(0, 1, 0)) : add(mul(f, -1), mul(out, 0.25f + 0.5f * loose));
            if (!bug && loose > 0) pole = add(pole, V(0, -0.8f * loose, 0));
            v3 el = bend(a, &w, q->l1, q->l2, pole);
            p->q[q->u] = aim(p, q->u, q->l, sub(el, a), yq); p->p[q->l] = el; p->q[q->l] = aim(p, q->l, q->p, sub(w, el), yq); p->p[q->p] = w;
            qt flat = qmul(yq, qeul(curl * 1.0f + (q->swings || loose > 0.5f ? 0 : clampf((bk - 0.08f) * 1.6f, 0, 0.6f)), 0, 0)), hang = qmul(p->q[q->l], qax(1, 0, 0, 0.5f - 0.9f * p->wave));
            p->q[q->p] = qmix(flat, hang, loose);
        } else {
            float loose = fmaxf(A, fmaxf(H, swim)), bk = clampf(dot(sub(a, paw), f), -0.4f, 0.4f), heel = q->swings ? curl * 0.6f : clampf((bk - 0.02f) * 1.5f, 0, 0.7f);
            heel = lerp(heel, 0.75f, loose);
            v3 ankle = paw; ankle.y += (0.07f + heel * 0.05f) * g * (1 - 0.5f * loose); ankle = mad(ankle, f, -0.045f * g);
            if (q->m >= 0) {
                float fold = fmaxf(S, Lie); v3 mt = rot(qmul(yq, qeul(heel * 0.8f, 0, 0)), V(0, lerp(0.12f, 0.03f, fold) * g, lerp(-0.05f, -0.125f, fold) * g)), h = add(ankle, mt);
                v3 pole = add(add(f, mul(out, 0.9f * fold)), V(0, 0.5f * fold, 0)), kn = bend(a, &h, q->l1, q->l2, pole);
                ankle = sub(h, mt);
                p->q[q->u] = aim(p, q->u, q->l, sub(kn, a), yq); p->p[q->l] = kn; p->q[q->l] = aim(p, q->l, q->m, sub(h, kn), yq); p->p[q->m] = h; p->q[q->m] = aim(p, q->m, q->p, sub(ankle, h), yq); p->p[q->p] = ankle;
            } else {
                v3 pole = add(f, mul(out, 0.5f)), kn = bend(a, &ankle, q->l1, q->l2, pole);
                p->q[q->u] = aim(p, q->u, q->l, sub(kn, a), yq); p->p[q->l] = kn; p->q[q->l] = aim(p, q->l, q->p, sub(ankle, kn), yq); p->p[q->p] = ankle;
            }
            // Sitting on its haunches with its feet out in front.
            p->q[q->p] = qmul(yq, qeul(heel * 0.9f - 0.9f * U * m->k[K_UPRIGHT], 0, 0));
        }
    }
    for (int i = 0; i < m->nb; i++) if (b[i].role == B_FIX && b[i].parent >= 0) set(p, i, p->q[b[i].parent]);
    trail(p, d, dt, go, run);
    for (int i = 0; i < m->nb; i++) if (b[i].role == B_FIX && b[i].parent >= 0) set(p, i, p->q[b[i].parent]);
    (void)smooth;
}

// MARK: On wings, or through the water

static void wings(lc_pet *p, const lc_drive *d, float dt) {
    const lc_model *m = p->m; const bone *b = m->b; const float *k = m->k;
    int r = m->root, fly_ = k[K_BUTTERFLY] > 0.5f, swimmer = k[K_BUTTERFLY] < -0.5f; float t = p->t, A = p->air, yaw = p->yaw, G = 1 - A;
    // Beats: quicker going up, and now and then a glide.
    float labour = clampf(1 + p->vh * 0.22f, 0.55f, 1.5f); p->glanceYaw += 0;
    p->beat += (((k[K_GLIDE] > 0 && sinf(t * 0.9f + (float)(p->m->nv % 7)) > 1 - 2 * k[K_GLIDE] && p->vh < 0.4f) ? 0.10f : 1) - p->beat) * fminf(1, dt * 4);
    p->flap += dt * 2 * PI * k[K_FLAP] * labour * (fly_ ? 0.75f + 0.45f * sinf(t * 1.9f) * sinf(t * 3.1f) : 1);
    if (p->flap > 6283) p->flap -= 6283;
    float f = p->flap, s = sinf(f + 0.35f * sinf(f)), amp = k[K_AMP] * p->beat, bank = clampf(-p->turn * 0.22f, -0.55f, 0.55f) * A;
    float climb = clampf(atan2f(p->vh, fmaxf(0.6f, p->speed)), -0.9f, 0.9f);
    float lean = swimmer ? -climb * 0.95f : k[K_LEAN] * A * (fly_ ? 1 : clampf(0.35f + p->speed * 0.4f, 0.35f, 1)) - climb * 0.35f * A;
    float peck = p->sniff * (0.55f + 0.45f * smooth(-0.2f, 0.6f, sinf(t * 9)));
    lean += G * peck * 0.95f + G * p->landing * 0.4f;
    v3 at = add(p->pos, b[r].at); at.y += p->high + 0.012f * sinf(t * 2.2f) * G - p->landing * 0.10f - A * (fly_ ? 0.10f : 0.045f) * k[K_AMP] * p->beat * sinf(f - 0.5f) * (swimmer ? 0 : 1);
    qt q = qeul(lean, yaw, bank + (fly_ ? 0.12f * sinf(t * 2.7f) : 0.06f * G * sinf(t * 1.1f)));
    p->q[r] = q; p->p[r] = at;
    if (m->spine >= 0) set(p, m->spine, q);
    if (m->chest != r) set(p, m->chest, q);
    v3 eye = at; eye.y += 0.4f * k[K_TALL];
    face(p, d, dt, eye, yaw);
    set(p, m->neck, qeul(lean * 0.4f + p->headPitch * 0.4f, yaw + p->headYaw * 0.4f, bank * 0.5f));
    set(p, m->head, qeul(p->headPitch + lean * 0.12f + peck * 0.5f, yaw + p->headYaw, bank * 0.35f + 0.05f * sinf(t * 1.3f)));
    // Folded along the back: tip down and behind, the front edge forward.
    qt folded = qaxes(nrm(V(0.16f, -0.62f, -0.76f)), nrm(V(1, 0.10f, 0.12f)), nrm(cross(nrm(V(0.16f, -0.62f, -0.76f)), nrm(V(1, 0.10f, 0.12f)))));
    qt level = fly_ ? q : qeul(lean * 0.30f - 0.10f + 0.28f * cosf(f) * amp, yaw, bank);
    float rest_ = 0.80f + 0.50f * sinf(t * 1.6f);
    for (int i = 0; i < m->nb; i++) {
        int role = b[i].role; float sd = b[i].side; if (role < B_WING || role > B_HIND) { if (role == B_LEG) {
                // Paddling or galloping, as each leg says: its place in the beat, how fast, how far, and about what.
                float sw = swimmer ? b[i].blow + b[i].fall * sinf(t * b[i].damp + b[i].stiff) : lerp(-lean, 0.95f + 0.08f * sinf(t * 5 + sd), A);
                set(p, i, swimmer || A > 0.02f ? qmul(q, qeul(sw, 0, 0)) : qeul(0, yaw, 0));
            }
            continue;
        }
        float lag = role == B_WING ? 0 : role == B_HIND ? 0.45f : 0.75f + 0.55f * (role == B_WING2), z = sinf(f - lag + 0.35f * sinf(f - lag));
        if (role == B_WING || role == B_HIND) {
            float air = (fly_ ? 0.42f : 0.18f) + amp * (role == B_HIND ? 0.85f : 1) * z, a = fly_ ? lerp(rest_ - (role == B_HIND ? 0.10f : 0), air, A) : air;
            qt open = qmul(level, qmul(qax(0, 0, 1, sd * a), qax(0, 1, 0, sd * (fly_ ? 0 : 0.12f - 0.18f * cosf(f) * amp))));
            qt shut = qmul(q, sd > 0 ? folded : qmirror(folded));
            set(p, i, fly_ ? open : qmix(shut, open, smooth(0.05f, 0.95f, p->open)));
        } else {
            float o = fly_ ? 1 : p->open; set(p, i, qmul(p->q[b[i].parent], qeul(0, sd * k[K_FOLD] * (1 - o), sd * amp * 0.55f * z * o)));
        }
    }
    for (int i = 0; i < m->nb; i++) if (b[i].role == B_FIX && b[i].parent >= 0) set(p, i, p->q[b[i].parent]);
    trail(p, d, dt, A, 0);
    for (int i = 0; i < m->nb; i++) if (b[i].role == B_FIX && b[i].parent >= 0) set(p, i, p->q[b[i].parent]);
    (void)s;
}

// MARK: One step

void lc_step(lc_pet *p, const lc_drive *in, float dt) {
    const lc_model *m = p->m; lc_drive d = *in;
    float *all[] = {&d.dx, &d.dz, &d.yaw, &d.high, &d.vh, &d.pace, &d.lx, &d.ly, &d.lz, &d.wind, &d.wet, &d.happy};
    for (int i = 0; i < 12; i++) if (!isfinite(*all[i])) *all[i] = 0;
    if (!(dt > 0)) dt = 1e-4f;
    dt = fminf(dt, 0.1f);
    d.high = clampf(d.high, 0, 40); d.vh = clampf(d.vh, -60, 60); d.pace = clampf(d.pace, 0, 1); d.happy = clampf(d.happy, 0, 1); d.yaw = wrapf(d.yaw);
    d.lx = clampf(d.lx, -200, 200); d.ly = clampf(d.ly, -200, 200); d.lz = clampf(d.lz, -200, 200);
    // A leap across the picture is not a walk.
    if (hypotf(d.dx, d.dz) > 1.6f) { p->fresh = 1; d.dx = d.dz = 0; }
    p->pos.x += d.dx; p->pos.z += d.dz; p->t += dt; if (p->t > 3600) p->t -= 3600 - 0.001f;
    v3 v = V(d.dx / dt, 0, d.dz / dt);
    if (p->fresh) {
        p->yaw = d.yaw; p->turn = 0; p->moved = V(0, 0, 0); p->speed = 0;
        const bone *b = m->b; v3 c = mad(p->pos, ahead(p->yaw), (b[m->chest].at.z - b[m->root].at.z) * 0.5f);
        p->hip = mad(c, ahead(p->yaw), -(b[m->chest].at.z - b[m->root].at.z));
        for (int i = 0; i < p->nlegs; i++) { leg *l = &p->legs[i]; l->at = l->hind ? beside(p->yaw, l->home.x, l->home.z, p->hip) : beside(p->yaw, l->home.x, l->home.z, c); l->from = l->at; l->swings = 0; l->lift = 0; }
    } else {
        p->moved = mix3(p->moved, v, fminf(1, dt * 14)); p->speed += (len(v) - p->speed) * fminf(1, dt * 14);
        float most = 4.2f + 1.6f * p->speed, want = clampf(wrapf(d.yaw - p->yaw) * 7, -most, most);
        p->turn += (want - p->turn) * fminf(1, dt * 12); p->yaw = wrapf(p->yaw + p->turn * dt);
    }
    // Coming down.
    if (p->high > 0.02f && d.high <= 0.02f) p->landing = clampf(-p->vh * 0.14f, 0, 1);
    p->landing *= expf(-dt * 9);
    p->high = fmaxf(0, d.high); p->vh += (d.vh - p->vh) * fminf(1, dt * 18); p->wind += (clampf(d.wind, -1.5f, 1.5f) - p->wind) * fminf(1, dt * 5);
    p->act = d.act;

    int moving = p->speed > 0.16f, up_ = 0; float sit = 0, lie = 0, up = 0, bow = 0, wave = 0, sniff = 0, glad = 0, lift = 0, hug = 0, tall = m->k[K_UPRIGHT];
    switch (d.act) {
        case LC_SIT: sit = 1; up = tall; break;
        case LC_WAVE: sit = 1; up = 0.92f; wave = 1; glad = 0.3f; break;
        case LC_GLAD: sit = 1; up = tall; glad = 1; break;
        case LC_SLEEP: lie = 1; break;
        case LC_STRETCH: bow = 1; break;
        case LC_LIFT: sit = 1; up = 1; lift = 1; break;
        case LC_HUG: sit = 1; up = 1; hug = 1; glad = 1; break;
        case LC_BEG: sit = 1; up = 1; break;
        case LC_DRINK: case LC_SNIFF: case LC_PECK: sniff = 1; break;
        case LC_HELD: up_ = 1; break;
    }
    if (moving && m->plan == PLAN_LEGS) { sit = lie = up = bow = wave = lift = hug = 0; sniff *= 0.4f; }
    int aloft = p->high > (m->plan == PLAN_LEGS ? 0.03f : 0.30f) || d.act == LC_FLY; if (aloft || d.act == LC_HELD || d.act == LC_FALL) { sit = lie = up = bow = wave = lift = hug = sniff = 0; }
    if (d.wet > 0.4f) { sit = lie = up = bow = lift = hug = 0; wave = 0; }
    p->sit = to(p->sit, sit, dt * 1.9f, dt * 2.6f); p->lie = to(p->lie, lie, dt * 1.1f, dt * 1.6f); p->up = to(p->up, up, dt * 2.0f, dt * 3.0f); p->bow = to(p->bow, bow, dt * 1.9f, dt * 2.2f);
    p->wave = to(p->wave, wave, dt * 3.2f, dt * 3.2f); p->sniff = to(p->sniff, sniff, dt * 2.2f, dt * 3); p->glad = to(p->glad, glad, dt * 4, dt * 3); p->lift = to(p->lift, lift, dt * 2.4f, dt * 3); p->hug = to(p->hug, hug, dt * 2.4f, dt * 3);
    p->wet = to(p->wet, clampf(d.wet, 0, 1), dt * 3.5f, dt * 3.5f); p->air = to(p->air, aloft ? 1.0f : 0.0f, dt * 9, dt * 9); p->held = to(p->held, up_ ? 1.0f : 0.0f, dt * 7, dt * 7);
    p->shake = to(p->shake, d.act == LC_SHAKE ? 1.0f : 0.0f, dt * 9, dt * 5);
    p->open = to(p->open, aloft ? 1.0f : 0.0f, dt * 5, dt * 3.2f);
    p->pitch += (clampf(p->moved.x * sinf(p->yaw) * -0.12f, -0.6f, 0.6f) - p->pitch) * fminf(1, dt * 6);

    if (m->plan == PLAN_LEGS) legs(p, &d, dt); else wings(p, &d, dt);
    p->fresh = 0;
    if (fabsf(p->pos.x) > 60 || fabsf(p->pos.z) > 60) shift(p, V(-p->pos.x, 0, -p->pos.z));

    // Breathing shows in the trunk; what is only there now and then grows out of nothing.
    float in_ = 1 + (p->lie > 0.5f ? 0.028f : 0.013f) * sinf(p->t * (p->lie > 0.5f ? 1.35f : 2.1f));
    for (int i = 0; i < m->nb; i++) {
        int role = m->b[i].role; float s = role == B_ROOT || role == B_SPINE || role == B_CHEST ? in_ : 1;
        qt q = p->q[i]; v3 x = mul(rot(q, V(1, 0, 0)), s), y = mul(rot(q, V(0, 1, 0)), s), z = mul(rot(q, V(0, 0, 1)), s), a = m->b[i].at, w = sub(p->p[i], p->pos);
        w.y -= p->high;
        float *o = p->mat[i].m;
        o[0] = x.x; o[1] = y.x; o[2] = z.x; o[3] = w.x - (x.x * a.x + y.x * a.y + z.x * a.z);
        o[4] = x.y; o[5] = y.y; o[6] = z.y; o[7] = w.y - (x.y * a.x + y.y * a.y + z.y * a.z);
        o[8] = x.z; o[9] = y.z; o[10] = z.z; o[11] = w.z - (x.z * a.x + y.z * a.y + z.z * a.z);
    }
}
