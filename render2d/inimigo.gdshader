shader_type canvas_item;
// Material único de todos os inimigos 2D (um ShaderMaterial só, para centenas na tela). O dado de cada
// inimigo vem no self_modulate dele:
//   r = piscar (0 a 1): pinta o desenho de uma cor, mantendo o recorte;
//   g = contorno (0 a 1): acende 1 pixel de borda em volta do desenho;
//   b = 0 no dano (branco, contorno de elite) e 1 na luz do núcleo (azul claro, contorno azul);
//   a = transparência.
uniform vec4 cor_dano : source_color = vec4(1.0);
uniform vec4 cor_luz : source_color = vec4(1.0);
uniform vec4 contorno_elite : source_color = vec4(1.0);
uniform vec4 contorno_luz : source_color = vec4(1.0);

varying vec4 dado;

void vertex() {
	// no vertex, COLOR já vem multiplicado pelo modulate e pelo self_modulate do nó
	dado = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	c.rgb = mix(c.rgb, mix(cor_dano.rgb, cor_luz.rgb, dado.b), dado.r);
	if (dado.g > 0.0 && c.a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float viz = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
				max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
		if (viz > 0.5) {
			c = vec4(mix(contorno_elite.rgb, contorno_luz.rgb, dado.b), dado.g);
		}
	}
	c.a *= dado.a;
	COLOR = c;
}
