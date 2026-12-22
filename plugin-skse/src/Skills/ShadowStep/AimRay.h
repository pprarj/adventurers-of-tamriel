#pragma once
#include <algorithm>
#include <cmath>

#include "Skills/ShadowStep/Landing.h"

// The Shadow Step's own aim ray (D1614): the engine crosshair pick does not
// reach a far actor, so the skill tests the view ray against each candidate's
// upright body segment, feet to head, and keeps the nearest one it passes.
namespace ShadowAim {
using ShadowLanding::Vec;
inline float Dot(Vec a,Vec b){return a.x*b.x+a.y*b.y+a.z*b.z;}
struct Approach {float along{-1.f},miss{-1.f};};
// Closest approach between the ray origin+dir*t (t in [0,length], dir unit)
// and the segment a..b, clamped on both. Returns t and the gap there.
inline Approach Closest(Vec origin,Vec dir,float length,Vec a,Vec b){
    if(!(length>0.f))return {};
    const Vec d1=dir*length,d2=b-a,r=origin-a;
    const float aa=Dot(d1,d1),e=Dot(d2,d2),f=Dot(d2,r),c=Dot(d1,r),bb=Dot(d1,d2);
    float s=0.f,t=0.f;
    if(e<=1e-4f){s=std::clamp(-c/aa,0.f,1.f);}
    else{
        const float denom=aa*e-bb*bb;
        s=denom>1e-6f*aa*e?std::clamp((bb*f-c*e)/denom,0.f,1.f):0.f;
        t=(bb*s+f)/e;
        if(t<0.f){t=0.f;s=std::clamp(-c/aa,0.f,1.f);}
        else if(t>1.f){t=1.f;s=std::clamp((bb-c)/aa,0.f,1.f);}
    }
    const Vec gap=(origin+d1*s)-(a+d2*t);
    return {s*length,std::sqrt(Dot(gap,gap))};
}
// The gap the reticle may leave around the body: its radius plus a small
// fixed margin and about 1.1 degrees of aim, so a far target stays aimable.
inline float Tolerance(float radius,float along){return radius+8.f+.02f*along;}
}
