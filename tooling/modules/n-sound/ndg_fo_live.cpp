// ndg_fo_live: Firing Order (https://github.com/Meenic/firing-order, MIT licence, by Meenic) running live inside
// ndg_nsound, for N Sound's Firing Order engines (profiles 101+).
//
// Upstream simulates at 96 kHz, which is more than the head unit can do next to everything else it runs. The same
// simulation at a third or a quarter of that rate is stable for every engine and costs a third or a quarter as much,
// so build_nsound.sh compiles this file twice against a copy of the upstream source whose simulation rate is set to
// 32 kHz and to 24 kHz (-DFO_TAG=32 / 24; each copy in its own namespace). ndg_nsound starts with 32 kHz, steps down
// to 24 kHz when the synth uses too much of a core, and from there to the loops recorded at build time
// (ndg_fo_bake.cpp). N Sound keeps its own car: speed, throttle and spark cut go in through Engine::hold().
//
// The upstream source is not in this repository: fetch_firing_order.sh gets it at a pinned commit.
#define FIRING_ORDER_NO_APP
#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <functional>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <thread>
#include <vector>
#if defined(__SSE2__)
  #include <xmmintrin.h>
#endif

#ifndef FO_TAG
  #error "build with -DFO_TAG=32 or -DFO_TAG=24 and the matching copy of the source as FO_FILE"
#endif
#define FO_CAT2(a, b, c) a##b##c
#define FO_CAT(a, b, c) FO_CAT2(a, b, c)
#define FO_NS FO_CAT(fo, FO_TAG, sim)
#define FO_FN(name) FO_CAT(ndg_fo, FO_TAG, name)

namespace FO_NS {
#include FO_FILE
struct Live { Engine e; bool bad = false, free = false; explicit Live(const EngineSpec& s) : e(s) {} };
}

extern "C" {

// number = the engine's number upstream (1...); name gets its name, to check against the table file's
void* FO_FN(_open)(int number, char* name, int cap) {
    try {
        const std::vector<FO_NS::EngineSpec> specs = FO_NS::makeEngines();
        if (number < 1 || number > static_cast<int>(specs.size()) || specs[number - 1].propeller) return nullptr;
        FO_NS::flushDenormals();
        FO_NS::Live* l = new FO_NS::Live(specs[number - 1]);
        l->e.warmStart();
        if (name && cap > 0) std::snprintf(name, cap, "%s", specs[number - 1].name.c_str());
        return l;
    } catch (...) { return nullptr; }
}

void FO_FN(_close)(void* h) { delete static_cast<FO_NS::Live*>(h); }

int FO_FN(_rate)(void) { return static_cast<int>(FO_NS::SR); }

// One simulation step, as Firing Order's outside microphone hears it, in mono (the mix ndg_fo_bake.cpp records).
// idle != 0: the engine is left to find its own idle speed, which is the only time its idle governor works (a held
// engine with the gas shut is coasting, not idling). Otherwise it is held at rpm.
// Returns 0 and sets *bad once the simulation has left the rails; the caller then goes back to the recorded loops.
double FO_FN(_step)(void* h, double rpm, double gas, int cut, int on, int idle, int* bad) {
    FO_NS::Live* l = static_cast<FO_NS::Live*>(h);
    if (l->bad) { *bad = 1; return 0; }
    double a, b, c, d;
    if (idle && on) { if (!l->free) { l->e.hold(l->e.rpm(), 0, false, true); l->e.release(); l->free = true; } }
    else { l->e.hold(rpm, gas, cut != 0, on != 0); l->free = false; }
    l->e.step(a, b, c, d);
    const double x = 0.5 * (a + b) + 0.55 * c + 0.8 * d;
    if (!std::isfinite(x) || std::fabs(x) > 1e4) { l->bad = true; *bad = 1; return 0; }
    return x;
}

}
