/* ndg_audiometer - static, read-only real-time audio spectrum / dB / clipping analyzer for Gen5W.
 * Reads raw 16 kHz stereo S16_LE PCM from stdin (piped from ALSA dsnoop `arecord -D mic_16k_stereo`)
 * and writes JSON telemetry at ~15.6 Hz to argv[1] (default /tmp/.ndg_audio.json).
 * No sockets, no ioctl, no exec, no dlopen. Pure stdio + math.
 */
#include <math.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define SR      16000.0
#define N       1024
#define NBANDS  8
#define CLIP_TH 31800

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int s) { (void)s; g_stop = 1; }

static long now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long)ts.tv_sec * 1000L + ts.tv_nsec / 1000000L;
}

static double clamp(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static double db_to_pct(double db) {
    /* Map -60..0 dBFS -> 0..100% */
    return clamp((db + 60.0) * (100.0 / 60.0), 0.0, 100.0);
}

int main(int argc, char **argv) {
    const char *out_path = (argc > 1 && argv[1][0]) ? argv[1] : "/tmp/.ndg_audio.json";
    char tmp_path[256];
    snprintf(tmp_path, sizeof(tmp_path), "%s.tmp", out_path);

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, on_sig);

    static const double freqs[NBANDS] = { 45.0, 85.0, 160.0, 400.0, 1000.0, 2400.0, 4800.0, 7000.0 };
    double coeff[NBANDS];
    for (int b = 0; b < NBANDS; b++) {
        double w = 2.0 * 3.14159265358979323846 * freqs[b] / SR;
        coeff[b] = 2.0 * cos(w);
    }

    double win[N];
    for (int i = 0; i < N; i++) {
        win[i] = 0.5 * (1.0 - cos(2.0 * 3.14159265358979323846 * (double)i / (double)(N - 1)));
    }

    int16_t pcm[N * 2];
    double mono[N];
    double smooth_b[NBANDS] = {0};
    double peak_b[NBANDS] = {0};
    double peak_hold_db = -60.0;
    unsigned long clip_total = 0;

    while (!g_stop) {
        size_t got = fread(pcm, sizeof(int16_t) * 2, N, stdin);
        if (got < N) break;

        double sum2 = 0.0;
        int16_t max_abs = 0;
        int clip_blk = 0;

        for (int i = 0; i < N; i++) {
            int32_t l = pcm[i * 2];
            int32_t r = pcm[i * 2 + 1];
            int32_t al = l < 0 ? -l : l;
            int32_t ar = r < 0 ? -r : r;
            int32_t m = al > ar ? al : ar;
            if (m > max_abs) max_abs = (int16_t)m;
            if (m >= CLIP_TH) clip_blk++;
            double s = ((double)l + (double)r) * (0.5 / 32768.0);
            sum2 += s * s;
            mono[i] = s * win[i];
        }

        if (clip_blk >= 2) clip_total++;

        double rms = sqrt(sum2 / (double)N);
        double pk = (double)max_abs / 32768.0;
        double rms_db = (rms > 1e-6) ? 20.0 * log10(rms) : -60.0;
        double pk_db  = (pk  > 1e-6) ? 20.0 * log10(pk)  : -60.0;
        rms_db = clamp(rms_db, -60.0, 0.0);
        pk_db  = clamp(pk_db,  -60.0, 0.0);

        if (pk_db > peak_hold_db) peak_hold_db = pk_db;
        else peak_hold_db = peak_hold_db - 0.6;
        if (peak_hold_db < rms_db) peak_hold_db = rms_db;

        double crest_db = clamp(pk_db - rms_db, 0.0, 30.0);
        /* Rough cabin SPL estimate calibrated to typical head-unit mic sensitivity (-60 dBFS ~= 38 dB SPL, 0 dBFS ~= 108 dB SPL) */
        double spl_est = clamp(rms_db + 108.0, 35.0, 115.0);

        double b_pct[NBANDS];
        for (int b = 0; b < NBANDS; b++) {
            double c = coeff[b], s0 = 0.0, s1 = 0.0, s2 = 0.0;
            for (int i = 0; i < N; i++) {
                s0 = mono[i] + c * s1 - s2;
                s2 = s1;
                s1 = s0;
            }
            double mag2 = s1 * s1 + s2 * s2 - c * s1 * s2;
            if (mag2 < 0.0) mag2 = 0.0;
            double amp = sqrt(mag2) / ((double)N * 0.25);
            double db = (amp > 1e-6) ? 20.0 * log10(amp) : -60.0;
            /* Slight high-freq perceptual lift (+0..+8 dB) so treble isn't dwarfed by cabin road bass */
            db += (double)b * 1.1;
            double pct = db_to_pct(db);
            smooth_b[b] = pct > smooth_b[b] ? (0.65 * pct + 0.35 * smooth_b[b]) : (0.25 * pct + 0.75 * smooth_b[b]);
            if (smooth_b[b] > peak_b[b]) peak_b[b] = smooth_b[b];
            else peak_b[b] = clamp(peak_b[b] - 1.2, smooth_b[b], 100.0);
            b_pct[b] = smooth_b[b];
        }

        double bass_pct   = (b_pct[0] + b_pct[1] + b_pct[2]) / 3.0;
        double mid_pct    = (b_pct[3] + b_pct[4] + b_pct[5]) / 3.0;
        double treble_pct = (b_pct[6] + b_pct[7]) / 2.0;

        FILE *fp = fopen(tmp_path, "w");
        if (fp) {
            fprintf(fp,
                "{\"run\":1,\"T\":%ld,\"rms\":%.1f,\"pk\":%.1f,\"pkh\":%.1f,\"spl\":%.1f,"
                "\"crest\":%.1f,\"clip\":%d,\"clips\":%lu,"
                "\"bass\":%.0f,\"mid\":%.0f,\"treb\":%.0f,"
                "\"b\":[%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f],"
                "\"bp\":[%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f,%.0f]}\n",
                now_ms(), rms_db, pk_db, peak_hold_db, spl_est,
                crest_db, (clip_blk >= 2) ? 1 : 0, clip_total,
                bass_pct, mid_pct, treble_pct,
                b_pct[0], b_pct[1], b_pct[2], b_pct[3], b_pct[4], b_pct[5], b_pct[6], b_pct[7],
                peak_b[0], peak_b[1], peak_b[2], peak_b[3], peak_b[4], peak_b[5], peak_b[6], peak_b[7]);
            fclose(fp);
            rename(tmp_path, out_path);
        }
    }

    FILE *fp = fopen(tmp_path, "w");
    if (fp) {
        fprintf(fp, "{\"run\":0,\"T\":%ld}\n", now_ms());
        fclose(fp);
        rename(tmp_path, out_path);
    }
    return 0;
}
