global uniform vec4 slip;    // from her true place to where this picture shows her
global uniform vec4 slip_at; // her true place. The numbers are those of glide.gd
global uniform vec4 held;    // the same for the charge in her hands, on top: how it moves against her
global uniform vec4 held_at;
// Only for what is drawn in one batch. The glide moves a node of its own itself, and in both places it would move twice.
vec3 carried(vec3 at) { return slip.xyz * (1.0 - smoothstep(4.0, 13.0, distance(at, slip_at.xyz) / max(1.0, slip_at.w))) + held.xyz * (1.0 - smoothstep(1.2, 2.0, distance(at, held_at.xyz))); }
