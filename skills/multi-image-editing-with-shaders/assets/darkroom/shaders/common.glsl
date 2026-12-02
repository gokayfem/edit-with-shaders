#version 300 es
precision highp float;
precision highp int;
in vec2 vUV;
out vec4 outputColor;
uniform sampler2D uPlate;
uniform sampler2D uMatte;
uniform vec2 uSize;
uniform vec2 uLensCenter;
uniform float uLensRadius;
uniform float uPhase;
uniform float uMix;
uniform int uView;
uniform int uCustom;
uniform float uWipe;

vec3 plate(vec2 uv) { return texture(uPlate, clamp(uv, 0.0, 1.0)).rgb; }
vec2 lensCoord(vec2 uv) { return (uv - uLensCenter) * uSize / (uLensRadius * uSize.y); }
float matte(vec2 uv) { return texture(uMatte, vec2(uv.x, 1.0-uv.y)).r; }
