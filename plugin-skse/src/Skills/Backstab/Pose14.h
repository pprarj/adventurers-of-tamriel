#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
namespace Pose14 {
inline constexpr std::size_t bones=99,frames=61;
struct Joint {float t[3];float q[4];};
struct alignas(16) Transform {float t[4];float q[4];float s[4];};
static_assert(sizeof(Transform)==48);
extern const Joint male[frames][bones],female[frames][bones];
extern const char* const names[bones];
extern const int parents[bones];
extern const char* const maleSourceHash;
extern const char* const femaleSourceHash;
inline void Sample(bool isFemale,float time,std::array<Transform,bones>& out){
 const float frame=std::clamp(time,0.f,2.5f)*24.f;
 const auto frameA=static_cast<std::size_t>(frame),frameB=std::min(frameA+1,frames-1);const float f=frame-static_cast<float>(frameA);
 const auto& data=isFemale?female:male;
 for(std::size_t i=0;i<bones;++i){
  const auto& x=data[frameA][i];const auto& y=data[frameB][i];auto& dest=out[i];
  for(int j=0;j<3;++j){dest.t[j]=std::lerp(x.t[j],y.t[j],f);dest.s[j]=1.f;}dest.t[3]=dest.s[3]=0.f;
  float dot=0;for(int j=0;j<4;++j)dot+=x.q[j]*y.q[j];const float sign=dot<0.f?-1.f:1.f;dot=std::clamp(std::abs(dot),0.f,1.f);
  float wa=1.f-f,wb=f;
  if(dot<.999999f){const float angle=std::acos(dot),inv=1.f/std::sin(angle);wa=std::sin((1.f-f)*angle)*inv;wb=std::sin(f*angle)*inv;}
  float length=0;for(int j=0;j<4;++j){dest.q[j]=wa*x.q[j]+wb*sign*y.q[j];length+=dest.q[j]*dest.q[j];}
  const float inv=1.f/std::sqrt(length);for(float& v:dest.q)v*=inv;
 }
 // Convert the sampled root coordinate frame, after interpolation. All model-space
 // joint poses remain those of Preview14; the locomotion root stays stationary.
 const auto root=out[0];
 for(std::size_t i=1;i<bones;++i)if(parents[i]==0){
  auto& child=out[i];const float x=child.t[0],y=child.t[1],z=child.t[2];
  const float cx=root.q[1]*z-root.q[2]*y,cy=root.q[2]*x-root.q[0]*z,cz=root.q[0]*y-root.q[1]*x;
  child.t[0]=root.t[0]+x+2*(root.q[3]*cx+root.q[1]*cz-root.q[2]*cy);
  child.t[1]=root.t[1]+y+2*(root.q[3]*cy+root.q[2]*cx-root.q[0]*cz);
  child.t[2]=root.t[2]+z+2*(root.q[3]*cz+root.q[0]*cy-root.q[1]*cx);
  const auto b=child;const auto& a=root;
  child.q[0]=a.q[3]*b.q[0]+a.q[0]*b.q[3]+a.q[1]*b.q[2]-a.q[2]*b.q[1];
  child.q[1]=a.q[3]*b.q[1]-a.q[0]*b.q[2]+a.q[1]*b.q[3]+a.q[2]*b.q[0];
  child.q[2]=a.q[3]*b.q[2]+a.q[0]*b.q[1]-a.q[1]*b.q[0]+a.q[2]*b.q[3];
  child.q[3]=a.q[3]*b.q[3]-a.q[0]*b.q[0]-a.q[1]*b.q[1]-a.q[2]*b.q[2];
 }
 out[0]={{0,0,0,0},{0,0,0,1},{1,1,1,0}};
}
}
