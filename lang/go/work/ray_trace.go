// ray_trace: a small Whitted-style tracer. four spheres on a ground sphere,
// one point light with hard shadows, mirror reflections two bounces deep, at
// 160x120, summed
package work

import "math"

const (
	rtW     = 160
	rtH     = 120
	rtDepth = 2
)

type vec3 struct{ x, y, z float64 }

func (a vec3) add(b vec3) vec3      { return vec3{a.x + b.x, a.y + b.y, a.z + b.z} }
func (a vec3) sub(b vec3) vec3      { return vec3{a.x - b.x, a.y - b.y, a.z - b.z} }
func (a vec3) scale(k float64) vec3 { return vec3{a.x * k, a.y * k, a.z * k} }
func (a vec3) mul(b vec3) vec3      { return vec3{a.x * b.x, a.y * b.y, a.z * b.z} }
func (a vec3) dot(b vec3) float64   { return a.x*b.x + a.y*b.y + a.z*b.z }
func (a vec3) unit() vec3           { return a.scale(1.0 / math.Sqrt(a.dot(a))) }

type sphere struct {
	center  vec3
	radius  float64
	color   vec3
	reflect float64
}

var rtScene = [...]sphere{
	{vec3{0.0, -1000.0, 0.0}, 999.0, vec3{0.6, 0.6, 0.5}, 0.1},
	{vec3{0.0, 0.0, 4.0}, 1.0, vec3{0.9, 0.2, 0.2}, 0.3},
	{vec3{-2.2, -0.2, 5.0}, 0.8, vec3{0.2, 0.9, 0.3}, 0.2},
	{vec3{2.0, 0.3, 5.5}, 1.3, vec3{0.3, 0.4, 0.9}, 0.6},
	{vec3{0.6, -0.6, 2.5}, 0.4, vec3{0.9, 0.8, 0.2}, 0.0},
}

var rtLight = vec3{-4.0, 6.0, -3.0}

// the nearest hit along the ray past a small epsilon, or -1
func nearest(origin, dir vec3) (int, float64) {
	hit := -1
	best := 1e30
	for i := range rtScene {
		s := &rtScene[i]
		oc := origin.sub(s.center)
		b := oc.dot(dir)
		c := oc.dot(oc) - s.radius*s.radius
		disc := b*b - c
		if disc < 0 {
			continue
		}
		root := math.Sqrt(disc)
		t := -b - root
		if t < 1e-6 {
			t = -b + root
		}
		if t >= 1e-6 && t < best {
			best = t
			hit = i
		}
	}
	return hit, best
}

func trace(origin, dir vec3, depth int) vec3 {
	hit, t := nearest(origin, dir)
	if hit < 0 {
		return vec3{0.2, 0.3, 0.5 + 0.5*dir.y}
	}
	s := &rtScene[hit]
	p := origin.add(dir.scale(t))
	n := p.sub(s.center).unit()
	toLight := rtLight.sub(p)
	lightDist := math.Sqrt(toLight.dot(toLight))
	l := toLight.scale(1.0 / lightDist)
	diffuse := n.dot(l)
	if diffuse < 0 {
		diffuse = 0
	}
	if diffuse > 0 {
		if shadow, st := nearest(p, l); shadow >= 0 && st < lightDist {
			diffuse = 0
		}
	}
	color := s.color.scale(0.1 + 0.9*diffuse)
	if depth < rtDepth && s.reflect > 0 {
		r := dir.sub(n.scale(2.0 * dir.dot(n)))
		bounce := trace(p, r, depth+1)
		color = color.scale(1.0 - s.reflect).add(bounce.mul(s.color).scale(s.reflect))
	}
	return color
}

func RayTrace() float64 {
	eye := vec3{0.0, 0.5, -1.0}
	sum := 0.0
	for y := range rtH {
		for x := range rtW {
			u := (float64(x) - rtW/2) / rtH
			v := (float64(rtH/2) - float64(y)) / rtH
			dir := vec3{u, v, 1.0}.unit()
			c := trace(eye, dir, 0)
			sum += c.x + c.y + c.z
		}
	}
	return sum
}
