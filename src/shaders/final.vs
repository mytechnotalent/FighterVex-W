#version 430
// FighterVex final picture, corners. One triangle covers the whole screen.

void main() {
    vec2 Corner = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
    gl_Position = vec4(Corner * 2.0 - 1.0, 0.0, 1.0);
}
