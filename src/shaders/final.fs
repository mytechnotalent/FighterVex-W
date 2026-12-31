#version 430
// FighterVex final picture, pixels. Joins several pixels of the scene to one pixel
// of the monitor. This happens in linear color, so edges become truly smooth.

uniform sampler2D Picture;
// Pixels of the scene per pixel of the monitor, along each axis.
uniform int Scale;

out vec4 Color;

void main() {
    ivec2 Start = ivec2(gl_FragCoord.xy) * Scale;
    vec3 Sum = vec3(0.0);
    for (int Y = 0; Y < Scale; Y++)
        for (int X = 0; X < Scale; X++)
            Sum += min(texelFetch(Picture, Start + ivec2(X, Y), 0).rgb, vec3(1.0));
    vec3 Mixed = pow(Sum / float(Scale * Scale), vec3(1.0 / 2.2));
    // Noise below one step of color hides bands in dark places.
    float Noise = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
    Color = vec4(Mixed + (Noise - 0.5) / 255.0, 1.0);
}
