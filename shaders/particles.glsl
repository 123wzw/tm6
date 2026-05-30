uniform float u_time;
uniform float u_rms;
uniform float u_spectralCentroid;
uniform vec2 u_resolution;

vec4 effect(vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords)
{
    vec2 uv = screen_coords / u_resolution;
    vec2 center = vec2(0.5);

    float particleIntensity = u_rms * 2.0;
    float freqColor = u_spectralCentroid / 22050.0;

    vec3 particleColor = vec3(0.0);
    float glow = 0.0;

    for (int i = 0; i < 5; i++) {
        float fi = float(i);
        float speed = 0.3 + fi * 0.15;
        float size = 0.02 + fi * 0.008;

        vec2 pos = center + vec2(
            sin(u_time * speed + fi * 1.7) * 0.3,
            cos(u_time * speed * 0.7 + fi * 2.3) * 0.25
        );

        float dist = length(uv - pos);
        float particle = size / (dist + 0.01);
        glow += particle * 0.15 * particleIntensity;

        vec3 c = vec3(
            0.3 + freqColor * 0.7,
            0.5 - freqColor * 0.3,
            0.8 - freqColor * 0.5
        );
        particleColor += c * particle * 0.1 * particleIntensity;
    }

    float sparkle = fract(sin(dot(uv * 100.0, vec2(12.9898, 78.233)) + u_time) * 43758.5453);
    sparkle = smoothstep(0.97, 1.0, sparkle) * particleIntensity;

    particleColor += vec3(sparkle) * vec3(0.9, 0.8, 0.5);

    float distFromCenter = length(uv - center);
    float radialGlow = exp(-distFromCenter * 3.0) * particleIntensity * 0.2;
    particleColor += vec3(radialGlow) * vec3(0.2, 0.4, 0.8);

    return vec4(particleColor, 0.6 * particleIntensity);
}
