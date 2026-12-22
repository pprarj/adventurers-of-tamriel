#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <optional>
#include <numbers>

namespace ShadowLanding {
struct Vec {
    float x{},y{},z{};
    Vec operator+(Vec b)const{return {x+b.x,y+b.y,z+b.z};}
    Vec operator-(Vec b)const{return {x-b.x,y-b.y,z-b.z};}
    Vec operator*(float k)const{return {x*k,y*k,z*k};}
};
inline bool Finite(Vec a){return std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.z);}
inline float Distance(Vec a,Vec b){const auto d=a-b;return std::sqrt(d.x*d.x+d.y*d.y+d.z*d.z);}
struct Body {float radius{24.f},height{128.f};};
struct Hit {Vec point;float normalZ{};bool stableGround{};};
enum class Failure {None,Invalid,NoGround,Steep,Unstable,Uneven,Height,RearBlocked,Clearance};
inline const char* Name(Failure f){
    switch(f){
    case Failure::None:return "none";case Failure::Invalid:return "invalid-geometry";
    case Failure::NoGround:return "no-ground";case Failure::Steep:return "steep-ground";
    case Failure::Unstable:return "unstable-ground";case Failure::Uneven:return "uneven-ground";
    case Failure::Height:return "height-difference";case Failure::RearBlocked:return "rear-blocked";
    case Failure::Clearance:return "body-clearance";default:return "unknown";
    }
}
struct Plan {Vec position{};float yaw{},distance{};Failure failure{Failure::Invalid};unsigned probes{};};
inline Vec Behind(Vec feet,float yaw,float distance){return feet-Vec{std::sin(yaw)*distance,std::cos(yaw)*distance,0.f};}
inline float Facing(Vec from,Vec toward){return std::atan2(toward.x-from.x,toward.y-from.y);}
inline float RearDot(Vec position,Vec target,float yaw){const auto d=position-target;return d.x*std::sin(yaw)+d.y*std::cos(yaw);}
inline bool Overlaps(Vec a,Body ab,Vec b,Body bb){
    const auto d=a-b;const float r=ab.radius+bb.radius+6.f;
    return d.x*d.x+d.y*d.y<r*r&&a.z< b.z+bb.height&&b.z<a.z+ab.height;
}

// Conservative sampling of an upright body envelope. Queries are read-only and
// bounded; the caller must hold the Havok read lock and release it before moving.
// This is a ray-grid approximation, not an exact convex/capsule overlap query.
template<class Ray> Plan FindLanding(Vec target,float yaw,Body player,Body enemy,Ray ray)
{
    Plan result;
    if(!Finite(target)||!std::isfinite(yaw)||!std::isfinite(player.radius)||!std::isfinite(player.height)||
       !std::isfinite(enemy.radius)||!std::isfinite(enemy.height)||player.radius<10.f||player.height<40.f||enemy.radius<10.f)return result;
    result.distance=std::clamp(player.radius+enemy.radius+22.f,68.f,112.f);
    const Vec desired=Behind(target,yaw,result.distance);
    result.position=desired;result.yaw=Facing(desired,target);
    float lowest=1.e10f,highest=-1.e10f;
    for(unsigned i=0;i<9;++i){
        const float angle=static_cast<float>(i)*std::numbers::pi_v<float>*.25f;
        const float r=i?player.radius*.78f:0.f;
        const Vec p=desired+Vec{std::cos(angle)*r,std::sin(angle)*r,0.f};
        ++result.probes;const auto hit=ray(p+Vec{0,0,72},p-Vec{0,0,120},false);
        if(!hit){result.failure=Failure::NoGround;return result;}
        if(!hit->stableGround){result.failure=Failure::Unstable;return result;}
        if(hit->normalZ<.80f){result.failure=Failure::Steep;return result;}
        lowest=std::min(lowest,hit->point.z);highest=std::max(highest,hit->point.z);
    }
    if(highest-lowest>22.f){result.failure=Failure::Uneven;return result;}
    if(highest-target.z>64.f||highest-target.z< -96.f){result.failure=Failure::Height;return result;}
    result.position.z=highest+3.f;
    const auto probe=[&](Vec a,Vec b,bool fromTarget){++result.probes;return ray(a,b,fromTarget).has_value();};
    const Vec right{std::cos(yaw),-std::sin(yaw),0.f};
    // Start at the target's torso and ignore that actor's collision group only.
    // This catches a rear point inside a wall even if some clearance rays start inside it.
    for(float side:{-.65f,0.f,.65f}){
        const Vec a=target+Vec{0,0,std::min(enemy.height*.55f,90.f)};
        const Vec b=result.position+right*(side*player.radius)+Vec{0,0,player.height*.5f};
        if(probe(a,b,true)){result.failure=Failure::RearBlocked;return result;}
    }
    // Vertical columns and horizontal chords conservatively sample feet-to-head space.
    for(int x=-2;x<=2;++x)for(int y=-2;y<=2;++y){
        if(x*x+y*y>4)continue;
        const Vec offset{player.radius*.5f*x,player.radius*.5f*y,0.f};
        const Vec a=result.position+offset+Vec{0,0,6};
        if(probe(a,result.position+offset+Vec{0,0,player.height},false)){result.failure=Failure::Clearance;return result;}
    }
    for(float z=16.f;z<player.height;z+=24.f)for(float fraction:{-.75f,-.375f,0.f,.375f,.75f}){
        const float offset=player.radius*fraction;
        const float extent=std::sqrt(player.radius*player.radius-offset*offset)+4.f;
        const Vec c=result.position+Vec{0,0,z};
        if(probe(c+Vec{-extent,offset,0},c+Vec{extent,offset,0},false)||
           probe(c+Vec{offset,-extent,0},c+Vec{offset,extent,0},false)){
            result.failure=Failure::Clearance;return result;
        }
    }
    result.failure=Failure::None;return result;
}
}
