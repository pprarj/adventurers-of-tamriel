#pragma once
#include <array>
#include <cmath>
#include <cstddef>

namespace FlurryHits {
enum class Hand { right,left,both };
struct Contact {unsigned tick;Hand hand;};
inline constexpr std::array<Contact,5> sequence{{
    {24,Hand::right},{44,Hand::left},{64,Hand::right},{84,Hand::left},{111,Hand::both}
}};
struct Clock {
    std::size_t next{};
    template<class Hit> void Advance(float seconds,Hit hit){
        while(next<sequence.size() && seconds>=sequence[next].tick/180.f){
            const auto index=next++;
            hit(index,sequence[index].hand);
        }
    }
};
// The approved list (D1212): 0.6x the sword per stab; the closing cross is
// the sum of the two stabs, 0.6x each blade.
inline constexpr float stabScale=.6f;
inline float Amount(Hand hand,float right,float left){
    return stabScale*(hand==Hand::both?right+left:hand==Hand::right?right:left);
}
// Score a body point against the current 3D aim ray. Distance is always
// measured from the character, not an orbiting third-person camera.
constexpr float reach=146.f;
inline float AimScore(float forward,float perpendicular,float distance){
    if(!(distance<=reach && forward>0.f && perpendicular>=0.f))return -1.f;
    const float margin=24.f+.48f*forward;
    if(perpendicular>margin)return -1.f;
    return perpendicular/margin+.12f*distance/reach;
}
}
