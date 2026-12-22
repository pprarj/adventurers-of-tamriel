#pragma once
#include "PreviewRules.h"
namespace Backstab {
struct PresentationClock {
    float nextTrail{};
    unsigned trails{};
    bool contacted{};
    void Reset(){nextTrail=0.f;trails=0;contacted=false;}
    bool Trail(float wall){
        if(!std::isfinite(wall)||wall<impact-.095f||wall>impact+.020f||wall<nextTrail||trails>=5)return false;
        nextTrail=wall+.025f;++trails;return true;
    }
    bool Contact(){if(contacted)return false;contacted=true;return true;}
};
}
