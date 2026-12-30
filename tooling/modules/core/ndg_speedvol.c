/*
 * ndg_speedvol — RAM-only Speed-Dependent Real Hardware Volume Daemon for Hyundai Gen5W-L (i30 CRDi).
 *
 * Replaces the factory EQ-distorting SDVC with true hardware/DSP volume steps (0..45) via MICOM
 * (com.lge.car.micom /com/lge/car/micom com.lge.car.micom.audio.SetCurrentModeVolume), calibrated for 0..210 km/h:
 *   - Direct binary AF_UNIX D-Bus client (zero subprocesses, zero text-parsing bugs; staged as AppEngineerMode)
 *   - Instant startup volume query via AskVolumeInfo (byte 0x22 = volumeType, byte 0x34 = volumeLevel, verified in AppOSDManager)
 *   - Non-linear aerodynamic speed curve (3 strength profiles: 1=Sanft +5, 2=Mittel +9, 3=Stark +13)
 *   - EMA speed smoothing (~2.5 s) + asymmetric hysteresis (+3 km/h up, -6 km/h down) -> zero hunting
 *   - Real-time manual volume tracking via NotifyAudioVolumeStep / NotifyAudioVolumeStepChangeEvent across all
 *     Gen5W media sources (FM/AM/DAB 0x1x, USB/Nature 0x3x, BT/CarPlay/Android Auto 0x6x, Aux 0x7x, Main 0x80/0x8a)
 *   - Automatic source-switch sync (e.g. Radio -> Wireless Android Auto) and automatic pause during Phone/Navi/VR audio
 *   - Silent OSD suppression via /tmp/.ndg_svol_quiet so auto-steps stay invisible while manual knob turns show the OSD.
 *
 * Usage:
 *   ndg_speedvol [--self-test]
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>

#define QUIET_FILE  "/tmp/.ndg_svol_quiet"
#define STATUS_FILE "/tmp/.ndg_svol_status.json"
#define CONF_FILE   "/tmp/.ndg_settings.conf"
#define FAST_JSON   "/tmp/.ndg_fast.json"
#define CAN_JSON    "/tmp/.ndg_can.json"

#define MICOM_DEST  "com.lge.car.micom"
#define MICOM_PATH  "/com/lge/car/micom"
#define MICOM_IFACE "com.lge.car.micom.audio"

#define VOL_MAX_CAP 42
#define QUIET_MS    950

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int sig) { (void)sig; g_stop = 1; }

static int64_t now_epoch_ms(void) {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (int64_t)tv.tv_sec * 1000LL + (int64_t)(tv.tv_usec / 1000);
}

static int64_t now_mono_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000);
}

static void write_atomic(const char *path, const char *data) {
    char tmp[160];
    snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0) return;
    size_t len = strlen(data);
    ssize_t w = write(fd, data, len);
    (void)w;
    close(fd);
    rename(tmp, path);
}

/* Read SPEED_VOL setting (0=off, 1=Sanft, 2=Mittel, 3=Stark) */
static int read_mode(void) {
    FILE *f = fopen(CONF_FILE, "r");
    if (!f) return 2;
    char line[128];
    int val = 2;
    while (fgets(line, sizeof(line), f)) {
        if (strncmp(line, "SPEED_VOL=", 10) == 0) {
            int v = atoi(line + 10);
            if (v >= 0 && v <= 3) val = v;
        }
    }
    fclose(f);
    return val;
}

/* Parse a float key from a flat JSON file (e.g. "spd":123.4 or "SPD":123.4) */
static int read_json_float(const char *path, const char *key, double *out) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return 0;
    char buf[8192];
    ssize_t n = read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n <= 0) return 0;
    buf[n] = '\0';

    char pat[48];
    snprintf(pat, sizeof(pat), "\"%s\":", key);
    char *p = strstr(buf, pat);
    if (!p) return 0;
    p += strlen(pat);
    while (*p == ' ' || *p == '\t') p++;
    if (!isdigit((unsigned char)*p) && *p != '-' && *p != '.') return 0;
    char *end = NULL;
    double v = strtod(p, &end);
    if (end == p) return 0;
    *out = v;
    return 1;
}

static int read_speed_kmh(double *out) {
    double v = 0.0;
    if (read_json_float(FAST_JSON, "spd", &v) && v >= 0.0 && v <= 300.0) {
        *out = v;
        return 1;
    }
    if (read_json_float(CAN_JSON, "SPD", &v) && v >= 0.0 && v <= 300.0) {
        *out = v;
        return 1;
    }
    return 0;
}

