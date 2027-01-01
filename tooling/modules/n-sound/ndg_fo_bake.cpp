// ndg_fo_bake: HOST build tool. Bakes engines from Firing Order (https://github.com/Meenic/firing-order, MIT, by Meenic)
// into the table file bin/ndg_nsound_fo.bin that bin/ndg_nsound reads on the car.
//
// WHAT THE TABLES ARE FOR: Firing Order simulates every cylinder, valve and pipe 96,000 times a second, which takes
// 12-24 % of one 3.5 GHz desktop core: one to two whole cores of the head unit. ndg_nsound can run the same simulation
// at a third of that rate (ndg_fo_live.cpp), and does so by default. The tables are what plays when that is switched
// off or still too heavy: the full-rate simulation runs here, at build time; each engine is held at a grid of speeds and
// throttle positions (Engine::hold(), the hook Firing Order has for a program with its own car) and a short loop of
// whole engine cycles is recorded at each point. The loops are lined up with each other within the engine cycle (see
// align()), so the car-side player can blend neighbouring loops in step, at the cost of four table reads per sample.
// The live simulation also takes each engine's rev range, gears and reference level from this file.
//
// Not in the tables (they come from N Sound's own code, as for its built-in engines): the gearbox, shift cuts, the rev
// limiter, lift-off crackle and bangs, the blow-off valve, the starter, reverb and loudness shaping.
//
//   ndg_fo_bake <out.bin> [engine numbers as `firing-order --list` prints them]
// Build: g++ -O2 -std=c++17 -I <folder with firing-order.cpp> ndg_fo_bake.cpp -o ndg_fo_bake -pthread
#define FIRING_ORDER_NO_APP
#include "firing-order.cpp"

