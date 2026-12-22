#pragma once
#include <algorithm>

namespace SpinSweep {
template<class Point>
struct Slice {
    Point fromGuard, fromTip, toTip, toGuard;
};

template<class Point>
float CrossInPlane(const Point& a,const Point& b,const Point& p){
    return (b.x-a.x)*(p.y-a.y)-(b.y-a.y)*(p.x-a.x);
}

template<class Point>
bool InTriangle(const Point& a,const Point& b,const Point& c,const Point& p){
    const float area=CrossInPlane(a,b,c);
    if(area>-.001f && area<.001f)return false;
    const float ab=CrossInPlane(a,b,p), bc=CrossInPlane(b,c,p), ca=CrossInPlane(c,a,p);
    return area>0 ? ab>=0 && bc>=0 && ca>=0 : ab<=0 && bc<=0 && ca<=0;
}

template<class Point>
float EdgeDistanceSquared(const Point& a,const Point& b,const Point& p){
    const float x=b.x-a.x, y=b.y-a.y;
    const float length=x*x+y*y;
    const float u=length>0.f ? std::clamp(((p.x-a.x)*x+(p.y-a.y)*y)/length,0.f,1.f) : 0.f;
    const float dx=p.x-a.x-u*x, dy=p.y-a.y-u*y;
    return dx*dx+dy*dy;
}

template<class Point>
bool Reaches(const Slice<Point>& slice,const Point& p,float radius){
    const auto& [a,b,c,d]=slice;
    // The approved swing keeps both edges at one height throughout the turn.
    const float z=p.z-(a.z+b.z+c.z+d.z)*.25f;
    const float remaining=radius*radius-z*z;
    if(remaining<0.f)return false;
    if(InTriangle(a,b,c,p)||InTriangle(a,c,d,p))return true;
    return std::min({EdgeDistanceSquared(a,b,p),EdgeDistanceSquared(b,c,p),
                     EdgeDistanceSquared(c,d,p),EdgeDistanceSquared(d,a,p)})<=remaining;
}
}
