#pragma once
#include "Pose14.h"
#include <span>
#include <string_view>
namespace AoT::Pose {

namespace FirstPerson {
using Pose14::Transform;
using Pose = std::array<Transform, Pose14::bones>;
using Map = std::array<int, Pose14::bones>;
constexpr int look=1, spine=26, eye=37, leftClavicle=27, rightClavicle=30;
constexpr Transform identity{{0,0,0,0},{0,0,0,1},{1,1,1,0}};

constexpr bool Arm(int i) {
    return (i>=27 && i<=32) || i==38 || i==39 || i==42 || i==43 ||
           (i>=52 && i<=59) || (i>=67 && i<=96);
}
constexpr bool RightArm(int i) {
    return (i>=30 && i<=32) || i==39 || i==43 || (i>=56 && i<=59) || (i>=82 && i<=96);
}
constexpr bool Chain(int i) { return i==1 || i==2 || i==3 || i==4 || i==24 || i==25 || i==26; }
inline const char* Name(int i) {
    if(i==1) return "NPC LookNode [Look]";
    if(i==2) return "NPC Translate [Pos ]";
    if(i==3) return "NPC Rotate [Rot ]";
    return Pose14::names[i];
}
inline int Parent(int i) {
    if(i>=2 && i<=4) return i-1;
    return Pose14::parents[i];
}
template<class NameAt, class ParentAt>
bool MapArms(int count, NameAt nameAt, ParentAt parentAt, Map& out) {
    out.fill(-1);
    if(count<1 || count>512) return false;
    for(int i=0;i<static_cast<int>(out.size());++i) {
        if(!Arm(i) && !Chain(i) && i!=0) continue;
        for(int n=0;n<count;++n) {
            const char* name=nameAt(n);
            if(!name || std::string_view(name)!=Name(i)) continue;
            if(out[i]>=0) return false;
            out[i]=n;
        }
        if(out[i]<0 || (i!=0 && parentAt(out[i])!=out[Parent(i)])) return false;
    }
    return true;
}
struct Vector { float x,y,z; };
inline Vector Cross(Vector a,Vector b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
inline Vector Rotate(const float* q,Vector v) {
    const Vector axis{q[0],q[1],q[2]};const auto a=Cross(axis,v), b=Cross(axis,a);
    return {v.x+2*(q[3]*a.x+b.x),v.y+2*(q[3]*a.y+b.y),v.z+2*(q[3]*a.z+b.z)};
}
inline Transform Compose(const Transform& a,const Transform& b) {
    auto r=identity;
    auto v=Rotate(a.q,{b.t[0]*a.s[0],b.t[1]*a.s[1],b.t[2]*a.s[2]});
    r.t[0]=a.t[0]+v.x;r.t[1]=a.t[1]+v.y;r.t[2]=a.t[2]+v.z;
    const auto& x=a.q;const auto& y=b.q;
    r.q[0]=x[3]*y[0]+x[0]*y[3]+x[1]*y[2]-x[2]*y[1];
    r.q[1]=x[3]*y[1]-x[0]*y[2]+x[1]*y[3]+x[2]*y[0];
    r.q[2]=x[3]*y[2]+x[0]*y[1]-x[1]*y[0]+x[2]*y[3];
    r.q[3]=x[3]*y[3]-x[0]*y[0]-x[1]*y[1]-x[2]*y[2];
    for(int i=0;i<3;++i)r.s[i]=a.s[i]*b.s[i];
    return r;
}
inline Transform Relative(const Transform& parent,const Transform& child) {
    auto inv=identity;
    for(int i=0;i<3;++i) inv.q[i]=-parent.q[i];
    inv.q[3]=parent.q[3];
    auto shifted=child;
    for(int i=0;i<3;++i) shifted.t[i]-=parent.t[i];
    auto out=Compose(inv,shifted);
    for(int i=0;i<3;++i){out.t[i]/=parent.s[i];out.s[i]/=parent.s[i];}
    return out;
}
inline bool Rigid(const Transform& p) {
    float norm=0;
    for(int i=0;i<4;++i) norm+=p.q[i]*p.q[i];
    if(!std::isfinite(norm)||std::abs(norm-1.f)>.015f)return false;
    for(int i=0;i<3;++i)if(!std::isfinite(p.t[i])||!std::isfinite(p.s[i])||p.s[i]<.01f||p.s[i]>10)return false;
    return true;
}
// Clavicles in the baked first-person bank are already in preview camera
// space. Undo the engine spine transform without moving its live look node.
inline void Retarget(Pose& pose,const Transform& liveSpine,float) {
    // The studio camera looked down at the dummy. With a level game camera
    // that inverse pitch previously lifted the pair of blades above the eye.
    auto fromStudio=identity;
    const float halfPitch=-.5f*std::atan(.36f);
    fromStudio.q[0]=std::sin(halfPitch);fromStudio.q[3]=std::cos(halfPitch);
    fromStudio.t[2]=-10.f;
    for(int index:{leftClavicle,rightClavicle})
        pose[index]=Relative(liveSpine,Compose(fromStudio,pose[index]));
}
}
}  // namespace AoT::Pose
