#pragma once
#include <cstdint>
#include <utility>
struct ControlLease {
    std::uint32_t owned{};
    std::uint32_t Acquire(std::uint32_t enabled,std::uint32_t requested) {
        if(owned)return 0;
        owned=enabled&requested;return owned;
    }
    std::uint32_t Release(){return std::exchange(owned,0);}
};
