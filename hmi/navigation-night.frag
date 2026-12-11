#version 440
layout(location=0) in vec2 qt_TexCoord0;
layout(location=0) out vec4 fragColor;
layout(std140,binding=0) uniform buf { mat4 qt_Matrix; float qt_Opacity; };
layout(binding=1) uniform sampler2D source;
void main() {
    vec4 pixel = texture(source, qt_TexCoord0);
    vec3 c = pixel.rgb;
    float luma = dot(c, vec3(.2126,.7152,.0722));
    vec3 dark = mix(vec3(.10,.15,.19), vec3(.25,.33,.39), smoothstep(.78,1.,luma));
    dark = mix(dark, vec3(.74,.81,.85), 1.-smoothstep(.20,.79,luma));
    float park = smoothstep(.035,.12,c.g-c.r)*smoothstep(.035,.16,c.g-c.b);
    dark = mix(dark, vec3(.105,.21,.18), park);
    float water = smoothstep(.035,.15,c.b-c.r)*smoothstep(.02,.12,c.g-c.r);
    dark = mix(dark, vec3(.09,.25,.34), water);
    float arterial = smoothstep(.08,.26,c.r-c.b)*smoothstep(.04,.18,c.r-c.g);
    dark = mix(dark,vec3(.39,.33,.28),arterial);
    float route = smoothstep(.32,.52,c.b-c.r)*smoothstep(.12,.28,c.b-c.g);
    dark = mix(dark,vec3(.22,.77,1.),route);
    float pin = smoothstep(.42,.57,c.r-c.g)*smoothstep(.42,.57,c.r-c.b);
    fragColor = vec4(mix(dark,vec3(1.,.40,.36),pin), pixel.a)*qt_Opacity;
}
