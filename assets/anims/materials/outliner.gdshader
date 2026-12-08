shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0,0.0,0.0,1.0);
uniform float outline_width = 1.0;

void fragment() {
	vec2 step = TEXTURE_PIXEL_SIZE * outline_width;
	// the area that is having TEXTURE at WHICH UV
	float self_a = texture(TEXTURE,UV).a;
	//the right outside of that area
	float right_a = texture(TEXTURE,UV + vec2(step.x,0.0)).a;
	float left_a = texture(TEXTURE,UV - vec2(step.x,0.0)).a;
	float up_a = texture(TEXTURE,UV - vec2(0.0,step.y)).a;
	float down_a = texture(TEXTURE,UV + vec2(0.0,step.y)).a;
	float neighbour_a = max(max(left_a,right_a),max(up_a,down_a));
	if (self_a == 0.0 && neighbour_a > 0.0) 
	{
		
		
		COLOR = outline_color;
		
	}
}