/*
 * Non-linear speed-to-boost curve for 0..210 km/h (aerodynamic wind noise grows ~v^2).
 *   mode 1 (Sanft):  0 at <=40 km/h, +5.0 at 210 km/h
 *   mode 2 (Mittel): 0 at <=35 km/h, +9.0 at 210 km/h
 *   mode 3 (Stark):  0 at <=30 km/h, +13.0 at 210 km/h
 */
static double curve_boost_raw(int mode, double spd) {
    double v0, vmax = 210.0, max_b;
    if (mode == 1)      { v0 = 40.0; max_b = 5.0; }
    else if (mode == 2) { v0 = 35.0; max_b = 9.0; }
    else if (mode == 3) { v0 = 30.0; max_b = 13.0; }
    else return 0.0;

    if (spd <= v0) return 0.0;
    double x = (spd - v0) / (vmax - v0);
    if (x > 1.0) x = 1.0;
    double shaped = 0.55 * x + 0.45 * x * x;
    return shaped * max_b;
}

static int compute_target_boost(int mode, double spd, int cur_boost) {
    if (mode <= 0) return 0;
    double raw = curve_boost_raw(mode, spd);
    int b = cur_boost;
    while (raw >= (double)b + 0.72 && b < 15) b++;
    while (b > 0 && raw <= (double)b - 0.35) b--;
    return b;
}

/*
 * Classify Gen5W volumeType IDs (verified in AppOSDManager @ 0x3d380 & jump table 0xcf2c8):
 *   Media / Entertainment:
 *     0x00..0x3f : Main / FM / AM / DAB / DMB / Disc / USB Music / USB Video / Sounds of Nature
 *     0x60..0x7f : Bluetooth Audio (0x61/0x62), CarPlay Media (0x65/0x66), Android Auto Media (0x68..0x6b), Aux/iPod (0x71)
 *     0x80, 0x82, 0x8a, 0x8b : Main Media / Dial / Encoder
 *   Non-Media (excluded -> auto-volume pauses while active!):
 *     0x40..0x4f : Phone Call / Ringtone / Handsfree
 *     0x50..0x5f : Navigation Guidance / Traffic Announcement / Warning
 *     0x81,0x83,0x85,0x87, 0x90..0xff : Voice Recognition / TTS / UVO / eCall / DriverTalk
 */
static int is_media_vol_type(int vt) {
    if (vt < 0) return 0;
    if (vt <= 0x3f) return 1;
    if (vt >= 0x60 && vt <= 0x7f) return 1;
    if (vt == 0x80 || vt == 0x82 || vt == 0x8a || vt == 0x8b) return 1;
    return 0;
}

/* Return coarse source group (0x10..0x70) for detecting source switches (e.g. DAB -> Android Auto), or -1 for generic dial codes */
static int media_source_group(int vt) {
    if (vt >= 0x10 && vt <= 0x3f) return vt & 0xF0;
    if (vt >= 0x60 && vt <= 0x7f) return vt; /* distinguish BT 0x61 vs CarPlay 0x65 vs Android Auto 0x68 */
    return -1;
}

/* Extract (vtype, vlevel) from raw AskVolumeInfo payload (AppOSDManager @ 0x43e91 & 0x43f5e) */
static int decode_ask_volume_info(const uint8_t *ay, int len, int *vtype_out, int *vlevel_out) {
    if (!ay || len <= 0) return -1;
    if (len > 0x34) {
        int vt = ay[0x22];
        int vl = ay[0x34];
        if (vl >= 0 && vl <= 45) {
            if (vtype_out) *vtype_out = vt;
            if (vlevel_out) *vlevel_out = vl;
            return 0;
        }
    }
    if (len >= 2 && ay[1] <= 45) {
        if (vtype_out) *vtype_out = ay[0];
        if (vlevel_out) *vlevel_out = ay[1];
        return 0;
    }
    if (len == 1 && ay[0] <= 45) {
        if (vtype_out) *vtype_out = 0x80;
        if (vlevel_out) *vlevel_out = ay[0];
        return 0;
    }
    return -1;
}

/* ==================== Minimal Binary AF_UNIX D-Bus Client ==================== */
static int g_dfd = -1;
static uint32_t g_dserial = 1;

