#version 430
// FighterVex scene, corners. Turns places on the map into places on the screen.
// View holds the eye, then the axes right, up and forward. Right and up are
// already divided by the width of the view, so no matrix is needed.

layout(location = 0) in vec3 Place;
layout(location = 1) in vec2 Picture;
layout(location = 2) in float Light;

uniform vec3 View[4];

out vec3 Way;
out vec2 Spot;
out float Glow;

// Nothing nearer than this is drawn, in map units.
const float NEAR = 1.0;

void main() {
    Way = Place - View[0];
    Spot = Picture;
    Glow = Light;
    float Far = dot(View[3], Way);
    // There is no far end: the depth only comes close to 1.
    gl_Position = vec4(dot(View[1], Way), dot(View[2], Way), Far - 2.0 * NEAR, Far);
}
