// ray_trace: a small Whitted-style ray tracer. four spheres on a ground
// sphere, one point light with hard shadows, and mirror reflections two bounces
// deep, rendered at 160x120 and summed. a vector is a value struct, and a
// miss is void in a tagged union

use math;

def W: int = 160;
def H: int = 120;
def DEPTH: int = 2;

type vec3 = struct {
	x: f64,
	y: f64,
	z: f64,
};

fn v3(x: f64, y: f64, z: f64) vec3 = vec3 { x = x, y = y, z = z };
fn add(a: vec3, b: vec3) vec3 = v3(a.x + b.x, a.y + b.y, a.z + b.z);
fn sub(a: vec3, b: vec3) vec3 = v3(a.x - b.x, a.y - b.y, a.z - b.z);
fn scale(a: vec3, k: f64) vec3 = v3(a.x * k, a.y * k, a.z * k);
fn mul(a: vec3, b: vec3) vec3 = v3(a.x * b.x, a.y * b.y, a.z * b.z);
fn dot(a: vec3, b: vec3) f64 = a.x * b.x + a.y * b.y + a.z * b.z;
fn unit(a: vec3) vec3 = scale(a, 1.0 / math::sqrtf64(dot(a, a)));

type sphere = struct {
	center: vec3,
	radius: f64,
	color: vec3,
	reflect: f64,
};

type hit = struct {
	sphere: *sphere,
	t: f64,
};

let scene: [5]sphere = [sphere { ... }...];
const light: vec3 = vec3 { x = -4.0, y = 6.0, z = -3.0 };

export fn init() void = {
	scene[0] = sphere { center = v3(0.0, -1000.0, 0.0), radius = 999.0, color = v3(0.6, 0.6, 0.5), reflect = 0.1 };
	scene[1] = sphere { center = v3(0.0, 0.0, 4.0), radius = 1.0, color = v3(0.9, 0.2, 0.2), reflect = 0.3 };
	scene[2] = sphere { center = v3(-2.2, -0.2, 5.0), radius = 0.8, color = v3(0.2, 0.9, 0.3), reflect = 0.2 };
	scene[3] = sphere { center = v3(2.0, 0.3, 5.5), radius = 1.3, color = v3(0.3, 0.4, 0.9), reflect = 0.6 };
	scene[4] = sphere { center = v3(0.6, -0.6, 2.5), radius = 0.4, color = v3(0.9, 0.8, 0.2), reflect = 0.0 };
};

// the nearest hit along the ray past a small epsilon
fn nearest(origin: vec3, dir: vec3) (hit | void) = {
	let found: (hit | void) = void;
	let best = 1.0e30;
	for (let s &.. scene) {
		const oc = sub(origin, s.center);
		const b = dot(oc, dir);
		const c = dot(oc, oc) - s.radius * s.radius;
		const disc = b * b - c;
		if (disc < 0.0) continue;
		const root = math::sqrtf64(disc);
		let t = -b - root;
		if (t < 1.0e-6) t = -b + root;
		if (t >= 1.0e-6 && t < best) {
			best = t;
			found = hit { sphere = s, t = t };
		};
	};
	return found;
};

fn trace(origin: vec3, dir: vec3, depth: int) vec3 = {
	const h = match (nearest(origin, dir)) {
	case void =>
		return v3(0.2, 0.3, 0.5 + 0.5 * dir.y);
	case let h: hit =>
		yield h;
	};
	const s = h.sphere;
	const p = add(origin, scale(dir, h.t));
	const n = unit(sub(p, s.center));
	const to_light = sub(light, p);
	const light_dist = math::sqrtf64(dot(to_light, to_light));
	const l = scale(to_light, 1.0 / light_dist);
	let diffuse = dot(n, l);
	if (diffuse < 0.0) diffuse = 0.0;
	if (diffuse > 0.0) {
		match (nearest(p, l)) {
		case let shadow: hit =>
			if (shadow.t < light_dist) diffuse = 0.0;
		case void => void;
		};
	};
	let color = scale(s.color, 0.1 + 0.9 * diffuse);
	if (depth < DEPTH && s.reflect > 0.0) {
		const r = sub(dir, scale(n, 2.0 * dot(dir, n)));
		const bounce = trace(p, r, depth + 1);
		color = add(scale(color, 1.0 - s.reflect), scale(mul(bounce, s.color), s.reflect));
	};
	return color;
};

export fn run() f64 = {
	const eye = v3(0.0, 0.5, -1.0);
	let sum = 0.0;
	for (let y = 0; y < H; y += 1) {
		for (let x = 0; x < W; x += 1) {
			const u = (x: f64 - (W / 2): f64) / H: f64;
			const v = ((H / 2): f64 - y: f64) / H: f64;
			const c = trace(eye, unit(v3(u, v, 1.0)), 0);
			sum += c.x + c.y + c.z;
		};
	};
	return sum;
};