typedef struct { uint8_t *b; size_t n, cap; } DBuf;
static void db_put(DBuf *b, const void *p, size_t n) {
    if (b->n + n > b->cap) { b->cap = (b->n + n) * 2 + 64; b->b = realloc(b->b, b->cap); }
    memcpy(b->b + b->n, p, n); b->n += n;
}
static void db_pad(DBuf *b, size_t a) { static const uint8_t z[8] = {0}; while (b->n % a) db_put(b, z, 1); }
static void db_u32(DBuf *b, uint32_t v) { db_pad(b, 4); db_put(b, &v, 4); }
static void db_str(DBuf *b, const char *s) { db_u32(b, (uint32_t)strlen(s)); db_put(b, s, strlen(s) + 1); }
static void db_sig(DBuf *b, const char *s) { uint8_t l = (uint8_t)strlen(s); db_put(b, &l, 1); db_put(b, s, l + 1); }
static void db_hfield(DBuf *h, uint8_t code, const char *sig, const char *val) {
    db_pad(h, 8); db_put(h, &code, 1); db_sig(h, sig);
    if (sig[0] == 'g') db_sig(h, val); else db_str(h, val);
}
static void db_close(void) {
    if (g_dfd >= 0) { close(g_dfd); g_dfd = -1; }
}
static int db_wr(const void *p, size_t n) {
    const uint8_t *c = (const uint8_t *)p;
    while (n) {
        ssize_t k = write(g_dfd, c, n);
        if (k < 0) { if (errno == EINTR) continue; db_close(); return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}
static int db_rd(void *p, size_t n, int tmo) {
    uint8_t *c = (uint8_t *)p;
    while (n) {
        struct pollfd pf = { .fd = g_dfd, .events = POLLIN };
        int pr = poll(&pf, 1, tmo);
        if (pr <= 0) return -1;
        ssize_t k = read(g_dfd, c, n);
        if (k <= 0) { if (k < 0 && errno == EINTR) continue; db_close(); return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}
static uint32_t db_send_call(const char *dest, const char *path, const char *iface,
                             const char *member, const uint8_t *ay, size_t ayn) {
    if (g_dfd < 0) return 0;
    DBuf body = {0}, h = {0}, m = {0};
    if (ay) { db_u32(&body, (uint32_t)ayn); db_put(&body, ay, ayn); }
    db_hfield(&h, 1, "o", path);
    db_hfield(&h, 2, "s", iface);
    db_hfield(&h, 3, "s", member);
    db_hfield(&h, 6, "s", dest);
    if (ay) db_hfield(&h, 8, "g", "ay");
    uint32_t serial = g_dserial++;
    uint8_t fix[4] = { 'l', 1, 0, 1 };
    db_put(&m, fix, 4);
    uint32_t bl = (uint32_t)body.n; db_put(&m, &bl, 4);
    db_put(&m, &serial, 4);
    uint32_t hl = (uint32_t)h.n; db_put(&m, &hl, 4);
    db_put(&m, h.b, h.n); db_pad(&m, 8);
    if (body.n) db_put(&m, body.b, body.n);
    int r = db_wr(m.b, m.n);
    free(body.b); free(h.b); free(m.b);
    return r < 0 ? 0 : serial;
}
static uint32_t db_send_call_str(const char *dest, const char *path, const char *iface,
                                 const char *member, const char *arg) {
    if (g_dfd < 0) return 0;
    DBuf body = {0}, h = {0}, m = {0};
    db_str(&body, arg);
    db_hfield(&h, 1, "o", path);
    db_hfield(&h, 2, "s", iface);
    db_hfield(&h, 3, "s", member);
    db_hfield(&h, 6, "s", dest);
    db_hfield(&h, 8, "g", "s");
    uint32_t serial = g_dserial++;
    uint8_t fix[4] = { 'l', 1, 0, 1 };
    db_put(&m, fix, 4);
    uint32_t bl = (uint32_t)body.n; db_put(&m, &bl, 4);
    db_put(&m, &serial, 4);
    uint32_t hl = (uint32_t)h.n; db_put(&m, &hl, 4);
    db_put(&m, h.b, h.n); db_pad(&m, 8);
    db_put(&m, body.b, body.n);
    int r = db_wr(m.b, m.n);
    free(body.b); free(h.b); free(m.b);
    return r < 0 ? 0 : serial;
}

typedef void (*vol_sig_cb)(int vt, int vl);

/* Read and dispatch D-Bus messages until timeout or matching reply serial (>0).
 * Any NotifyAudioVolumeStep / NotifyAudioVolumeStepChangeEvent signals are dispatched immediately via cb. */
static int db_pump(uint32_t wait_serial, uint8_t *out_ay, int out_cap, int tmo_ms, vol_sig_cb cb) {
    if (g_dfd < 0) return -1;
    int64_t until = now_mono_ms() + tmo_ms;
    for (;;) {
        int64_t left = until - now_mono_ms();
        if (left <= 0) return wait_serial ? -1 : 0;
        struct pollfd pf = { .fd = g_dfd, .events = POLLIN };
        int pr = poll(&pf, 1, (int)left);
        if (pr < 0) { if (errno == EINTR) continue; db_close(); return -1; }
        if (pr == 0) return wait_serial ? -1 : 0;

        uint8_t fx[16];
        if (db_rd(fx, 16, 1000) < 0) return -1;
        if (fx[0] != 'l') { db_close(); return -1; }
        uint32_t bl = 0, hl = 0;
        memcpy(&bl, fx + 4, 4);
        memcpy(&hl, fx + 12, 4);
        size_t pad = (8 - ((16 + hl) % 8)) % 8;
        size_t rest = hl + pad + bl;
        if (rest > (1u << 18)) { db_close(); return -1; }
        uint8_t *x = malloc(rest + 1);
        if (!x || db_rd(x, rest, 1000) < 0) { free(x); db_close(); return -1; }

        uint32_t rs = 0;
        char member[96] = "";
        char sig_body[16] = "";
        size_t o = 0;
        while (o < hl) {
            o = (o + 7) & ~(size_t)7;
            if (o >= hl) break;
            uint8_t code = x[o++], sl = x[o++];
            char sig = (char)x[o]; o += sl + 1;
            if (sig == 'u') {
                o = (o + 3) & ~(size_t)3;
                uint32_t v; memcpy(&v, x + o, 4); o += 4;
                if (code == 5) rs = v;
            } else if (sig == 's' || sig == 'o') {
                o = (o + 3) & ~(size_t)3;
                uint32_t l; memcpy(&l, x + o, 4); o += 4;
                if (code == 3 && l < sizeof(member)) { memcpy(member, x + o, l); member[l] = 0; }
                o += l + 1;
            } else if (sig == 'g') {
                uint8_t l = x[o++];
                if (code == 8 && l < sizeof(sig_body)) { memcpy(sig_body, x + o, l); sig_body[l] = 0; }
                o += l + 1;
            } else {
                break;
            }
        }

        /* Dispatch live volume signals immediately */
        if (fx[1] == 4 && cb && bl >= 4 && strcmp(sig_body, "ay") == 0 &&
            (strcmp(member, "NotifyAudioVolumeStep") == 0 ||
             strcmp(member, "NotifyAudioVolumeStepChangeEvent") == 0 ||
             strcmp(member, "NotifySetAudioVolume") == 0)) {
            size_t bo = hl + pad;
            uint32_t aylen = 0;
            memcpy(&aylen, x + bo, 4);
            if (bo + 4 + aylen <= rest && aylen >= 2) {
                uint8_t b0 = x[bo + 4];
                uint8_t b1 = x[bo + 5];
                if (b1 <= 45) cb((int)b0, (int)b1);
            }
        }

        if (wait_serial > 0 && (fx[1] == 2 || fx[1] == 3) && rs == wait_serial) {
            if (fx[1] == 2) {
                int cp = 0;
                if (out_ay && out_cap > 0 && bl >= 4 && strcmp(sig_body, "ay") == 0) {
                    size_t bo = hl + pad;
                    uint32_t aylen = 0;
                    memcpy(&aylen, x + bo, 4);
                    if (bo + 4 + aylen <= rest) {
                        cp = (int)aylen < out_cap ? (int)aylen : out_cap;
                        memcpy(out_ay, x + bo + 4, (size_t)cp);
                    }
                }
                free(x);
                return cp;
            }
            free(x);
            return -2; /* D-Bus method error */
        }
        free(x);
    }
}

static int dbus_init(void) {
    if (g_dfd >= 0) return 0;
    g_dfd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (g_dfd < 0) return -1;
    struct sockaddr_un a;
    memset(&a, 0, sizeof(a));
    a.sun_family = AF_UNIX;
    snprintf(a.sun_path, sizeof(a.sun_path), "/var/run/dbus/system_bus_socket");
    socklen_t al = sizeof(a);
    const char *e = getenv("DBUS_SYSTEM_BUS_ADDRESS");
    if (e) {
        const char *v; char tmp[100];
        if ((v = strstr(e, "unix:path="))) {
            snprintf(tmp, sizeof(tmp), "%s", v + 10); tmp[strcspn(tmp, ",;")] = 0;
            snprintf(a.sun_path, sizeof(a.sun_path), "%s", tmp);
        } else if ((v = strstr(e, "unix:abstract="))) {
            snprintf(tmp, sizeof(tmp), "%s", v + 14); tmp[strcspn(tmp, ",;")] = 0;
            memset(a.sun_path, 0, sizeof(a.sun_path)); memcpy(a.sun_path + 1, tmp, strlen(tmp));
            al = (socklen_t)(offsetof(struct sockaddr_un, sun_path) + 1 + strlen(tmp));
        }
    }
    if (connect(g_dfd, (struct sockaddr *)&a, al) < 0) { db_close(); return -1; }
    char uid[16], hex[40] = "", line[256];
    snprintf(uid, sizeof(uid), "%u", (unsigned)getuid());
    for (char *p = uid; *p; p++) snprintf(hex + strlen(hex), sizeof(hex) - strlen(hex), "%02x", (unsigned char)*p);
    char auth[96];
    int n = snprintf(auth, sizeof(auth), "AUTH EXTERNAL %s\r\n", hex);
    if (db_wr("\0", 1) < 0 || db_wr(auth, (size_t)n) < 0) { db_close(); return -1; }
    size_t k = 0;
    while (k < sizeof(line) - 1) { if (db_rd(line + k, 1, 2000) < 0) break; if (line[k++] == '\n') break; }
    line[k] = 0;
    if (strncmp(line, "OK ", 3) != 0 || db_wr("BEGIN\r\n", 7) < 0) { db_close(); return -1; }
    uint32_t s = db_send_call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "Hello", NULL, 0);
    if (!s || db_pump(s, NULL, 0, 2000, NULL) < 0) { db_close(); return -1; }
    uint32_t sm = db_send_call_str("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                   "AddMatch", "type='signal',interface='com.lge.car.micom.audio'");
    if (sm) (void)db_pump(sm, NULL, 0, 1000, NULL);
    return 0;
}

/* ==================== State & MICOM Audio Operations ==================== */
static int g_vol_known = 0;
static int g_cur_vol = 10;
static int g_base_vol = 10;
static int g_cur_boost = 0;
static int g_paused_zero = 0;
static int g_last_src_grp = -1;
static int g_nonmedia_active = 0;
static int64_t g_self_step_until = 0;
static int64_t g_manual_cooldown_until = 0;
static int64_t g_nonmedia_until = 0;

static void on_volume_signal(int vt, int vl) {
    int64_t tnow = now_mono_ms();
    if (!is_media_vol_type(vt)) {
        /* Phone call / Navi TTS / VR volume event: pause auto-stepping so we never alter call/TTS volume */
        g_nonmedia_active = 1;
        g_nonmedia_until = tnow + 5000;
        return;
    }
    g_nonmedia_active = 0;
    int grp = media_source_group(vt);
    int src_switched = (grp >= 0 && g_last_src_grp >= 0 && grp != g_last_src_grp);
    if (grp >= 0) g_last_src_grp = grp;

    g_cur_vol = vl;
    g_vol_known = 1;

    if (src_switched) {
        /* Audio source switched (e.g. DAB -> Android Auto): adopt the new source's stored volume as base */
        g_cur_boost = 0;
        g_base_vol = vl;
        g_paused_zero = (vl == 0);
        g_manual_cooldown_until = tnow + 2000;
        return;
    }

    if (tnow > g_self_step_until) {
        /* Manual knob / steering wheel change by user */
        if (vl == 0) {
            g_paused_zero = 1;
            g_cur_boost = 0;
            g_base_vol = 0;
        } else {
            g_paused_zero = 0;
            g_base_vol = vl - g_cur_boost;
            if (g_base_vol < 1) g_base_vol = 1;
            if (g_base_vol > VOL_MAX_CAP) g_base_vol = VOL_MAX_CAP;
        }
        g_manual_cooldown_until = tnow + 3500;
    }
}

static int micom_ask_volume_info(int *vt_out, int *vl_out) {
    if (dbus_init() < 0) return -1;
    uint8_t ay[128];
    uint32_t s = db_send_call(MICOM_DEST, MICOM_PATH, MICOM_IFACE, "AskVolumeInfo", NULL, 0);
    if (!s) return -1;
    int n = db_pump(s, ay, (int)sizeof(ay), 1200, on_volume_signal);
    if (n <= 0) return -1;
    return decode_ask_volume_info(ay, n, vt_out, vl_out);
}

static int micom_set_volume(int vol) {
    if (vol < 0) vol = 0;
    if (vol > VOL_MAX_CAP) vol = VOL_MAX_CAP;
    if (dbus_init() < 0) return -1;

    /* Arm silent OSD suppression BEFORE sending D-Bus call so AppOSDManager never pops up */
    char qbuf[48];
    snprintf(qbuf, sizeof(qbuf), "%lld\n", (long long)(now_epoch_ms() + QUIET_MS));
    write_atomic(QUIET_FILE, qbuf);

    uint8_t b = (uint8_t)vol;
    uint32_t s = db_send_call(MICOM_DEST, MICOM_PATH, MICOM_IFACE, "SetCurrentModeVolume", &b, 1);
    if (!s) return -1;
    return (db_pump(s, NULL, 0, 800, on_volume_signal) >= 0) ? 0 : -1;
}

static void sync_from_ask(void) {
    int vt = -1, vl = -1;
    if (micom_ask_volume_info(&vt, &vl) != 0) return;
    if (!is_media_vol_type(vt)) {
        g_nonmedia_active = 1;
        g_nonmedia_until = now_mono_ms() + 2500;
        return;
    }
    g_nonmedia_active = 0;
    int grp = media_source_group(vt);
    if (!g_vol_known) {
        g_cur_vol = vl;
        g_base_vol = vl;
        g_cur_boost = 0;
        g_paused_zero = (vl == 0);
        g_vol_known = 1;
        if (grp >= 0) g_last_src_grp = grp;
    } else if (grp >= 0 && g_last_src_grp >= 0 && grp != g_last_src_grp) {
        /* Source changed silently without a volume step signal */
        g_last_src_grp = grp;
        g_cur_vol = vl;
        g_base_vol = vl;
        g_cur_boost = 0;
        g_paused_zero = (vl == 0);
    } else if (grp >= 0 && g_last_src_grp < 0) {
        g_last_src_grp = grp;
    }
}

static void publish_status(int mode, double spd) {
    char buf[256];
    snprintf(buf, sizeof(buf),
             "{\"on\":%d,\"mode\":%d,\"spd\":%.1f,\"base\":%d,\"boost\":%d,\"cur\":%d,\"known\":%d,\"paused\":%d}\n",
             mode > 0 ? 1 : 0, mode, spd, g_base_vol, g_cur_boost, g_cur_vol, g_vol_known, g_paused_zero);
    write_atomic(STATUS_FILE, buf);
}

static int self_test(void) {
    int b0 = compute_target_boost(2, 0.0, 0);
    int b50 = compute_target_boost(2, 60.0, 0);
    int b120 = compute_target_boost(2, 120.0, 0);
    int b160 = compute_target_boost(2, 160.0, 0);
    int b210 = compute_target_boost(2, 210.0, 0);
    if (b0 != 0 || b50 < 1 || b120 <= b50 || b160 <= b120 || b210 < 8 || b210 > 10) {
        fprintf(stderr, "FAIL curve mode 2: 0=%d 60=%d 120=%d 160=%d 210=%d\n", b0, b50, b120, b160, b210);
        return 1;
    }
    int b_hold = compute_target_boost(2, 154.0, b160);
    if (b_hold != b160) {
        fprintf(stderr, "FAIL hysteresis: at 160=%d, at 154=%d\n", b160, b_hold);
        return 1;
    }
    int s1 = compute_target_boost(1, 210.0, 0);
    int s2 = compute_target_boost(2, 210.0, 0);
    int s3 = compute_target_boost(3, 210.0, 0);
    if (!(s1 >= 4 && s2 > s1 && s3 > s2 && s3 <= 14)) {
        fprintf(stderr, "FAIL mode scaling at 210: s1=%d s2=%d s3=%d\n", s1, s2, s3);
        return 1;
    }
    /* Verify Gen5W media vs non-media volumeType classification (DAB, BT, CarPlay, Android Auto vs Call/Navi/VR) */
    if (!is_media_vol_type(0x14) || !is_media_vol_type(0x32) || !is_media_vol_type(0x61) ||
        !is_media_vol_type(0x65) || !is_media_vol_type(0x68) || !is_media_vol_type(0x80) ||
        is_media_vol_type(0x40) || is_media_vol_type(0x50) || is_media_vol_type(0x90)) {
        fprintf(stderr, "FAIL is_media_vol_type classification\n");
        return 1;
    }
    /* Verify 53-byte AskVolumeInfo binary decoder (byte 0x22 = vt, byte 0x34 = vl) */
    uint8_t fake[54];
    memset(fake, 5, sizeof(fake));
    fake[0x22] = 0x68; /* Android Auto */
    fake[0x34] = 18;
    int vt = -1, vl = -1;
    if (decode_ask_volume_info(fake, sizeof(fake), &vt, &vl) != 0 || vt != 0x68 || vl != 18) {
        fprintf(stderr, "FAIL decode_ask_volume_info\n");
        return 1;
    }
    printf("ndg_speedvol self-test OK (path=%s, 210 km/h boosts: Sanft=+%d, Mittel=+%d, Stark=+%d)\n",
           MICOM_PATH, s1, s2, s3);
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) return self_test();

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, SIG_IGN);

    (void)dbus_init();
    sync_from_ask();

    double spd_ema = 0.0;
    int spd_init = 0;
    int64_t last_step_ms = 0;
    int64_t last_tick_ms = 0;
    int64_t last_ask_ms = now_mono_ms();

    while (!g_stop) {
        if (g_dfd >= 0) {
            (void)db_pump(0, NULL, 0, 350, on_volume_signal);
        } else {
            usleep(350000);
            (void)dbus_init();
        }

        int64_t now = now_mono_ms();
        if (now - last_tick_ms < 450) continue;
        last_tick_ms = now;

        int mode = read_mode();
        double raw_spd = 0.0;
        if (read_speed_kmh(&raw_spd)) {
            if (!spd_init) { spd_ema = raw_spd; spd_init = 1; }
            else spd_ema = 0.80 * spd_ema + 0.20 * raw_spd;
        }

        if (mode == 0) {
            if (g_vol_known && !g_paused_zero && !g_nonmedia_active && g_cur_boost > 0 && now - last_step_ms >= 900) {
                int next_v = g_cur_vol - 1;
                if (next_v < g_base_vol) next_v = g_base_vol;
                g_self_step_until = now + 1100;
                if (micom_set_volume(next_v) == 0) {
                    g_cur_vol = next_v;
                    g_cur_boost--;
                    last_step_ms = now;
                }
            }
            publish_status(0, spd_ema);
            continue;
        }

        /* Query AskVolumeInfo aggressively until known, and every 5 s thereafter to catch silent source switches */
        if (!g_vol_known || (now - last_ask_ms >= 5000 && now > g_self_step_until)) {
            last_ask_ms = now;
            sync_from_ask();
        }

        if (g_nonmedia_active && now >= g_nonmedia_until) {
            sync_from_ask();
        }

        if (g_vol_known && !g_paused_zero && !g_nonmedia_active &&
            now >= g_nonmedia_until && now >= g_manual_cooldown_until) {
            int want_boost = compute_target_boost(mode, spd_ema, g_cur_boost);
            int want_vol = g_base_vol + want_boost;
            if (want_vol > VOL_MAX_CAP) want_vol = VOL_MAX_CAP;
            if (want_vol < 1) want_vol = 1;

            if (want_vol != g_cur_vol && (now - last_step_ms >= 1100)) {
                int step = (want_vol > g_cur_vol) ? 1 : -1;
                int next_v = g_cur_vol + step;
                g_self_step_until = now + 1100;
                if (micom_set_volume(next_v) == 0) {
                    g_cur_vol = next_v;
                    g_cur_boost = g_cur_vol - g_base_vol;
                    if (g_cur_boost < 0) g_cur_boost = 0;
                    last_step_ms = now;
                }
            }
        }

        publish_status(mode, spd_ema);
    }

    db_close();
    unlink(QUIET_FILE);
    publish_status(0, spd_ema);
    return 0;
}
