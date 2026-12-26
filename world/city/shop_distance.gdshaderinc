// Shared screen-door transition. Use the main camera for shadow passes too.
instance uniform float landmark = 0.0;
varying vec3 shop_position;
varying flat vec3 street_eye;
float street_dither(vec2 pixel) {
	return fract(52.982 * fract(dot(pixel, vec2(.06711,.005837))));
}
bool beyond_shop(vec2 pixel) {
	return landmark < .5 && distance(shop_position, street_eye) > 55.0 + 10.0 * street_dither(pixel);
}
