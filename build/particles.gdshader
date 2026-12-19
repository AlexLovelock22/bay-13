shader_type particles;
// Sparks, chips and glowing motes, sent one at a time by build/effects.gd.
// CUSTOM: how long it lives, spin (rad/s), size, size at the end (as a share of its size).

uniform float gravity = 9.8;
uniform float drag = 1.0;
uniform bool bounce = true;
uniform bool along_path = false; // point the way it's going
uniform float floor_height = 0.0;

void start() {
	USERDATA1 = vec4(0.0);
}

void process() {
	USERDATA1.x += DELTA;
	float age = USERDATA1.x / max(CUSTOM.x, 0.001);
	if (age >= 1.0) {
		ACTIVE = false;
	}
	VELOCITY.y -= gravity * DELTA;
	VELOCITY /= 1.0 + drag * DELTA;
	if (bounce && TRANSFORM[3].y < floor_height && VELOCITY.y < 0.0) {
		TRANSFORM[3].y = floor_height;
		VELOCITY *= vec3(0.6, -0.3, 0.6);
	}
	vec3 x = normalize(TRANSFORM[0].xyz);
	vec3 y = normalize(TRANSFORM[1].xyz);
	if (along_path) {
		y = normalize(VELOCITY + vec3(0.0, 0.0001, 0.0));
		x = normalize(cross(y, abs(y.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	} else if (CUSTOM.y > 0.0) {
		float a = CUSTOM.y * DELTA;
		vec3 turned = x * cos(a) + y * sin(a);
		y = normalize(y * cos(a) - x * sin(a) + cross(x, y) * a * 0.6);
		x = normalize(turned - y * dot(turned, y));
	}
	float size = CUSTOM.z * mix(1.0, CUSTOM.w, clamp(age, 0.0, 1.0));
	TRANSFORM[0].xyz = x * size;
	TRANSFORM[1].xyz = y * size;
	TRANSFORM[2].xyz = cross(x, y) * size;
}
