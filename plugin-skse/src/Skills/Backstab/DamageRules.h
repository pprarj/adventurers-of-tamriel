#pragma once
#include <cmath>
namespace Backstab {
struct DamageGate {
    bool used{};
    void Reset(){used=false;}
    bool Take(bool enabled,float amount){
        if(used||!enabled||!std::isfinite(amount)||amount<=0.f||amount>10000.f)return false;
        used=true;return true;
    }
};
}
