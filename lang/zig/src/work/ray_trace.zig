//! ray_trace: a small Whitted-style ray tracer. four spheres on a ground
//! sphere, one point light with hard shadows, and mirror reflections two bounces
//! deep, rendered at 160x120 and summed

const RT_W = 160;
const RT_H = 120;
const RT_DEPTH = 2;

const Vec3 = struct {
    x: f64,
    y: f64,
    z: f64,

    fn add(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.x + b.x, .y = a.y + b.y, .z = a.z + b.z };
    }
    fn sub(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.x - b.x, .y = a.y - b.y, .z = a.z - b.z };
    }
    fn scale(a: Vec3, k: f64) Vec3 {
        return .{ .x = a.x * k, .y = a.y * k, .z = a.z * k };
    }
    fn mul(a: Vec3, b: Vec3) Vec3 {
        return .{ .x = a.x * b.x, .y = a.y * b.y, .z = a.z * b.z };
    }
    fn dot(a: Vec3, b: Vec3) f64 {
        return a.x * b.x + a.y * b.y + a.z * b.z;
    }
    fn unit(a: Vec3) Vec3 {
        return a.scale(1.0 / @sqrt(a.dot(a)));
    }
};

fn v3(x: f64, y: f64, z: f64) Vec3 {
    return .{ .x = x, .y = y, .z = z };
}

const Sphere = struct {
    center: Vec3,
    radius: f64,
    color: Vec3,
    reflect: f64,
};

var rt_scene: [5]Sphere = undefined;
const rt_light = v3(-4.0, 6.0, -3.0);

pub fn init() void {
    rt_scene = .{
        .{ .center = v3(0.0, -1000.0, 0.0), .radius = 999.0, .color = v3(0.6, 0.6, 0.5), .reflect = 0.1 },
        .{ .center = v3(0.0, 0.0, 4.0), .radius = 1.0, .color = v3(0.9, 0.2, 0.2), .reflect = 0.3 },
        .{ .center = v3(-2.2, -0.2, 5.0), .radius = 0.8, .color = v3(0.2, 0.9, 0.3), .reflect = 0.2 },
        .{ .center = v3(2.0, 0.3, 5.5), .radius = 1.3, .color = v3(0.3, 0.4, 0.9), .reflect = 0.6 },
        .{ .center = v3(0.6, -0.6, 2.5), .radius = 0.4, .color = v3(0.9, 0.8, 0.2), .reflect = 0.0 },
    };
}

const Hit = struct {
    sphere: ?*const Sphere,
    t: f64,
};

// the nearest hit along the ray past a small epsilon
fn nearest(origin: Vec3, dir: Vec3) Hit {
    var hit: Hit = .{ .sphere = null, .t = 1e30 };
    for (&rt_scene) |*s| {
        const oc = origin.sub(s.center);
        const b = oc.dot(dir);
        const c = oc.dot(oc) - s.radius * s.radius;
        const disc = b * b - c;
        if (disc < 0) continue;
        const root = @sqrt(disc);
        var t = -b - root;
        if (t < 1e-6) t = -b + root;
        if (t >= 1e-6 and t < hit.t) hit = .{ .sphere = s, .t = t };
    }
    return hit;
}

fn trace(origin: Vec3, dir: Vec3, depth: u32) Vec3 {
    const hit = nearest(origin, dir);
    const s = hit.sphere orelse return v3(0.2, 0.3, 0.5 + 0.5 * dir.y);
    const p = origin.add(dir.scale(hit.t));
    const n = p.sub(s.center).unit();
    const to_light = rt_light.sub(p);
    const light_dist = @sqrt(to_light.dot(to_light));
    const l = to_light.scale(1.0 / light_dist);
    var diffuse = n.dot(l);
    if (diffuse < 0) diffuse = 0;
    if (diffuse > 0) {
        const shadow = nearest(p, l);
        if (shadow.sphere != null and shadow.t < light_dist) diffuse = 0;
    }
    var color = s.color.scale(0.1 + 0.9 * diffuse);
    if (depth < RT_DEPTH and s.reflect > 0) {
        const r = dir.sub(n.scale(2.0 * dir.dot(n)));
        const bounce = trace(p, r, depth + 1);
        color = color.scale(1.0 - s.reflect).add(bounce.mul(s.color).scale(s.reflect));
    }
    return color;
}

pub fn run() f64 {
    const eye = v3(0.0, 0.5, -1.0);
    var sum: f64 = 0;
    for (0..RT_H) |y| {
        for (0..RT_W) |x| {
            const u = (@as(f64, @floatFromInt(x)) - RT_W / 2) / RT_H;
            const v = (@as(f64, RT_H / 2) - @as(f64, @floatFromInt(y))) / RT_H;
            const dir = v3(u, v, 1.0).unit();
            const c = trace(eye, dir, 0);
            sum += c.x + c.y + c.z;
        }
    }
    return sum;
}
