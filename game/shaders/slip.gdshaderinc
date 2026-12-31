global uniform vec4 slip;    // from her true place to where this picture shows her
global uniform vec4 slip_at; // her true place. The numbers are those of glide.gd
vec3 carried(vec3 at) { return slip.xyz * (1.0 - smoothstep(4.0, 13.0, distance(at, slip_at.xyz) / max(1.0, slip_at.w))); }