namespace {

constexpr int    OUT_RATE = 24000;                 // table sample rate (the simulation's 96 kHz / 4)
constexpr int    DECIM    = 4;
constexpr double GAS[]    = {0.0, 0.12, 0.40, 1.0}; // throttle positions: shut (overrun / idle), light, middle, full
constexpr int    NLOAD    = 4;
constexpr double STEP     = 1.13;                  // speed grid: each point this much faster than the last
constexpr double MIN_LOOP = 0.26;                  // seconds: a loop is at least this long and at least 3 engine cycles
constexpr double BLEND    = 0.030;                 // seconds of the loop's end folded into its start (no click at the seam)
// the default set: 12 engines, one page of chips on the hub
const int DEFAULT_SET[] = {1, 3, 4, 25, 6, 7, 8, 9, 11, 22, 24, 20};

struct Table { uint32_t n = 0, cycles = 0; float gain = 0; std::vector<int16_t> pcm; };
struct Baked {
    int number = 0; EngineSpec spec; double cycleRevs = 2, ref = 0;   // ref: the simulation's level at the reference point
    std::vector<double> rpm; std::vector<Table> tab;       // tab[load * rpm.size() + speed]
    double fit = 0, worst = 0;                             // how alike neighbouring loops are once in step (1 = the same)
};

// One loop: hold the engine at this speed, wait for the pipes to settle and the crank to pass 0, then record.
Table record(Engine& e, double& theta, double cycleDeg, double rpmWanted, double gas, double settle, double& rpmUsed) {
    const double cycleS = cycleDeg / 360.0 * 60.0 / rpmWanted;
    const int cycles = std::max(3, static_cast<int>(std::ceil(MIN_LOOP / cycleS)));
    const int steps = DECIM * static_cast<int>(std::lround(cycles * cycleS * SR / DECIM));
    rpmUsed = cycles * cycleDeg / 360.0 * 60.0 * SR / steps;          // so the loop is a whole number of samples
    const int extra = static_cast<int>(BLEND * SR);
    std::vector<double> x(steps + extra);
    double a, b, c, d;
    auto step = [&]() -> bool {                                       // true when the crank passed 0 in this step
        e.hold(rpmUsed, gas);
        theta += e.rpm() * 6.0 * DT;
        bool wrapped = false;
        if (theta >= cycleDeg) { theta -= cycleDeg; wrapped = true; }
        e.step(a, b, c, d);
        return wrapped;
    };
    for (int i = 0, n = static_cast<int>(settle * SR); i < n; ++i) step();
    while (!step()) {}
    for (int i = 0; i < steps + extra; ++i) {
        if (i) step();
        x[i] = 0.5 * (a + b) + 0.55 * c + 0.8 * d;                    // Firing Order's outside microphone, in mono
    }
    for (int i = 0; i < extra; ++i) {                                 // fold the overhang into the start
        const double w = 0.5 - 0.5 * std::cos(PI * (i + 0.5) / extra);
        x[i] = w * x[i] + (1 - w) * x[steps + i];
    }
    x.resize(steps);
    // low-pass at 9.5 kHz around the loop, keep every fourth sample
    constexpr int TAPS = 127;
    static const std::array<double, TAPS> fir = [] {
        std::array<double, TAPS> h{}; double sum = 0; const double fc = 9500.0 / SR;
        for (int i = 0; i < TAPS; ++i) {
            const double t = i - (TAPS - 1) / 2.0;
            double v = t == 0 ? 2 * fc : std::sin(2 * PI * fc * t) / (PI * t);
            v *= 0.42 - 0.5 * std::cos(2 * PI * i / (TAPS - 1)) + 0.08 * std::cos(4 * PI * i / (TAPS - 1));
            h[i] = v; sum += v;
        }
        for (double& v : h) v /= sum;
        return h;
    }();
    const int n = steps / DECIM;
    std::vector<double> y(n);
    double mean = 0;
    for (int k = 0; k < n; ++k) {
        double s = 0;
        for (int i = 0; i < TAPS; ++i) {
            int j = (k * DECIM + i - (TAPS - 1) / 2) % steps; if (j < 0) j += steps;
            s += fir[i] * x[j];
        }
        y[k] = s; mean += s;
    }
    mean /= n;
    double sq = 0, peak = 1e-9;
    for (double& v : y) { v -= mean; sq += v * v; peak = std::max(peak, std::fabs(v)); }
    Table t; t.n = n; t.cycles = cycles; t.pcm.resize(n);
    t.gain = static_cast<float>(std::sqrt(sq / n));                   // the loop's own level, see level() below
    for (int k = 0; k < n; ++k) t.pcm[k] = static_cast<int16_t>(std::lround(y[k] / peak * 32767));
    return t;
}

// One engine cycle of a loop: the average of its cycles, 512 points.
constexpr int CYC = 512;
std::array<double, CYC> oneCycle(const Table& t) {
    std::array<double, CYC> c{};
    const double spc = static_cast<double>(t.n) / t.cycles;
    for (uint32_t q = 0; q < t.cycles; ++q)
        for (int m = 0; m < CYC; ++m) {
            const int lo = static_cast<int>((q + static_cast<double>(m) / CYC) * spc), hi = static_cast<int>((q + static_cast<double>(m + 1) / CYC) * spc);
            double acc = 0; int cnt = 0;
            for (int i = lo; i < hi || cnt == 0; ++i) { acc += t.pcm[i % t.n]; ++cnt; }
            c[m] += acc / cnt;
        }
    double mean = 0; for (double v : c) mean += v;
    mean /= CYC; for (double& v : c) v -= mean;
    return c;
}
// Turn loop `t` within its cycle until it lines up best with `ref`. The sound takes a fixed time to come down the
// exhaust, so against the crank it arrives later the faster the engine turns: two loops recorded from the same crank
// angle are out of step, and blending them would cancel part of the firing note. Returns how well they match, -1..1.
double align(const Table& ref, Table& t) {
    const std::array<double, CYC> a = oneCycle(ref), b = oneCycle(t);
    double aa = 0, bb = 0; for (int m = 0; m < CYC; ++m) { aa += a[m] * a[m]; bb += b[m] * b[m]; }
    double best = -2, bestR = 0; int shift = 0;
    for (int k = 0; k < CYC; ++k) {
        double ab = 0; for (int m = 0; m < CYC; ++m) ab += a[m] * b[(m + k) % CYC];
        const double r = ab / std::sqrt(aa * bb + 1e-12);
        const double score = r - 0.05 * std::min(k, CYC - k) / CYC;     // of two equal fits, the smaller turn
        if (score > best) { best = score; bestR = r; shift = k; }
    }
    const int by = static_cast<int>(std::lround(static_cast<double>(shift) / CYC * t.n / t.cycles)) % static_cast<int>(t.n);
    std::rotate(t.pcm.begin(), t.pcm.begin() + by, t.pcm.end());
    return bestR;
}

Baked bake(const EngineSpec& spec, int number) {
    Baked out; out.number = number; out.spec = spec;
    const double cycleDeg = spec.kind == Kind::Rotary ? 1080 : (spec.kind == Kind::TwoStroke ? 360 : 720);
    out.cycleRevs = cycleDeg / 360.0;
    for (double r = spec.idle; r < spec.redline * 1.03; r *= STEP) out.rpm.push_back(r);
    out.rpm.push_back(spec.redline * 1.03);
    const size_t nr = out.rpm.size();
    out.tab.resize(NLOAD * nr);
    for (int l = 0; l < NLOAD; ++l) {
        Engine e(spec);
        double theta = 0, a, b, c, d;
        e.warmStart();
        if (GAS[l] == 0)                                              // let it find its own idle first
            for (int i = 0, n = static_cast<int>(3.0 * SR); i < n; ++i) {
                theta += e.rpm() * 6.0 * DT; if (theta >= cycleDeg) theta -= cycleDeg;
                e.step(a, b, c, d);
            }
        for (size_t i = 0; i < nr; ++i) {
            double used = 0;
            out.tab[l * nr + i] = record(e, theta, cycleDeg, out.rpm[i], GAS[l], i == 0 ? 3.0 : 0.6, used);
            if (l == 0) out.rpm[i] = used;
        }
    }
    // Level: Firing Order's microphone evens the level out the way a recorder does (the quiet idle stays audible, full
    // throttle does not clip): output level = level ^ 0.45. The same law here, fixed per loop, with full throttle at
    // 70 % of the redline as 1.
    size_t ref = 0;
    for (size_t i = 0; i < nr; ++i) if (std::fabs(out.rpm[i] - spec.redline * 0.7) < std::fabs(out.rpm[ref] - spec.redline * 0.7)) ref = i;
    const double refRms = std::max(1e-9, static_cast<double>(out.tab[(NLOAD - 1) * nr + ref].gain));
    out.ref = refRms;
    for (Table& t : out.tab) {
        double peak = 1e-9, sq = 0;
        for (int16_t v : t.pcm) { peak = std::max(peak, std::fabs(v / 32767.0)); sq += (v / 32767.0) * (v / 32767.0); }
        const double rmsNow = std::sqrt(sq / t.n) + 1e-12;            // the stored loop is scaled to its peak
        const double want = std::pow(std::max(1e-6, t.gain / refRms), 0.45);
        t.gain = static_cast<float>(want / rmsNow);
    }
    // In step: along the full-throttle row from the idle up, then every other loop against the one at the same speed
    // one throttle position higher.
    double fit = 0, worst = 1; int fits = 0;
    auto note = [&](double r) { fit += r; worst = std::min(worst, r); ++fits; };
    for (size_t i = 1; i < nr; ++i) note(align(out.tab[(NLOAD - 1) * nr + i - 1], out.tab[(NLOAD - 1) * nr + i]));
    for (int l = NLOAD - 2; l >= 0; --l)
        for (size_t i = 0; i < nr; ++i) { const double r = align(out.tab[(l + 1) * nr + i], out.tab[l * nr + i]); if (l > 0) note(r); }
    out.fit = fit / fits; out.worst = worst;
    return out;
}

void put32(FILE* f, uint32_t v) { std::fwrite(&v, 4, 1, f); }
void putf(FILE* f, double v) { float x = static_cast<float>(v); std::fwrite(&x, 4, 1, f); }
void puts_fixed(FILE* f, const std::string& s, size_t n) {
    std::vector<char> b(n, 0); std::memcpy(b.data(), s.data(), std::min(s.size(), n - 1)); std::fwrite(b.data(), 1, n, f);
}

}  // namespace

