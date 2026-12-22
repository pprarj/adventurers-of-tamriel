#pragma once
#include <algorithm>
#include <cmath>
namespace Backstab {
constexpr float poseStart=0.f, speed=2.2f, poseImpact=.875f, poseEnd=1.50f;
constexpr float impact=.625f/2.2f, end=1.25f/2.2f, grace=.12f;
constexpr float blendIn=.075f,blendOut=.12f;
inline float Smooth(float x){x=std::clamp(x,0.f,1.f);return x*x*(3-2*x);}
inline float BlendWeight(float wall){return Smooth(wall/blendIn)*Smooth((end-wall)/blendOut);}
inline float PoseTime(float wall){
 const float t=std::clamp(wall,0.f,end);
 return t<=impact?t/impact*poseImpact:poseImpact+(t-impact)/(end-impact)*(poseEnd-poseImpact);
}
constexpr float range=160.f, drift=72.f, height=96.f, aimLimit=.61086524f;
struct Vec {float x{},y{},z{};};
inline float YawDelta(float a,float b){return std::remainder(b-a,6.28318530718f);}
inline float Aim(float initial,Vec player,Vec target){
 const float desired=std::atan2(target.x-player.x,target.y-player.y);
 return initial+std::clamp(YawDelta(initial,desired),-aimLimit,aimLimit);
}
inline bool Contact(Vec player,Vec target,Vec original,float yaw,bool lineOfSight){
 const float dx=target.x-player.x,dy=target.y-player.y;
 const float mx=target.x-original.x,my=target.y-original.y;
 if(!lineOfSight||!std::isfinite(dx+dy+target.z+original.x+original.y+yaw)||
    dx*dx+dy*dy>range*range||mx*mx+my*my>drift*drift||std::abs(target.z-player.z)>height)return false;
 return dx*std::sin(yaw)+dy*std::cos(yaw)>=std::sqrt(dx*dx+dy*dy)*.5f;
}
}
