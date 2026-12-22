#pragma once
#include "Pose14.h"
namespace AoT::Pose {
namespace Pose14 {
inline Transform Blend(const Transform& base,const Transform& target,float weight){
 const float f=std::clamp(weight,0.f,1.f);
 if(f<=0)return base;
 if(f>=1)return target;
 Transform out;
 for(int j=0;j<4;++j){out.t[j]=std::lerp(base.t[j],target.t[j],f);out.s[j]=std::lerp(base.s[j],target.s[j],f);}
 float dot=0;for(int j=0;j<4;++j)dot+=base.q[j]*target.q[j];
 const float sign=dot<0?-1.f:1.f;dot=std::clamp(std::abs(dot),0.f,1.f);
 float a=1-f,b=f;
 if(dot<.999999f){const float angle=std::acos(dot),inverse=1/std::sin(angle);a=std::sin((1-f)*angle)*inverse;b=std::sin(f*angle)*inverse;}
 float length=0;for(int j=0;j<4;++j){out.q[j]=a*base.q[j]+b*sign*target.q[j];length+=out.q[j]*out.q[j];}
 const float inverse=1/std::sqrt(length);for(float& v:out.q)v*=inverse;
 return out;
}
}
}  // namespace AoT::Pose
