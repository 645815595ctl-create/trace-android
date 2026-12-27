#include <flutter/runtime_effect.glsl>

// Trace, original rounded optical surface. The first size & sampler are
// provided by Impeller in device pixels. All design distances are logical.
uniform vec2 uSize;
uniform float uDpr;
uniform float uRadius;
uniform float uCenter;
uniform float uWidth;
uniform float uPress;
uniform float uNight;
uniform vec4 uBox;
uniform sampler2D uInput;
out vec4 fragColor;

vec3 edge(vec2 p, vec2 halfBox, float radius) {
    vec2 q = abs(p) - (halfBox - radius);
    vec2 corner = max(q, vec2(0.0));
    float len = length(corner);
    float dist = len + min(max(q.x,q.y),0.0) - radius;
    vec2 n = len > .0001 ? corner / max(len, .0001)
        : (q.x > q.y ? vec2(1.,0.) : vec2(0.,1.));
    return vec3(n * sign(p), dist);
}

// Inward displacement follows a rounded lip, not a uniform zoom.
float bend(float depth, float bevel) {
    float a = clamp(1.0-depth/bevel, 0.0, 1.0);
    return a*a*(1.7-.7*a);
}
vec4 sampleAt(vec2 px) {
    vec2 uv = clamp(px, vec2(.5), uSize - .5) / uSize;
#ifdef IMPELLER_TARGET_OPENGLES
    uv.y = 1.0 - uv.y;
#endif
    return texture(uInput,uv);
}
void main(){
    vec2 pixel = FlutterFragCoord().xy;
    vec2 halfBox = uBox.zw*.5;
    // Impeller may hand us the complete parent texture, not the clip.
    vec2 start = uBox.xy;
    if (all(lessThan(abs(uSize-uBox.zw*uDpr),vec2(2.)))) start=vec2(0.);
    vec2 p = pixel/uDpr-start-halfBox;
    float r = min(min(halfBox.x,halfBox.y),uRadius);
    vec3 outer = edge(p,halfBox,r);
    float rim = bend(-outer.z,min(14.0,r*.60));
    vec2 shift = -outer.xy * rim * min(8.5,r*.32);
    float inner = 0.0;
    float fill = 0.0;
    vec2 normal = outer.xy;
    float hair = 1.0-smoothstep(.08,1.0,abs(outer.z+.8));
    if(uWidth > .001) {
        vec2 h = vec2(max(1.,uWidth * halfBox.x),halfBox.y-mix(5.,3.,uPress));
        vec2 v = p-vec2((2.0*uCenter-1.0)*halfBox.x,0.);
        vec3 lens = edge(v,h,min(h.x,h.y));
        fill = 1.-smoothstep(-.6,.6,lens.z);
        inner = bend(-lens.z,min(15.,h.y*.76))*fill;
        // A shallow central magnifier blends into the steep curved edge.
        shift = mix(shift, -v*(.087+.07*uPress) - lens.xy*inner*(8.7+4.1*uPress),fill);
        normal = mix(normal,lens.xy,fill);
        hair = max(hair,1.-smoothstep(.08,1.18,abs(lens.z+.68)));
    }
    float slope = mix(rim,inner,fill);
    vec2 origin = pixel+shift*uDpr;
    vec2 fringe = normal*(.50*slope*uDpr);
    vec4 src = sampleAt(origin);
    src.r = sampleAt(origin-fringe).r;
    src.b = sampleAt(origin+fringe).b;
    vec3 paper = mix(vec3(1.,.975,.924),vec3(.119,.099,.094),uNight);
    vec3 amber = mix(vec3(1.,.750,.566),vec3(.48,.249,.158),uNight);
    float sky = clamp(.5-.5*p.y/halfBox.y,0.,1.);
    vec3 dye = mix(paper,amber,fill*(.62-.23*sky));
    // Keep a readable core. The perimeter transmits more of the scene.
    float coating = mix(.54,.11,slope) - uPress*.09*fill;
    vec3 rgb = mix(src.rgb,dye,coating);
    float facing = dot(normal,vec2(-.558,-.83));
    float shine = pow(max(facing,0.),4.)+.69*pow(max(-facing,0.),6.);
    rgb += (sky*sky*.065+shine*slope*.31)*vec3(.98,.99,1.);
    rgb *= 1.-.12*slope*(1.-shine);
    rgb = mix(rgb,vec3(1.,.965,.914),hair*(.16+.68*shine));
    fragColor = vec4(clamp(rgb,0.,1.),1.);
}
