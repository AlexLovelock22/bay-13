// Bends a bridge piece along its road (build/bridges.gd, _lay). The piece is modelled straight, along x; its x 0 goes to where it's
// placed, and its x bend_long to bend_to from there, on a smooth curve that sets off along bend_from_way and arrives along
// bend_to_way. What's upright stays upright. With bend_long 0 it's left as it is.

instance uniform vec3 bend_to = vec3(0.0);
instance uniform vec3 bend_from_way = vec3(0.0);
instance uniform vec3 bend_to_way = vec3(0.0);
instance uniform float bend_long = 0.0;

void bend(inout vec3 vertex, inout vec3 normal, inout vec3 tangent) {
	if (bend_long == 0.0) {
		return;
	}
	float t = vertex.x / bend_long;
	vec3 along = t * (1.0 - t) * (1.0 - t) * bend_from_way + t * t * (3.0 - 2.0 * t) * bend_to + t * t * (t - 1.0) * bend_to_way;
	vec3 way = (1.0 - t) * (1.0 - 3.0 * t) * bend_from_way + 6.0 * t * (1.0 - t) * bend_to + t * (3.0 * t - 2.0) * bend_to_way;
	way *= sign(bend_long); // which way the kit's x goes
	float level = length(way.xz);
	vec3 x = vec3(way.x, 0.0, way.z) / level;
	float slope = way.y / level;
	vec3 z = vec3(-x.z, 0.0, x.x);
	vertex = along + vec3(0.0, vertex.y, 0.0) + z * vertex.z;
	normal = normalize(x * (normal.x - slope * normal.y) + vec3(0.0, normal.y, 0.0) + z * normal.z);
	tangent = normalize((x + vec3(0.0, slope, 0.0)) * tangent.x + vec3(0.0, tangent.y, 0.0) + z * tangent.z);
}
