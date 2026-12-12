// nbody: the benchmarks game's n-body, the Jovian planets around the sun,
// advanced 20000 steps from the same start on each call, then the system's
// energy. the system is an array of planets, and the square root is
// math::sqrtf64

use math;

def STEPS: int = 20000;
def SOLAR_MASS: f64 = 4.0 * math::PI * math::PI;
def DAYS_PER_YEAR: f64 = 365.24;

type planet = struct {
	x: f64, y: f64, z: f64,
	vx: f64, vy: f64, vz: f64,
	mass: f64,
};

type system = [5]planet;

const start: system = [
	planet { x = 0.0, y = 0.0, z = 0.0, vx = 0.0, vy = 0.0, vz = 0.0, mass = SOLAR_MASS },
	planet {
		x = 4.84143144246472090e+00,
		y = -1.16032004402742839e+00,
		z = -1.03622044471123109e-01,
		vx = 1.66007664274403694e-03 * DAYS_PER_YEAR,
		vy = 7.69901118419740425e-03 * DAYS_PER_YEAR,
		vz = -6.90460016972063023e-05 * DAYS_PER_YEAR,
		mass = 9.54791938424326609e-04 * SOLAR_MASS,
	},
	planet {
		x = 8.34336671824457987e+00,
		y = 4.12479856412430479e+00,
		z = -4.03523417114321381e-01,
		vx = -2.76742510726862411e-03 * DAYS_PER_YEAR,
		vy = 4.99852801234917238e-03 * DAYS_PER_YEAR,
		vz = 2.30417297573763929e-05 * DAYS_PER_YEAR,
		mass = 2.85885980666130812e-04 * SOLAR_MASS,
	},
	planet {
		x = 1.28943695621391310e+01,
		y = -1.51111514016986312e+01,
		z = -2.23307578892655734e-01,
		vx = 2.96460137564761618e-03 * DAYS_PER_YEAR,
		vy = 2.37847173959480950e-03 * DAYS_PER_YEAR,
		vz = -2.96589568540237556e-05 * DAYS_PER_YEAR,
		mass = 4.36624404335156298e-05 * SOLAR_MASS,
	},
	planet {
		x = 1.53796971148509165e+01,
		y = -2.59193146099879641e+01,
		z = 1.79258772950371181e-01,
		vx = 2.68067772490389322e-03 * DAYS_PER_YEAR,
		vy = 1.62824170038242295e-03 * DAYS_PER_YEAR,
		vz = -9.51592254519715870e-05 * DAYS_PER_YEAR,
		mass = 5.15138902046611451e-05 * SOLAR_MASS,
	},
];

export fn init() void = void;

fn offset_momentum(b: *system) void = {
	let px = 0.0, py = 0.0, pz = 0.0;
	for (let p .. b) {
		px += p.vx * p.mass;
		py += p.vy * p.mass;
		pz += p.vz * p.mass;
	};
	b[0].vx = -px / SOLAR_MASS;
	b[0].vy = -py / SOLAR_MASS;
	b[0].vz = -pz / SOLAR_MASS;
};

fn advance(b: *system, dt: f64) void = {
	for (let i = 0z; i < len(b); i += 1) {
		for (let j = i + 1; j < len(b); j += 1) {
			const dx = b[i].x - b[j].x;
			const dy = b[i].y - b[j].y;
			const dz = b[i].z - b[j].z;
			const d2 = dx * dx + dy * dy + dz * dz;
			const mag = dt / (d2 * math::sqrtf64(d2));
			b[i].vx -= dx * b[j].mass * mag;
			b[i].vy -= dy * b[j].mass * mag;
			b[i].vz -= dz * b[j].mass * mag;
			b[j].vx += dx * b[i].mass * mag;
			b[j].vy += dy * b[i].mass * mag;
			b[j].vz += dz * b[i].mass * mag;
		};
	};
	for (let p &.. b) {
		p.x += dt * p.vx;
		p.y += dt * p.vy;
		p.z += dt * p.vz;
	};
};

fn energy(b: *system) f64 = {
	let e = 0.0;
	for (let i = 0z; i < len(b); i += 1) {
		e += 0.5 * b[i].mass * (b[i].vx * b[i].vx + b[i].vy * b[i].vy + b[i].vz * b[i].vz);
		for (let j = i + 1; j < len(b); j += 1) {
			const dx = b[i].x - b[j].x;
			const dy = b[i].y - b[j].y;
			const dz = b[i].z - b[j].z;
			e -= b[i].mass * b[j].mass / math::sqrtf64(dx * dx + dy * dy + dz * dz);
		};
	};
	return e;
};

export fn run() f64 = {
	let b = start;
	offset_momentum(&b);
	for (let s = 0; s < STEPS; s += 1) advance(&b, 0.01);
	return energy(&b);
};
