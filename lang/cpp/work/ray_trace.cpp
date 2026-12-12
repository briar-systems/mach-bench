// ray_trace: a small Whitted-style ray tracer. four spheres on a ground
// sphere, one point light with hard shadows, and mirror reflections two bounces
// deep, rendered at 160x120 and summed. a vector is a value type with its
// operators overloaded

#include "work.hpp"

#include <array>
#include <cmath>
#include <optional>

namespace work::ray_trace {

namespace {

constexpr int W = 160;
constexpr int H = 120;
constexpr int DEPTH = 2;

struct Vec3 {
    double x, y, z;
};

Vec3 operator+(Vec3 a, Vec3 b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
Vec3 operator-(Vec3 a, Vec3 b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
Vec3 operator*(Vec3 a, double k) { return {a.x * k, a.y * k, a.z * k}; }
Vec3 operator*(Vec3 a, Vec3 b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
double dot(Vec3 a, Vec3 b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
Vec3 unit(Vec3 a) { return a * (1.0 / std::sqrt(dot(a, a))); }

struct Sphere {
    Vec3 center;
    double radius;
    Vec3 color;
    double reflect;
};

struct Hit {
    const Sphere *sphere;
    double t;
};

std::array<Sphere, 5> scene;
constexpr Vec3 light = {-4.0, 6.0, -3.0};

// the nearest hit along the ray past a small epsilon
std::optional<Hit> nearest(Vec3 origin, Vec3 dir) {
    std::optional<Hit> hit;
    double best = 1e30;
    for (const Sphere &s : scene) {
        Vec3 oc = origin - s.center;
        double b = dot(oc, dir);
        double c = dot(oc, oc) - s.radius * s.radius;
        double disc = b * b - c;
        if (disc < 0) continue;
        double root = std::sqrt(disc);
        double t = -b - root;
        if (t < 1e-6) t = -b + root;
        if (t >= 1e-6 && t < best) {
            best = t;
            hit = Hit{&s, t};
        }
    }
    return hit;
}

Vec3 trace(Vec3 origin, Vec3 dir, int depth) {
    std::optional<Hit> hit = nearest(origin, dir);
    if (!hit) return {0.2, 0.3, 0.5 + 0.5 * dir.y};
    const Sphere &s = *hit->sphere;
    Vec3 p = origin + dir * hit->t;
    Vec3 n = unit(p - s.center);
    Vec3 to_light = light - p;
    double light_dist = std::sqrt(dot(to_light, to_light));
    Vec3 l = to_light * (1.0 / light_dist);
    double diffuse = dot(n, l);
    if (diffuse < 0) diffuse = 0;
    if (diffuse > 0) {
        std::optional<Hit> shadow = nearest(p, l);
        if (shadow && shadow->t < light_dist) diffuse = 0;
    }
    Vec3 color = s.color * (0.1 + 0.9 * diffuse);
    if (depth < DEPTH && s.reflect > 0) {
        Vec3 r = dir - n * (2.0 * dot(dir, n));
        Vec3 bounce = trace(p, r, depth + 1);
        color = color * (1.0 - s.reflect) + (bounce * s.color) * s.reflect;
    }
    return color;
}

} // namespace

void init() {
    scene[0] = {{0.0, -1000.0, 0.0}, 999.0, {0.6, 0.6, 0.5}, 0.1};
    scene[1] = {{0.0, 0.0, 4.0}, 1.0, {0.9, 0.2, 0.2}, 0.3};
    scene[2] = {{-2.2, -0.2, 5.0}, 0.8, {0.2, 0.9, 0.3}, 0.2};
    scene[3] = {{2.0, 0.3, 5.5}, 1.3, {0.3, 0.4, 0.9}, 0.6};
    scene[4] = {{0.6, -0.6, 2.5}, 0.4, {0.9, 0.8, 0.2}, 0.0};
}

double run() {
    const Vec3 eye = {0.0, 0.5, -1.0};
    double sum = 0;
    for (int y = 0; y < H; y++) {
        for (int x = 0; x < W; x++) {
            double u = (static_cast<double>(x) - W / 2) / H;
            double v = (static_cast<double>(H / 2) - y) / H;
            Vec3 c = trace(eye, unit({u, v, 1.0}), 0);
            sum += c.x + c.y + c.z;
        }
    }
    return sum;
}

} // namespace work::ray_trace