// FILE (little-endian, as the car's x86):
//   "NDGFO1\0\0", u32 engines, u32 rate, char source[64]
//   per engine, 192 bytes: u32 id (100 + the Firing Order number), char name[24], char desc[64], f32 idle, redline,
//     u32 gears, f32 top[8] (km/h at the redline per gear), f32 crackle, u32 blowoff, f32 cycle_revs, u32 speeds, loads,
//     u32 offset, bytes (the engine's block), u32 firings per cycle, f32 the simulation's level at full throttle and
//     70 % of the redline (what the live simulation in ndg_nsound sets its own level by), u32 pad[5]
//   block: f32 rpm[speeds], f32 gas[loads], then per loop (load-major) u32 samples, cycles, f32 gain, u32 first sample;
//     then the samples, s16 mono
int main(int argc, char** argv) {
    if (argc < 2) { std::fprintf(stderr, "usage: %s <out.bin> [engine numbers]\n", argv[0]); return 2; }
    flushDenormals();
    const std::vector<EngineSpec> specs = makeEngines();
    std::vector<int> set;
    for (int i = 2; i < argc; ++i) set.push_back(std::atoi(argv[i]));
    if (set.empty()) set.assign(std::begin(DEFAULT_SET), std::end(DEFAULT_SET));
    for (int n : set) if (n < 1 || n > static_cast<int>(specs.size()) || specs[n - 1].propeller) {
        std::fprintf(stderr, "engine %d: not in Firing Order's list, or it drives a propeller\n", n); return 2; }

    std::vector<Baked> baked(set.size());
    std::vector<std::thread> pool;
    std::atomic<size_t> next{0};
    const unsigned workers = std::max(1u, std::min<unsigned>(std::thread::hardware_concurrency(), set.size()));
    for (unsigned w = 0; w < workers; ++w) pool.emplace_back([&] {
        flushDenormals();
        for (size_t i; (i = next++) < set.size();) baked[i] = bake(specs[set[i] - 1], set[i]);
    });
    for (auto& t : pool) t.join();

    FILE* f = std::fopen(argv[1], "wb");
    if (!f) { std::perror(argv[1]); return 1; }
    std::fwrite("NDGFO1\0\0", 1, 8, f); put32(f, static_cast<uint32_t>(baked.size())); put32(f, OUT_RATE);
#ifndef FO_SOURCE
#define FO_SOURCE "firing-order"
#endif
    puts_fixed(f, FO_SOURCE, 64);
    uint32_t off = 80 + 192 * static_cast<uint32_t>(baked.size());
    std::vector<uint32_t> len;
    for (const Baked& b : baked) {
        const EngineSpec& s = b.spec;
        uint32_t samples = 0; for (const Table& t : b.tab) samples += t.n;
        const uint32_t bytes = 4 * static_cast<uint32_t>(b.rpm.size()) + 4 * NLOAD + 16 * static_cast<uint32_t>(b.tab.size()) + 2 * samples;
        // The virtual gearbox: short gears, so there is something to shift at town speeds (first gear ends near
        // 40 km/h, top gear between 150 and 210 km/h); at most 8 gears.
        const int gears = std::max(3, std::min(8, s.gears));
        const double top = clampd(s.vmax * 0.75, 150, 210), spread = std::max(4.4, std::min(s.spread, 5.6));
        put32(f, 100 + b.number); puts_fixed(f, s.name, 24); puts_fixed(f, s.blurb, 64);
        putf(f, s.idle); putf(f, s.redline); put32(f, gears);
        for (int g = 0; g < 8; ++g) putf(f, g < gears ? top / std::pow(spread, 1.0 - static_cast<double>(g) / (gears - 1)) : 0);
        putf(f, s.diesel ? 0 : s.crackle); put32(f, s.bov == Valve::None ? 0 : 1); putf(f, b.cycleRevs);
        put32(f, static_cast<uint32_t>(b.rpm.size())); put32(f, NLOAD); put32(f, off); put32(f, bytes);
        put32(f, static_cast<uint32_t>(s.cyl.size())); putf(f, b.ref);
        for (int i = 0; i < 5; ++i) put32(f, 0);
        off += bytes; len.push_back(bytes);
    }
    for (const Baked& b : baked) {
        for (double r : b.rpm) putf(f, r);
        for (double g : GAS) putf(f, g);
        uint32_t first = 0;
        for (const Table& t : b.tab) { put32(f, t.n); put32(f, t.cycles); putf(f, t.gain); put32(f, first); first += t.n; }
        for (const Table& t : b.tab) std::fwrite(t.pcm.data(), 2, t.n, f);
    }
    std::fclose(f);
    for (size_t i = 0; i < baked.size(); ++i)
        std::printf("  %3d  %-22s %2zu speeds x %d loads, %.2f MB, neighbouring loops alike %.2f (least %.2f)\n", 100 + baked[i].number,
                    baked[i].spec.name.c_str(), baked[i].rpm.size(), NLOAD, len[i] / 1048576.0, baked[i].fit, baked[i].worst);
    std::printf("wrote %s: %zu engines, %.1f MB\n", argv[1], baked.size(), off / 1048576.0);
    return 0;
}
