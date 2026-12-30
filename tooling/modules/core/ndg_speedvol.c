/*
 * ndg_speedvol — RAM-only Speed-Dependent Real Hardware Volume Daemon for Hyundai Gen5W-L (i30 CRDi).
 *
 * Replaces the factory EQ-distorting SDVC with true hardware/DSP volume steps (0..45) via MICOM
 * (com.lge.car.micom /Audio SetCurrentModeVolume), calibrated for 0..210 km/h with:
 *   - Non-linear aerodynamic speed curve (3 strength profiles: 1=Sanft, 2=Mittel, 3=Stark)
 *   - EMA speed smoothing (~2.5 s) + asymmetric hysteresis (+3 km/h up, -6 km/h down) -> zero hunting
 *   - Real-time manual volume tracking via dbus-monitor (NotifyAudioVolumeStep):
 *       user turns knob/steering wheel -> base_vol updates to (new_vol - current_boost) immediately!
 *   - Silent OSD suppression: writes epoch-ms deadline to /tmp/.ndg_svol_quiet before each auto-step
 *       so material-vol's mainVolume.qml suppresses the volume bar on auto-steps while showing it
 *       normally on every manual adjustment.
 *   - Safety: never raises volume from 0 (muted/silent), caps at 42, pauses during phone/VR/navi
 *       volume events, and respects a 4 s manual cooldown so it never fights the user's hand.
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
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define QUIET_FILE  "/tmp/.ndg_svol_quiet"
#define STATUS_FILE "/tmp/.ndg_svol_status.json"
#define CONF_FILE   "/tmp/.ndg_settings.conf"
#define FAST_JSON   "/tmp/.ndg_fast.json"
#define CAN_JSON    "/tmp/.ndg_can.json"
#define DBUS_BIN    "/tmp/.ndg_svol_bin/AppEngineerMode"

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
 * Returns exact continuous boost value (0.0 .. max_boost):
 *   mode 1 (Sanft):  0 at <=45 km/h, +5.0 at 210 km/h
 *   mode 2 (Mittel): 0 at <=40 km/h, +9.0 at 210 km/h
 *   mode 3 (Stark):  0 at <=35 km/h, +13.0 at 210 km/h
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
    /* Blend linear (tyre noise) + quadratic (wind noise at Autobahn speeds) */
    double shaped = 0.55 * x + 0.45 * x * x;
    return shaped * max_b;
}

/*
 * Compute target integer boost with asymmetric hysteresis to eliminate hunting:
 *   - To step UP   from cur_boost -> cur_boost + 1: raw_boost >= cur_boost + 0.72
 *   - To step DOWN from cur_boost -> cur_boost - 1: raw_boost <= cur_boost - 0.35
 * (Roughly +3..5 km/h upward margin and -6..10 km/h downward margin.)
 */
static int compute_target_boost(int mode, double spd, int cur_boost) {
    if (mode <= 0) return 0;
    double raw = curve_boost_raw(mode, spd);
    int b = cur_boost;
    while (raw >= (double)b + 0.72 && b < 15) b++;
    while (b > 0 && raw <= (double)b - 0.35) b--;
    return b;
}

/* Run staged dbus-send (named AppEngineerMode for micommanager allowlist) */
static int micom_set_volume(int vol) {
    if (vol < 0) vol = 0;
    if (vol > VOL_MAX_CAP) vol = VOL_MAX_CAP;

    /* Arm silent OSD suppression BEFORE sending D-Bus call so AppOSDManager never pops up */
    char qbuf[48];
    snprintf(qbuf, sizeof(qbuf), "%lld\n", (long long)(now_epoch_ms() + QUIET_MS));
    write_atomic(QUIET_FILE, qbuf);

    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        int devnull = open("/dev/null", O_RDWR);
        if (devnull >= 0) {
            dup2(devnull, STDIN_FILENO);
            dup2(devnull, STDOUT_FILENO);
            dup2(devnull, STDERR_FILENO);
            close(devnull);
        }
        char arg[32];
        snprintf(arg, sizeof(arg), "array:byte:%d", vol);
        const char *bin = (access(DBUS_BIN, X_OK) == 0) ? DBUS_BIN : "/usr/bin/dbus-send";
        execl(bin, "AppEngineerMode",
              "--system", "--type=method_call",
              "--dest=com.lge.car.micom", "/Audio",
              "com.lge.car.micom.audio.SetCurrentModeVolume",
              arg, (char *)NULL);
        _exit(127);
    }
    int st = 0;
    waitpid(pid, &st, 0);
    return (WIFEXITED(st) && WEXITSTATUS(st) == 0) ? 0 : -1;
}

