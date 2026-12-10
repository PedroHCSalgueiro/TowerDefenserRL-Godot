shader_type canvas_item;
// Pinta o desenho de uma cor (branco no dano, luz do núcleo ao sugar), mantendo o contorno (alfa) igual.
// "contorno" acende 1 pixel de borda em volta do desenho, na cor "cor_contorno".
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 cor : source_color = vec4(1.0);
uniform float contorno : hint_range(0.0, 1.0) = 0.0;
uniform vec4 cor_contorno : source_color = vec4(1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb = mix(c.rgb, cor.rgb, flash);
	if (contorno > 0.0 && c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float viz = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
				max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
		if (viz > 0.5) {
			c = vec4(cor_contorno.rgb, contorno);
		}
	}
	COLOR = c;
}
