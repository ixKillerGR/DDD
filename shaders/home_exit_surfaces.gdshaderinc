// Editable correspondences, not a recovered camera lens or measured wall height.
uniform vec2 corner_image;
uniform vec2 corner_room;
uniform float wall_units_per_pixel;
uniform vec2 floor_front; // Last artwork row, corresponding Room y
uniform float vanishing_x;
uniform float return_slope;
uniform float baseboard_height_px;
uniform vec4 frame_rect; // Authored object bounds in composition pixels
instance uniform bool door_receiver = false;

float rect_distance(vec2 p, vec2 low, vec2 high) {
	return length(max(max(low - p, p - high), vec2(0.0)));
}

struct ExitSurface { vec3 position; vec3 normal; float junction; bool floor_surface; };

ExitSurface exit_surface(vec2 image_px, vec2 uv) {
	// Selection scales the sprite visually. Its surface coordinates remain
	// attached to the door, including the frame and the hardware.
	vec2 q = door_receiver ? frame_rect.xy + uv * frame_rect.zw : image_px;
	float seam = corner_image.y + max(corner_image.x - q.x, 0.0) * return_slope;
	bool floor_surface = q.y > seam && !door_receiver;
	bool side = q.x < corner_image.x && !floor_surface;
	float base_y = floor_surface ? q.y : seam;
	float horizon = corner_image.y - (vanishing_x - corner_image.x) * return_slope;
	float ratio = (corner_image.y - horizon) / max(base_y - horizon, 1.0);
	// Homography in the floor plane. The diagonal return seam maps to
	// constant Room X, and its endpoints meet both adjoining planes.
	float x_on_wall = vanishing_x + (q.x - vanishing_x) * ratio;
	float room_x = corner_room.x - (x_on_wall - corner_image.x) * wall_units_per_pixel;
	float front_ratio = (corner_image.y - horizon) / (floor_front.x - horizon);
	float from_wall = (corner_room.y - floor_front.y) * (1.0 - ratio) / (1.0 - front_ratio);
	float height = max(base_y - q.y, 0.0) * ratio * wall_units_per_pixel;
	vec3 p = vec3(room_x, corner_room.y - floor_line_y - from_wall, height);
	vec3 normal = floor_surface ? vec3(0,0,1) : (side ? vec3(-1,0,0) : vec3(0,-1,0));
	float side_gap = max(corner_room.x - room_x, 0.0);
	float joint_distance = floor_surface ? min(side_gap, from_wall)
			: min(height, side ? from_wall : side_gap);
	float junction = 0.38 * exp(-joint_distance / 1.7);
	if (!floor_surface && height < baseboard_height_px * wall_units_per_pixel && !door_receiver) {
		p.xy += normal.xy * 0.16; // Slightly proud skirting; outline already in the art.
	}
	if (door_receiver) {
		// Authored jamb at 7%/94% and head at 3.5%. The painted panel and
		// peephole keep their baked detail. The knob is a shallow matte cap.
		bool jamb = uv.x < 0.071 || uv.x > 0.938 || uv.y < 0.035;
		p.y -= jamb ? 0.36 : 0.09;
		vec2 knob = (uv - vec2(0.860, 0.513)) / vec2(0.040, 0.021);
		float radius = dot(knob, knob);
		if (radius < 1.0) {
			float cap = sqrt(1.0 - radius);
			p.y -= 0.55 * cap;
			normal = normalize(vec3(-0.35 * knob.x, -1.0, -0.35 * knob.y));
		}
	} else {
		// Frame perimeter on plaster and threshold footprint on the floor.
		vec2 at_wall = floor_surface ? vec2(x_on_wall, corner_image.y) : q;
		float frame_gap = rect_distance(at_wall, frame_rect.xy, frame_rect.xy + frame_rect.zw)
				* wall_units_per_pixel;
		if (floor_surface) { frame_gap = length(vec2(frame_gap, from_wall)); }
		junction = max(junction, 0.26 * exp(-frame_gap / 0.7));
	}
	return ExitSurface(p, normal, junction, floor_surface);
}
