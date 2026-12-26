#version 460 core

// A piece of glass in the shape of a capsule. It is laid over what is already
// on the screen: it bends that picture near its rim like a lens, and keeps its
// brightness in a range where the letters on the glass can be read.

#include <flutter/runtime_effect.glsl>

precision highp float;

// Set by the engine: the size and the picture of what is behind the glass.
uniform vec2 uSize;
uniform sampler2D uBehind;

// The capsule on the screen: left, top, width, height. All lengths are in
// physical pixels.
uniform vec4 uShape;

// How wide the bent rim is, how far it bends, how much larger the middle is
// shown, and how far red and blue drift apart at the rim.
uniform vec4 uLens;

// The colour of the glass, and how much of it there is.
uniform vec4 uTint;

// The darkest and the brightest the picture may be, and how colourful.
uniform vec3 uTone;

// The light under a finger: x, y, radius, strength.
uniform vec4 uGlow;

out vec4 fragColor;

float brightness(vec3 color) {
  return dot(color, vec3(0.2126, 0.7152, 0.0722));
}

vec3 dot_at(vec2 at) {
  vec2 uv = clamp(at / uSize, vec2(0.0), vec2(1.0));
#ifdef IMPELLER_TARGET_OPENGLES
  uv.y = 1.0 - uv.y;
#endif
  return texture(uBehind, uv).rgb;
}

// The engine hands over the picture without smoothing between its dots, and a
// larger or bent letter would get rough edges. This mixes the nearest four.
vec3 behind(vec2 at) {
  vec2 corner = floor(at - 0.5) + 0.5;
  vec2 part = at - corner;
  return mix(
      mix(dot_at(corner), dot_at(corner + vec2(1.0, 0.0)), part.x),
      mix(dot_at(corner + vec2(0.0, 1.0)), dot_at(corner + vec2(1.0)), part.x),
      part.y);
}

void main() {
  vec2 at = FlutterFragCoord().xy;
  vec2 halfSize = uShape.zw * 0.5;
  vec2 center = uShape.xy + halfSize;
  vec2 from = at - center;

  // The distance to the rim (negative inside) and the way out to it.
  float radius = min(halfSize.x, halfSize.y);
  vec2 straight = halfSize - vec2(radius);
  vec2 toAxis = from - clamp(from, -straight, straight);
  float far = max(length(toAxis), 0.0001);
  float depth = radius - far;
  vec2 outward = toAxis / far;

  // The rim is round like the edge of a lens: hardly any bend where the glass
  // is flat, more and more towards the edge.
  float slope = 1.0 - clamp(depth / max(uLens.x, 0.001), 0.0, 1.0);
  float bend = (1.0 - sqrt(max(1.0 - slope * slope, 0.0))) * uLens.y;

  vec2 seen = center + from / uLens.z - outward * bend;
  vec3 color;
  if (bend * uLens.w > 0.25) {
    vec2 drift = outward * bend * uLens.w;
    color = vec3(behind(seen - drift).r, behind(seen).g, behind(seen + drift).b);
  } else {
    color = behind(seen);
  }

  float light = brightness(color);
  vec3 colour = (color - light) * uTone.z;
  color = mix(uTone.x, uTone.y, light) + colour;
  color = mix(color, uTint.rgb, uTint.a);

  float glow = 1.0 - clamp(length(at - uGlow.xy) / max(uGlow.z, 0.001), 0.0, 1.0);
  color += glow * glow * uGlow.w;

  fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
