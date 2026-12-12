// ray_trace: a small Whitted-style ray tracer. four spheres on a ground
// sphere, one point light with hard shadows, and mirror reflections two bounces
// deep, rendered at 160x120 and summed

#include "work.h"

#include <math.h>

#define RT_W 160
#define RT_H 120
#define RT_DEPTH 2
#define RT_SPHERES 5

typedef struct {
    double x, y, z;
} vec3;

typedef struct {
    vec3 center;
    double radius;
    vec3 color;
    double reflect;
} sphere;

static sphere rt_scene[RT_SPHERES];
static const vec3 rt_light = {-4.0, 6.0, -3.0};

static vec3 v3(double x, double y, double z) {
    vec3 v = {x, y, z};
    return v;
}
static vec3 add(vec3 a, vec3 b) { return v3(a.x + b.x, a.y + b.y, a.z + b.z); }
static vec3 sub(vec3 a, vec3 b) { return v3(a.x - b.x, a.y - b.y, a.z - b.z); }
static vec3 scale(vec3 a, double k) { return v3(a.x * k, a.y * k, a.z * k); }
static vec3 mul(vec3 a, vec3 b) { return v3(a.x * b.x, a.y * b.y, a.z * b.z); }
static double dot(vec3 a, vec3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static vec3 unit(vec3 a) { return scale(a, 1.0 / sqrt(dot(a, a))); }

void w_ray_trace_init(void) {
    rt_scene[0] = (sphere){{0.0, -1000.0, 0.0}, 999.0, {0.6, 0.6, 0.5}, 0.1};
    rt_scene[1] = (sphere){{0.0, 0.0, 4.0}, 1.0, {0.9, 0.2, 0.2}, 0.3};
    rt_scene[2] = (sphere){{-2.2, -0.2, 5.0}, 0.8, {0.2, 0.9, 0.3}, 0.2};
    rt_scene[3] = (sphere){{2.0, 0.3, 5.5}, 1.3, {0.3, 0.4, 0.9}, 0.6};
    rt_scene[4] = (sphere){{0.6, -0.6, 2.5}, 0.4, {0.9, 0.8, 0.2}, 0.0};
}

// the nearest hit along the ray past a small epsilon, or -1
static int nearest(vec3 origin, vec3 dir, double *t_out) {
    int hit = -1;
    double best = 1e30;
    for (int i = 0; i < RT_SPHERES; i++) {
        vec3 oc = sub(origin, rt_scene[i].center);
        double b = dot(oc, dir);
        double c = dot(oc, oc) - rt_scene[i].radius * rt_scene[i].radius;
        double disc = b * b - c;
        if (disc < 0) continue;
        double root = sqrt(disc);
        double t = -b - root;
        if (t < 1e-6) t = -b + root;
        if (t >= 1e-6 && t < best) {
            best = t;
            hit = i;
        }
    }
    *t_out = best;
    return hit;
}

static vec3 trace(vec3 origin, vec3 dir, int depth) {
    double t;
    int hit = nearest(origin, dir, &t);
    if (hit < 0) return v3(0.2, 0.3, 0.5 + 0.5 * dir.y);
    const sphere *s = &rt_scene[hit];
    vec3 p = add(origin, scale(dir, t));
    vec3 n = unit(sub(p, s->center));
    vec3 to_light = sub(rt_light, p);
    double light_dist = sqrt(dot(to_light, to_light));
    vec3 l = scale(to_light, 1.0 / light_dist);
    double diffuse = dot(n, l);
    if (diffuse < 0) diffuse = 0;
    double shadow_t;
    if (diffuse > 0 && nearest(p, l, &shadow_t) >= 0 && shadow_t < light_dist) diffuse = 0;
    vec3 color = scale(s->color, 0.1 + 0.9 * diffuse);
    if (depth < RT_DEPTH && s->reflect > 0) {
        vec3 r = sub(dir, scale(n, 2.0 * dot(dir, n)));
        vec3 bounce = trace(p, r, depth + 1);
        color = add(scale(color, 1.0 - s->reflect), scale(mul(bounce, s->color), s->reflect));
    }
    return color;
}

double w_ray_trace(void) {
    vec3 eye = v3(0.0, 0.5, -1.0);
    double sum = 0;
    for (int y = 0; y < RT_H; y++) {
        for (int x = 0; x < RT_W; x++) {
            double u = ((double)x - RT_W / 2) / RT_H;
            double v = ((double)(RT_H / 2) - y) / RT_H;
            vec3 dir = unit(v3(u, v, 1.0));
            vec3 c = trace(eye, dir, 0);
            sum += c.x + c.y + c.z;
        }
    }
    return sum;
}
