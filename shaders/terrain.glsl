uniform float u_time;
uniform float u_terrainHeight;
uniform float u_vegetationDensity;
uniform float u_enemyFrequency;
uniform float u_colorShift;
uniform float u_rms;
uniform vec2 u_resolution;

vec4 effect(vec4 color, Image texture, vec2 texture_coords, vec2 screen_coords)
{
    vec2 uv = screen_coords / u_resolution;

    float terrainH = u_terrainHeight;
    float vegD = u_vegetationDensity;
    float enemyF = u_enemyFrequency;

    vec3 deepWater = vec3(0.05, 0.1, 0.25);
    vec3 shallowWater = vec3(0.1, 0.2, 0.4);
    vec3 sand = vec3(0.76, 0.7, 0.5);
    vec3 grass = vec3(0.2, 0.5, 0.15);
    vec3 forest = vec3(0.1, 0.35, 0.08);
    vec3 rock = vec3(0.4, 0.38, 0.35);
    vec3 snow = vec3(0.9, 0.92, 0.95);

    float h = terrainH;

    vec3 terrainColor;
    if (h < 0.2) {
        terrainColor = mix(deepWater, shallowWater, h / 0.2);
    } else if (h < 0.3) {
        terrainColor = mix(shallowWater, sand, (h - 0.2) / 0.1);
    } else if (h < 0.5) {
        terrainColor = mix(sand, grass, (h - 0.3) / 0.2);
        terrainColor = mix(terrainColor, forest, vegD * (h - 0.3) / 0.2);
    } else if (h < 0.75) {
        terrainColor = mix(grass, rock, (h - 0.5) / 0.25);
        terrainColor = mix(terrainColor, forest * 1.2, vegD * 0.5);
    } else {
        terrainColor = mix(rock, snow, (h - 0.75) / 0.25);
    }

    float wavePattern = sin(uv.x * 20.0 + u_time * 2.0) * sin(uv.y * 15.0 + u_time * 1.5);
    terrainColor += vec3(0.02, 0.03, 0.05) * wavePattern * u_rms * 0.5;

    float colorShiftAmount = u_colorShift;
    terrainColor.r += colorShiftAmount * 0.15;
    terrainColor.b += colorShiftAmount * 0.1;
    terrainColor.g -= colorShiftAmount * 0.05;

    float enemyPulse = sin(u_time * 6.0) * 0.5 + 0.5;
    terrainColor += vec3(0.3, 0.05, 0.05) * enemyF * enemyPulse * 0.3;

    vec2 center = uv - 0.5;
    float vignette = 1.0 - dot(center, center) * 1.2;
    terrainColor *= vignette;

    return vec4(terrainColor, 1.0);
}