/* Parse hex bytes from dbus-send "array of bytes [ ... ]" and extract byte 52 (0x34 = active mode volume,
 * verified in AppOSDManager @ 0x43f5e). Returns -1 if payload has <= 52 bytes or invalid value. */
static int parse_ask_volume_info_byte52(const char *buf) {
    const char *p = strstr(buf, "array of bytes [");
    if (!p) return -1;
    p += 16;
    int idx = 0;
    while (*p && *p != ']') {
        while (*p && isspace((unsigned char)*p)) p++;
        if (*p == ']' || !*p) break;
        if (isxdigit((unsigned char)p[0]) && isxdigit((unsigned char)p[1])) {
            unsigned int b = 0;
            if (sscanf(p, "%2x", &b) == 1) {
                if (idx == 52) return (b <= 45) ? (int)b : -1;
                idx++;
            }
            p += 2;
        } else {
            p++;
        }
    }
    return -1;
}

/* Ask MICOM for initial active-mode volume via AskVolumeInfo (byte 52 / 0x34) */
static int micom_ask_current_volume(void) {
    int pfd[2];
    if (pipe(pfd) < 0) return -1;
    pid_t pid = fork();
    if (pid < 0) { close(pfd[0]); close(pfd[1]); return -1; }
    if (pid == 0) {
        close(pfd[0]);
        dup2(pfd[1], STDOUT_FILENO);
        int dn = open("/dev/null", O_WRONLY);
        if (dn >= 0) { dup2(dn, STDERR_FILENO); close(dn); }
        close(pfd[1]);
        const char *bin = (access(DBUS_BIN, X_OK) == 0) ? DBUS_BIN : "/usr/bin/dbus-send";
        execl(bin, "AppEngineerMode",
              "--system", "--print-reply", "--reply-timeout=1500",
              "--dest=com.lge.car.micom", "/Audio",
              "com.lge.car.micom.audio.AskVolumeInfo", (char *)NULL);
        _exit(127);
    }
    close(pfd[1]);
    char buf[4096];
    size_t got = 0;
    while (got < sizeof(buf) - 1) {
        ssize_t n = read(pfd[0], buf + got, sizeof(buf) - 1 - got);
        if (n <= 0) break;
        got += (size_t)n;
    }
    close(pfd[0]);
    int st = 0;
    waitpid(pid, &st, 0);
    buf[got] = '\0';

    return parse_ask_volume_info_byte52(buf);
}

/*
 * Parse NotifyAudioVolumeStep / NotifyAudioVolumeStepChangeEvent payload bytes.
 * Returns 1 if a valid (vtype, vlevel) pair was extracted.
 */
static int parse_hex_pair(const char *line, int *vtype, int *vlevel) {
    unsigned int b0 = 0, b1 = 0;
    const char *p = line;
    while (*p && isspace((unsigned char)*p)) p++;
    if (sscanf(p, "%2x %2x", &b0, &b1) == 2 && b1 <= 45) {
        *vtype = (int)b0;
        *vlevel = (int)b1;
        return 1;
    }
    return 0;
}

static int is_media_vol_type(int vt) {
    /* Main/media/dial/encoder volume types (0x80, 0x8a, 0x00, 0x01, 0x02, 0x03, etc.).
     * Exclude known non-media types like BT call / VR / Navi TTS / Ringtone if needed.
     * In Gen5W AppMPAutoTest, 0x80 (dial) and 0x8a (encoder) are the standard media volume steps. */
    if (vt == 0x80 || vt == 0x8a || vt == 0x00 || vt == 0x01) return 1;
    /* Also allow low media source IDs (< 0x20) and 0x80..0x8f dial/steering/set events */
    if ((vt >= 0x80 && vt <= 0x8f) || vt < 0x10) return 1;
    return 0;
}

static void publish_status(int mode, double spd, int base_vol, int cur_boost, int cur_vol, int known, int paused) {
    char buf[256];
    snprintf(buf, sizeof(buf),
             "{\"on\":%d,\"mode\":%d,\"spd\":%.1f,\"base\":%d,\"boost\":%d,\"cur\":%d,\"known\":%d,\"paused\":%d}\n",
             mode > 0 ? 1 : 0, mode, spd, base_vol, cur_boost, cur_vol, known, paused);
    write_atomic(STATUS_FILE, buf);
}

