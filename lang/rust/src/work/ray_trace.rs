//! ray_trace: a small Whitted-style ray tracer. four spheres on a ground
//! sphere, one point light with hard shadows, and mirror reflections two
//! bounces deep, rendered at 160x120 and summed

use std::ops::{Add, Mul, Sub};

const W: usize = 160;
const H: usize = 120;
const DEPTH: i32 = 2;

#[derive(Clone, Copy)]
struct Vec3 {
    x: f64,
    y: f64,
    z: f64,
}

const fn v3(x: f64, y: f64, z: f64) -> Vec3 {
    Vec3 { x, y, z }
}

impl Add for Vec3 {
    type Output = Vec3;
    fn add(self, b: Vec3) -> Vec3 {
        v3(self.x + b.x, self.y + b.y, self.z + b.z)
    }
}

impl Sub for Vec3 {
    type Output = Vec3;
    fn sub(self, b: Vec3) -> Vec3 {
        v3(self.x - b.x, self.y - b.y, self.z - b.z)
    }
}

impl Mul<f64> for Vec3 {
    type Output = Vec3;
    fn mul(self, k: f64) -> Vec3 {
        v3(self.x * k, self.y * k, self.z * k)
    }
}

impl Mul for Vec3 {
    type Output = Vec3;
    fn mul(self, b: Vec3) -> Vec3 {
        v3(self.x * b.x, self.y * b.y, self.z * b.z)
    }
}

impl Vec3 {
    fn dot(self, b: Vec3) -> f64 {
        self.x * b.x + self.y * b.y + self.z * b.z
    }

    fn unit(self) -> Vec3 {
        self * (1.0 / self.dot(self).sqrt())
    }
}

struct Sphere {
    center: Vec3,
    radius: f64,
    color: Vec3,
    reflect: f64,
}

const SCENE: [Sphere; 5] = [
    Sphere { center: v3(0.0, -1000.0, 0.0), radius: 999.0, color: v3(0.6, 0.6, 0.5), reflect: 0.1 },
    Sphere { center: v3(0.0, 0.0, 4.0), radius: 1.0, color: v3(0.9, 0.2, 0.2), reflect: 0.3 },
    Sphere { center: v3(-2.2, -0.2, 5.0), radius: 0.8, color: v3(0.2, 0.9, 0.3), reflect: 0.2 },
    Sphere { center: v3(2.0, 0.3, 5.5), radius: 1.3, color: v3(0.3, 0.4, 0.9), reflect: 0.6 },
    Sphere { center: v3(0.6, -0.6, 2.5), radius: 0.4, color: v3(0.9, 0.8, 0.2), reflect: 0.0 },
];

const LIGHT: Vec3 = v3(-4.0, 6.0, -3.0);

pub fn init() {}

// the nearest hit along the ray past a small epsilon, and its distance
fn nearest(origin: Vec3, dir: Vec3) -> (Option<&'static Sphere>, f64) {
    let mut hit = None;
    let mut best = 1e30;
    for s in &SCENE {
        let oc = origin - s.center;
        let b = oc.dot(dir);
        let c = oc.dot(oc) - s.radius * s.radius;
        let disc = b * b - c;
        if disc < 0.0 {
            continue;
        }
        let root = disc.sqrt();
        let mut t = -b - root;
        if t < 1e-6 {
            t = -b + root;
        }
        if t >= 1e-6 && t < best {
            best = t;
            hit = Some(s);
        }
    }
    (hit, best)
}

fn trace(origin: Vec3, dir: Vec3, depth: i32) -> Vec3 {
    let (hit, t) = nearest(origin, dir);
    let Some(s) = hit else { return v3(0.2, 0.3, 0.5 + 0.5 * dir.y) };
    let p = origin + dir * t;
    let n = (p - s.center).unit();
    let to_light = LIGHT - p;
    let light_dist = to_light.dot(to_light).sqrt();
    let l = to_light * (1.0 / light_dist);
    let mut diffuse = n.dot(l).max(0.0);
    if diffuse > 0.0 {
        if let (Some(_), shadow_t) = nearest(p, l) {
            if shadow_t < light_dist {
                diffuse = 0.0;
            }
        }
    }
    let mut color = s.color * (0.1 + 0.9 * diffuse);
    if depth < DEPTH && s.reflect > 0.0 {
        let r = dir - n * (2.0 * dir.dot(n));
        let bounce = trace(p, r, depth + 1);
        color = color * (1.0 - s.reflect) + (bounce * s.color) * s.reflect;
    }
    color
}

pub fn run() -> f64 {
    let eye = v3(0.0, 0.5, -1.0);
    let mut sum = 0.0;
    for y in 0..H {
        for x in 0..W {
            let u = (x as f64 - (W / 2) as f64) / H as f64;
            let v = ((H / 2) as f64 - y as f64) / H as f64;
            let dir = v3(u, v, 1.0).unit();
            let c = trace(eye, dir, 0);
            sum += c.x + c.y + c.z;
        }
    }
    sum
}
