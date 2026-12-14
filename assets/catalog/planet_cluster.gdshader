shader_type spatial;
render_mode diffuse_burley;

// UV.x retains the append-only material slot. UV.y selects a species row.
// UV2 carries individual shade and the authored corner occlusion.
// Far crowns deliberately omit tiny wind motion.
#include "res://assets/catalog/planet_surface_detail.gdshaderinc"

uniform float voxel_occlusion_strength : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	float slot = floor(UV.x * 32.0);
	vec3 color = planet_palette_color(UV);
	if ((slot >= 0.0 && slot <= 3.0) || (slot >= 20.0 && slot <= 22.0)) {
		// Use the mean tint without adding noise in the merged coordinate frame.
		color = planet_leaf_tint(color, slot, 0.0, 0.0);
	}
	ALBEDO = color * UV2.x;
	ROUGHNESS = 0.92;
	AO = mix(1.0, UV2.y, voxel_occlusion_strength);
	AO_LIGHT_AFFECT = 0.12;
}
