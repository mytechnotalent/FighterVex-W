#version 430
// FighterVex scene, pixels. All light is calculated in linear color.

in vec3 Way;
in vec2 Spot;
in float Glow;

uniform sampler2D Picture;
// Repeats of the sky around the player, or 0 for a normal surface.
uniform float Sky;
// Light of a shot next to the player, 0 without a shot.
uniform float Flash;

out vec4 Color;

const float TURN = 6.28318531;

// Part of the picture, from the top, that also covers the zenith.
const float CLOUDS = 0.4;
// Color of the light of a shot.
const vec3 FIRE = vec3(1.0, 0.72, 0.42);

vec3 Linear(vec3 Stored) {
    return pow(Stored, vec3(2.2));
}

// Around the player, the sky lies on a cylinder that moves along.
vec3 SkySide(float Up) {
    float Side = atan(Way.y, Way.x) / TURN;
    return Linear(textureLod(Picture, vec2(-Side * Sky, clamp(0.72 - Up * 0.6, 0.004, 0.996)), 0.0).rgb);
}

// Overhead, it lies on a level sheet, because a cylinder has no lid. The upper
// part of the picture is used forward and backward, so no edge shows.
vec3 SkySheet(vec2 Place) {
    vec2 Size = vec2(textureSize(Picture, 0));
    vec2 Sheet = Place * Sky / TURN * vec2(1.0, Size.x / Size.y);
    float Row = abs(fract(Sheet.y / (2.0 * CLOUDS)) * 2.0 - 1.0) * CLOUDS;
    return Linear(textureLod(Picture, vec2(Sheet.x, Row + 0.004), 0.0).rgb);
}

// A second sheet, turned and larger, hides the mirrored rows of the first one.
vec3 SkyTop() {
    vec2 Place = Way.xy / Way.z;
    vec2 Turned = mat2(0.55, 0.38, -0.38, 0.55) * Place + vec2(1.7, 0.9);
    float Part = 0.5 + 0.35 * sin(Place.x * 2.3 + 0.8) * cos(Place.y * 1.9 - 0.5);
    return mix(SkySheet(Place), SkySheet(Turned), Part);
}

vec3 SkyColor() {
    float Up = Way.z / max(length(Way.xy), 0.0001);
    float Lid = smoothstep(0.55, 1.15, Up);
    if (Lid <= 0.0) return SkySide(Up);
    return mix(SkySide(Up), SkyTop(), Lid);
}

// Dark rooms swallow light sooner than bright ones, like in the old games.
float Brightness() {
    float Level = clamp(Glow, 0.0, 1.0);
    float Reach = mix(160.0, 5000.0, Level * Level);
    return Level * Level * 1.25 * (0.35 + 0.65 / (1.0 + length(Way) / Reach));
}

void main() {
    if (Sky > 0.0) {
        Color = vec4(SkyColor(), 1.0);
        return;
    }
    vec4 Pixel = texture(Picture, Spot);
    if (Pixel.a < 0.5) discard;
    // Clear pixels are black, so dividing by the opacity removes dark edges.
    vec3 Paint = Linear(min(Pixel.rgb / Pixel.a, vec3(1.0)));
    float Near = length(Way) / 110.0;
    Color = vec4(Paint * (Brightness() + FIRE * Flash / (1.0 + Near * Near)), 1.0);
}
