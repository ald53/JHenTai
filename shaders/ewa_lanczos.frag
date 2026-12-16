#include <flutter/runtime_effect.glsl>

uniform vec2 origin;
uniform vec2 pixelsPerUnit;
uniform vec2 sourceSize;
uniform float antiRing;
uniform float mode;
uniform float inverseWidth;
uniform sampler2D page;
out vec4 fragColor;

// Radial three-lobe EWA Lanczos for scaling. With a,b,c the
// first three positive J1 roots, t=(pi*r/c)^2. Factor the exact zeros out
// of jinc(c*sqrt(t))*jinc(a*sqrt(t)) and fit the smooth remainder.
// jinc(x)=2*J1(x)/x. Absolute weight error < 0.000005 over the support.
float weight(float t) {
    if (mode == 2.0) {
        // Hann-windowed Jinc. Factor out the triple zero at the boundary.
        float h = ((-0.07061642*t + 0.45324733)*t - 1.44922649)*t + 3.07609146;
        h = ((h*t - 4.66867269)*t + 4.93469127)*t - 3.25242697;
        h = (h*t + 0.99999833)*(1.0-t);
        return h*(1.0-7.04942520*t)*(1.0-2.10285859*t)*(1.0-t)*(1.0-t);
    }
    float p = ((-0.14046537*t + 0.85175119)*t - 2.51248325)*t + 4.81869818;
    p = ((p*t - 6.53158047)*t + 6.14926913)*t - 3.62011455;
    p = p*t + 0.99999619;
    return p * (1.0 - 7.04942520*t) * (1.0 - 2.10285859*t) * (1.0-t) * (1.0-t);
}

// Mitchell-Netravali (B=C=1/3) and Catmull-Rom (B=0, C=1/2).
float cubic(float x) {
    if (mode == 3.0) {
        return x < 1.0 ? ((21.0*x-36.0)*x*x+16.0)/18.0
                       : (((-7.0*x+36.0)*x-60.0)*x+32.0)/18.0;
    }
    return x < 1.0 ? (1.5*x-2.5)*x*x+1.0
                   : ((-0.5*x+2.5)*x-4.0)*x+2.0;
}

void main() {
    vec2 uv = (FlutterFragCoord().xy - origin) * pixelsPerUnit;
    vec2 base = floor(uv - 0.5) + 0.5;
    vec2 center = floor(uv) + 0.5;
    vec4 lo = vec4(1.0);
    vec4 hi = vec4(0.0);
    vec4 sum = vec4(0.0);
    float total = 0.0;
    bool separable = mode == 3.0 || mode == 4.0;
    for (int y = -5; y <= 5; y++) {
        for (int x = -5; x <= 5; x++) {
            vec2 pos = center + vec2(float(x), float(y));
            vec2 delta = abs(pos - uv) * inverseWidth;
            float t = dot(delta, delta) * 0.09535899978;
            if (separable ? max(delta.x,delta.y)<2.0 : t < 1.0) {
                vec2 pixel = clamp(pos, vec2(0.5), sourceSize - vec2(0.5));
                vec4 sampleColor = texture(page, pixel / sourceSize);
                float w = separable ? cubic(delta.x)*cubic(delta.y) : weight(t);
                sum += w * sampleColor;
                total += w;
                // The four surrounding texels set the local anti-ringing bounds.
                vec2 d = abs(pos - (base + 0.5));
                if (max(d.x, d.y) < 1.0) {
                    lo = min(lo, sampleColor);
                    hi = max(hi, sampleColor);
                }
            }
        }
    }
    vec4 color = sum / total;
    color = mix(color, clamp(color, lo, hi), antiRing);
    float alpha = clamp(color.a, 0.0, 1.0);
    fragColor = vec4(clamp(color.rgb, vec3(0.0), vec3(alpha)), alpha);
}