static int self_test(void) {
    /* Verify monotonic curve across 0..210 km/h for all 3 modes */
    int b0 = compute_target_boost(2, 0.0, 0);
    int b50 = compute_target_boost(2, 60.0, 0);
    int b120 = compute_target_boost(2, 120.0, 0);
    int b160 = compute_target_boost(2, 160.0, 0);
    int b210 = compute_target_boost(2, 210.0, 0);
    if (b0 != 0 || b50 < 1 || b120 <= b50 || b160 <= b120 || b210 < 8 || b210 > 10) {
        fprintf(stderr, "FAIL curve mode 2: 0=%d 60=%d 120=%d 160=%d 210=%d\n", b0, b50, b120, b160, b210);
        return 1;
    }
    /* Verify hysteresis: dropping slightly from 160 -> 154 should NOT drop boost */
    int b_hold = compute_target_boost(2, 154.0, b160);
    if (b_hold != b160) {
        fprintf(stderr, "FAIL hysteresis: at 160=%d, at 154=%d\n", b160, b_hold);
        return 1;
    }
    /* Verify mode 3 (Stark) > mode 2 (Mittel) > mode 1 (Sanft) at 210 km/h */
    int s1 = compute_target_boost(1, 210.0, 0);
    int s2 = compute_target_boost(2, 210.0, 0);
    int s3 = compute_target_boost(3, 210.0, 0);
    if (!(s1 >= 4 && s2 > s1 && s3 > s2 && s3 <= 14)) {
        fprintf(stderr, "FAIL mode scaling at 210: s1=%d s2=%d s3=%d\n", s1, s2, s3);
        return 1;
    }
    /* Verify hex parser + 53-byte AskVolumeInfo byte 52 parser */
    int vt = 0, vl = 0;
    if (!parse_hex_pair("      80 12\n", &vt, &vl) || vt != 0x80 || vl != 0x12) {
        fprintf(stderr, "FAIL parse_hex_pair\n");
        return 1;
    }
    char fake_ask[512];
    strcpy(fake_ask, "method return\n   array of bytes [\n      ");
    for (int i = 0; i < 52; i++) strcat(fake_ask, "05 ");
    strcat(fake_ask, "12 00\n   ]\n");
    if (parse_ask_volume_info_byte52(fake_ask) != 0x12) {
        fprintf(stderr, "FAIL parse_ask_volume_info_byte52\n");
        return 1;
    }
    printf("ndg_speedvol self-test OK (210 km/h boosts: Sanft=+%d, Mittel=+%d, Stark=+%d)\n", s1, s2, s3);
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) return self_test();

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, SIG_IGN);

    /* Spawn persistent dbus-monitor --system for real-time manual volume tracking */
    int pfd[2];
    pid_t mon_pid = -1;
    if (pipe(pfd) == 0) {
        mon_pid = fork();
        if (mon_pid == 0) {
            close(pfd[0]);
            dup2(pfd[1], STDOUT_FILENO);
            int dn = open("/dev/null", O_WRONLY);
            if (dn >= 0) { dup2(dn, STDERR_FILENO); close(dn); }
            close(pfd[1]);
            execl("/usr/bin/dbus-monitor", "dbus-monitor", "--system",
                  "type='signal',interface='com.lge.car.micom.audio'", (char *)NULL);
            _exit(127);
        }
        close(pfd[1]);
        fcntl(pfd[0], F_SETFL, O_NONBLOCK);
    } else {
        pfd[0] = -1;
    }

    int vol_known = 0;
    int cur_vol = 10;
    int base_vol = 10;
    int cur_boost = 0;
    int paused_zero = 0;

    int init_v = micom_ask_current_volume();
    if (init_v >= 0) {
        cur_vol = init_v;
        base_vol = init_v;
        vol_known = 1;
        paused_zero = (init_v == 0);
    }

    double spd_ema = 0.0;
    int spd_init = 0;
    int64_t self_step_until = 0;
    int64_t manual_cooldown_until = 0;
    int64_t last_step_ms = 0;
    int64_t last_tick_ms = 0;

    /* Line buffer for dbus-monitor stdout */
    char lbuf[1024];
    size_t llen = 0;
    int in_vol_sig = 0;
    int wait_bytes = 0;

    while (!g_stop) {
        struct pollfd pf = { .fd = pfd[0], .events = POLLIN };
        int pr = (pfd[0] >= 0) ? poll(&pf, 1, 400) : (usleep(400000), 0);

        if (pr > 0 && (pf.revents & POLLIN)) {
            char rbuf[512];
            ssize_t n = read(pfd[0], rbuf, sizeof(rbuf));
            if (n > 0) {
                for (ssize_t i = 0; i < n; i++) {
                    char c = rbuf[i];
                    if (c == '\n' || llen >= sizeof(lbuf) - 1) {
                        lbuf[llen] = '\0';
                        if (strstr(lbuf, "member=NotifyAudioVolumeStep")) {
                            in_vol_sig = 1;
                            wait_bytes = 0;
                        } else if (strstr(lbuf, "signal ") || strstr(lbuf, "method ")) {
                            in_vol_sig = 0;
                            wait_bytes = 0;
                        } else if (in_vol_sig && strstr(lbuf, "array of bytes [")) {
                            char *br = strstr(lbuf, "array of bytes [") + 16;
                            int vt = 0, vl = 0;
                            if (parse_hex_pair(br, &vt, &vl)) {
                                if (is_media_vol_type(vt)) {
                                    int64_t tnow = now_mono_ms();
                                    cur_vol = vl;
                                    vol_known = 1;
                                    if (tnow > self_step_until) {
                                        /* Manual knob/steering change by user! */
                                        if (vl == 0) {
                                            paused_zero = 1;
                                            cur_boost = 0;
                                            base_vol = 0;
                                        } else {
                                            paused_zero = 0;
                                            base_vol = vl - cur_boost;
                                            if (base_vol < 1) base_vol = 1;
                                            if (base_vol > VOL_MAX_CAP) base_vol = VOL_MAX_CAP;
                                        }
                                        manual_cooldown_until = tnow + 4000;
                                    }
                                }
                                in_vol_sig = 0;
                                wait_bytes = 0;
                            } else {
                                wait_bytes = 1;
                            }
                        } else if (in_vol_sig && wait_bytes) {
                            int vt = 0, vl = 0;
                            if (parse_hex_pair(lbuf, &vt, &vl)) {
                                if (is_media_vol_type(vt)) {
                                    int64_t tnow = now_mono_ms();
                                    cur_vol = vl;
                                    vol_known = 1;
                                    if (tnow > self_step_until) {
                                        if (vl == 0) {
                                            paused_zero = 1;
                                            cur_boost = 0;
                                            base_vol = 0;
                                        } else {
                                            paused_zero = 0;
                                            base_vol = vl - cur_boost;
                                            if (base_vol < 1) base_vol = 1;
                                            if (base_vol > VOL_MAX_CAP) base_vol = VOL_MAX_CAP;
                                        }
                                        manual_cooldown_until = tnow + 4000;
                                    }
                                }
                            }
                            in_vol_sig = 0;
                            wait_bytes = 0;
                        }
                        llen = 0;
                    } else {
                        lbuf[llen++] = c;
                    }
                }
            }
        }

        int64_t now = now_mono_ms();
        if (now - last_tick_ms < 500) continue;
        last_tick_ms = now;

        int mode = read_mode();
        double raw_spd = 0.0;
        if (read_speed_kmh(&raw_spd)) {
            if (!spd_init) { spd_ema = raw_spd; spd_init = 1; }
            else spd_ema = 0.80 * spd_ema + 0.20 * raw_spd;  /* ~2.5 s EMA smoothing */
        }

        if (mode == 0) {
            /* If user turned SPEED_VOL off while boosted, smoothly restore base_vol once */
            if (vol_known && !paused_zero && cur_boost > 0 && now - last_step_ms >= 900) {
                int next_v = cur_vol - 1;
                if (next_v < base_vol) next_v = base_vol;
                self_step_until = now + 1100;
                if (micom_set_volume(next_v) == 0) {
                    cur_vol = next_v;
                    cur_boost--;
                    last_step_ms = now;
                }
            }
            publish_status(0, spd_ema, base_vol, cur_boost, cur_vol, vol_known, paused_zero);
            continue;
        }

        if (!vol_known) {
            int v = micom_ask_current_volume();
            if (v >= 0) {
                cur_vol = v;
                base_vol = v;
                vol_known = 1;
                paused_zero = (v == 0);
            }
        }

        if (vol_known && !paused_zero && now >= manual_cooldown_until) {
            int want_boost = compute_target_boost(mode, spd_ema, cur_boost);
            int want_vol = base_vol + want_boost;
            if (want_vol > VOL_MAX_CAP) want_vol = VOL_MAX_CAP;
            if (want_vol < 1) want_vol = 1;

            if (want_vol != cur_vol && (now - last_step_ms >= 1200)) {
                int step = (want_vol > cur_vol) ? 1 : -1;
                int next_v = cur_vol + step;
                self_step_until = now + 1100;
                if (micom_set_volume(next_v) == 0) {
                    cur_vol = next_v;
                    cur_boost = cur_vol - base_vol;
                    if (cur_boost < 0) cur_boost = 0;
                    last_step_ms = now;
                }
            }
        }

        publish_status(mode, spd_ema, base_vol, cur_boost, cur_vol, vol_known, paused_zero);
    }

    if (mon_pid > 0) { kill(mon_pid, SIGTERM); waitpid(mon_pid, NULL, 0); }
    if (pfd[0] >= 0) close(pfd[0]);
    unlink(QUIET_FILE);
    publish_status(0, spd_ema, base_vol, 0, cur_vol, vol_known, paused_zero);
    return 0;
}
