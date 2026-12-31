// The shape of the beaches and the rhythm of the waves on them. shore.gd builds the sand from the same formula, so the
// water knows how deep it is everywhere without asking the picture. Needs city.gdshaderinc.
const float SEA_Y = -2.4;
const float BED_Y = -24.0;
float off_shore(vec2 p) { // metres out from the nearest quay
	vec2 a = max(abs(p) - vec2(312.0), vec2(0.0)), b = max(abs(p - vec2(870.0, 0.0)) - vec2(162.0, 192.0), vec2(0.0));
	return min(length(a), length(b));
}
float sand_width(vec2 p) { return 9.0 + 6.0 * sin(p.x * .021 + 1.7) + 5.0 * sin(p.y * .026 + .6) + 2.0 * sin((p.x - p.y) * .07); }
float sand_y(vec2 p) {
	float s = sand_width(p) - off_shore(p), out_ = max(-s, 0.0);
	return max(min(SEA_Y + s * .1 - .0045 * out_ * out_, -1.12), BED_Y);
}
// Evaluate the breaker along the coast, so its timing stays constant across the beach slope.
vec2 inland_dir(vec2 p) {
	vec2 a = clamp(p, vec2(-312.), vec2(312.)) - p;
	vec2 b = clamp(p, vec2(708., -192.), vec2(1032., 192.)) - p;
	vec2 v = dot(a,a) < dot(b,b) ? a : b;
	return v / max(length(v), .001);
}
float surf_phase(vec2 p, vec2 inland) {
	vec2 coast = p + inland * off_shore(p);
	return fract(TIME * .15 + noise(coast * .032) * .54 + noise(coast * .105 + 7.) * .085);
}
// Signed height where the leading edge meets the sand. The incoming slope
// matches the start of the run-up and the wash turns around at its high point.
float surf_front(float phase) {
	return phase < .66 ? (phase - .66) * .924 : .1 * sin((phase - .66) * 9.239978);
}
float froth(vec2 q, float footprint) {
	float pattern = noise(q * 1.4) * .45 + noise(q * 4.7) * .33 + noise(q * 13.) * .22;
	return mix(pattern, .5, smoothstep(.05, .42, footprint));
}
float surf_foam(vec2 p, vec2 inland, float phase, float front, float gap, float footprint) {
	// Invert the beach slope so bubbles travel with the front, including on the ebb.
	float travel = front >= 0. ? front * 10. : front * 2. / (.1 + sqrt(.01 - .018 * front));
	vec2 q = p - inland * travel;
	float life = smoothstep(.015, .32, phase) * (1. - smoothstep(.87, 1., phase));
	float lace = froth(q, footprint);
	float d = gap + (lace - .5) * .035;
	float lip = 1. - smoothstep(.003, .036 + footprint * .035, abs(d));
	float tail = exp(-max(d, 0.) * 11.) * smoothstep(-.012, .04, d);
	return life * clamp(lip * (.38 + lace) + tail * smoothstep(.29,.67,lace), 0., .94);
}
