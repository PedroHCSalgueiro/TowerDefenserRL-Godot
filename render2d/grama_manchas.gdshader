shader_type canvas_item;
// Manchas de grama clara e escura (IlhaView): multiplica a cor do tile pelo tom da mancha naquele ponto.
// `manchas` guarda o ruído (0 = escura, 1 = clara) do retângulo `origem`..`origem + tamanho`, em pixels da arte.

uniform sampler2D manchas : filter_linear, repeat_disable;
uniform vec2 origem;
uniform vec2 tamanho;
uniform vec3 claro = vec3(1.10, 1.10, 0.92);
uniform vec3 escuro = vec3(0.84, 0.90, 0.88);

varying vec2 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	// COLOR já chega multiplicado pela cor da textura
	vec4 c = COLOR;
	float k = texture(manchas, (mundo - origem) / tamanho).r * 2.0 - 1.0;
	vec3 f = k > 0.0 ? mix(vec3(1.0), claro, k) : mix(vec3(1.0), escuro, -k);
	COLOR = vec4(c.rgb * f, c.a);
}
