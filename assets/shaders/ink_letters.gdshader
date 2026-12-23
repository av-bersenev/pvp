shader_type canvas_item;
// Лицо рисованных букв (PhraseOverlay): светлый верх, тёмный или раскалённый низ и косая штриховка пером.
uniform vec4 top : source_color = vec4(0.75, 1.0, 0.75, 1.0);
uniform vec4 middle : source_color = vec4(0.35, 0.8, 0.5, 1.0);
uniform vec4 low : source_color = vec4(0.25, 0.65, 0.4, 1.0);
uniform vec4 ink : source_color = vec4(0.05, 0.3, 0.2, 1.0);
uniform float height = 100.0; // высота строки: от неё считаются переход цвета и шаг штриховки
varying vec2 at;

void vertex() {
	at = VERTEX + vec2(0.0, height * 0.88); // буква рисуется от своей базовой линии вверх
}

void fragment() {
	float v = clamp(at.y / height, 0.0, 1.0);
	vec3 c = mix(mix(top.rgb, middle.rgb, smoothstep(0.12, 0.45, v)), low.rgb, smoothstep(0.62, 0.95, v));
	float wave = sin(at.x * 0.09) * 1.2 + sin(at.y * 0.13 + at.x * 0.03) * 1.4;
	float line = abs(fract((at.x + at.y * 1.25 + wave) / (height * 0.085)) - 0.5) * 2.0;
	float gap = 0.5 + 0.5 * sin(at.x * 0.071 + at.y * 0.053); // штрихи местами прерываются
	c = mix(c, ink.rgb, smoothstep(0.62, 0.9, line) * (0.18 + 0.4 * gap));
	COLOR = vec4(c, COLOR.a);
}
