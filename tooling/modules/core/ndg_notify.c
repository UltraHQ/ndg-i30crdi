/*
 * ndg_notify — Native Gen5W Top-OSD Pop-Up Notification API & 90 °C Optimal Oil Temp Watcher.
 *
 * Talks directly over AF_UNIX D-Bus Session Bus to Hyundai/LG's native AppOSDManager:
 *   Destination: com.lge.hkmc.avn.appfunc.AppOSDManager
 *   Object Path: /com/lge/hkmc/avn/appfunc/appInterface
 *   Interface:   com.lge.hkmc.avn.appfunc.appInterface
 *   Method:      NotifyOSDRequest(ay)
 *
 * Binary payload layout (reverse-engineered from AppOSDManager::osdEvent @ 0x79320 & AppHomeScreen @ 0x7916b9):
 *   44-byte header (11 x int32_t LE):
 *     [0] type     = 3 (transient top toast popup, auto-hides after timeout)
 *     [1] evt      = 1 (centered Material toast pill: osdGeneral.qml) or 110 (tagged chip + text: osdGeneral_2_line.qml)
 *     [2] index    = 0 (normal toast) or 1 (alert toast)
 *     [3] show     = 1 (SHOW)
 *     [4] time     = duration in 100 ms ticks (e.g. 45 = 4.5 s)
 *     [5] id       = 77 (NDG app id; distinct from Climate=13 so system clears never abort it)
 *     [6] spec     = 0 (general spec; survives AV/Call/Climate clear events)
 *     [7] info     = semantic style / icon id (900=info blue, 901=ok green, 902=oil green+drop, 903=warn amber, 904=alert red)
 *     [8..10] icon1..3 = 0
 *   Followed immediately by UTF-8 string:
 *     "<StringA>\r<StringB>\r<StringC>\r<StringD>"  (must split on '\r' into >= 3 parts!)
 *
 * Modes:
 *   1. One-shot popup CLI / API:
 *      ndg_notify "Optimale Öltemperatur erreicht (90 °C)" [--tag "MOTOR"] [--style info|ok|oil|warn|alert] [--ms 5000]
 *   2. Background 90 °C Optimal Oil Temperature Watcher:
 *      ndg_notify --oil-daemon
 *   3. Unit / protocol self-test:
 *      ndg_notify --self-test
 */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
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

#define OSD_DEST    "com.lge.hkmc.avn.appfunc.AppOSDManager"
#define OSD_PATH    "/com/lge/hkmc/avn/appfunc/appInterface"
#define OSD_IFACE   "com.lge.hkmc.avn.appfunc.appInterface"
#define OSD_METHOD  "NotifyOSDRequest"

#define CAN_JSON    "/tmp/.ndg_can.json"
#define CONF_FILE   "/tmp/.ndg_settings.conf"
#define STATE_FILE  "/tmp/.ndg_oil_notify.json"

#define STYLE_INFO  900
#define STYLE_OK    901
#define STYLE_OIL   902
#define STYLE_WARN  903
#define STYLE_ALERT 904

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int sig) { (void)sig; g_stop = 1; }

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

static int parse_style(const char *s) {
    if (!s || !*s) return STYLE_INFO;
    if (strcasecmp(s, "ok") == 0 || strcasecmp(s, "success") == 0 || strcasecmp(s, "green") == 0) return STYLE_OK;
    if (strcasecmp(s, "oil") == 0 || strcasecmp(s, "temp") == 0 || strcasecmp(s, "warm") == 0) return STYLE_OIL;
    if (strcasecmp(s, "warn") == 0 || strcasecmp(s, "warning") == 0 || strcasecmp(s, "amber") == 0) return STYLE_WARN;
    if (strcasecmp(s, "alert") == 0 || strcasecmp(s, "err") == 0 || strcasecmp(s, "error") == 0 || strcasecmp(s, "red") == 0) return STYLE_ALERT;
    return STYLE_INFO;
}

/* Strip '\r' and '\n' so AppOSDManager's split('\r') framing can never break */
static void sanitize_field(const char *in, char *out, size_t cap) {
    if (!cap) return;
    size_t j = 0;
    if (in) {
        for (size_t i = 0; in[i] && j + 1 < cap; i++) {
            char c = in[i];
            if (c == '\r' || c == '\n' || c == '\t') c = ' ';
            out[j++] = c;
        }
    }
    out[j] = '\0';
}

/* Build exact 44-byte OSD header + '\r'-delimited 4-part UTF-8 payload */
static size_t build_osd_payload(uint8_t *out, size_t cap,
                                const char *tag, const char *msg,
                                int style_id, int duration_ms) {
    char clean_tag[96], clean_msg[256];
    sanitize_field(tag, clean_tag, sizeof(clean_tag));
    sanitize_field(msg, clean_msg, sizeof(clean_msg));

    int has_tag = (clean_tag[0] != '\0');
    int ticks = duration_ms / 100;
    if (ticks < 15) ticks = 15;
    if (ticks > 150) ticks = 150;

    int32_t hdr[11];
    memset(hdr, 0, sizeof(hdr));
    hdr[0] = 3;                              /* type = 3 (transient top toast) */
    hdr[1] = has_tag ? 110 : 1;              /* evt  = 110 (chip+line) or 1 (centered toast) */
    hdr[2] = (style_id == STYLE_ALERT) ? 1 : 0; /* index = 0 (general) or 1 (alert) */
    hdr[3] = 1;                              /* show = 1 (SHOW) */
    hdr[4] = ticks;                          /* time = ticks * 100 ms */
    hdr[5] = 77;                             /* id   = 77 (NDG notification id) */
    hdr[6] = 0;                              /* spec = 0 */
    hdr[7] = style_id;                       /* info = 900..904 */
    hdr[8] = 0;
    hdr[9] = 0;
    hdr[10] = 0;

    char text[400];
    int tn = snprintf(text, sizeof(text), "%s\r%s\r\r", clean_tag, clean_msg);
    if (tn < 0) return 0;
    size_t tlen = (size_t)tn;
    if (tlen >= sizeof(text)) tlen = sizeof(text) - 1;
    if (44 + tlen > cap) return 0;

    memcpy(out, hdr, 44);
    memcpy(out + 44, text, tlen);
    return 44 + tlen;
}

/* ==================== Auto-Discover Session D-Bus Address ==================== */
static int find_session_bus_addr(char *out, size_t cap) {
    const char *e = getenv("DBUS_SESSION_BUS_ADDRESS");
    if (e && *e) {
        snprintf(out, cap, "%s", e);
        return 0;
    }
    /* 1. Try /tmp/session_appmgr.env */
    FILE *f = fopen("/tmp/session_appmgr.env", "r");
    if (f) {
        char line[384];
        while (fgets(line, sizeof(line), f)) {
            char *p = strstr(line, "DBUS_SESSION_BUS_ADDRESS=");
            if (p) {
                p += 25;
                while (*p == '"' || *p == '\'') p++;
                size_t l = strcspn(p, "\"'\r\n");
                if (l > 0 && l < cap) {
                    memcpy(out, p, l);
                    out[l] = '\0';
                    fclose(f);
                    return 0;
                }
            }
        }
        fclose(f);
    }
    /* 2. Scan /proc/<pid>/environ of AppOSDManager / AppLauncher / AppHomeScreen */
    DIR *d = opendir("/proc");
    if (!d) return -1;
    struct dirent *de;
    while ((de = readdir(d)) != NULL) {
        if (!isdigit((unsigned char)de->d_name[0])) continue;
        char cpath[300], comm[64] = "";
        snprintf(cpath, sizeof(cpath), "/proc/%s/comm", de->d_name);
        int cfd = open(cpath, O_RDONLY);
        if (cfd < 0) continue;
        ssize_t cn = read(cfd, comm, sizeof(comm) - 1);
        close(cfd);
        if (cn <= 0) continue;
        comm[cn] = '\0';
        comm[strcspn(comm, "\r\n")] = '\0';
        if (strcmp(comm, "AppOSDManager") != 0 &&
            strcmp(comm, "AppLauncher") != 0 &&
            strcmp(comm, "AppHomeScreen") != 0) {
            continue;
        }
        char epath[300];
        snprintf(epath, sizeof(epath), "/proc/%s/environ", de->d_name);
        int efd = open(epath, O_RDONLY);
        if (efd < 0) continue;
        char ebuf[8192];
        ssize_t en = read(efd, ebuf, sizeof(ebuf) - 1);
        close(efd);
        if (en <= 0) continue;
        ssize_t i = 0;
        while (i < en) {
            const char *entry = ebuf + i;
            size_t elen = strnlen(entry, (size_t)(en - i));
            if (strncmp(entry, "DBUS_SESSION_BUS_ADDRESS=", 25) == 0 && elen > 25) {
                snprintf(out, cap, "%s", entry + 25);
                closedir(d);
                return 0;
            }
            i += (ssize_t)elen + 1;
        }
    }
    closedir(d);
    return -1;
}

/* ==================== Minimal Binary AF_UNIX D-Bus Client ==================== */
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

static int wr_all(int fd, const void *p, size_t n) {
    const uint8_t *c = (const uint8_t *)p;
    while (n) {
        ssize_t k = write(fd, c, n);
        if (k < 0) { if (errno == EINTR) continue; return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}

static int rd_all(int fd, void *p, size_t n, int tmo_ms) {
    uint8_t *c = (uint8_t *)p;
    while (n) {
        struct pollfd pf = { .fd = fd, .events = POLLIN };
        int pr = poll(&pf, 1, tmo_ms);
        if (pr <= 0) return -1;
        ssize_t k = read(fd, c, n);
        if (k <= 0) { if (k < 0 && errno == EINTR) continue; return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}

static uint32_t send_dbus_call(int fd, uint32_t *serial_io,
                               const char *dest, const char *path,
                               const char *iface, const char *member,
                               const uint8_t *ay, size_t ayn) {
    DBuf body = {0}, h = {0}, m = {0};
    if (ay) { db_u32(&body, (uint32_t)ayn); db_put(&body, ay, ayn); }
    db_hfield(&h, 1, "o", path);
    db_hfield(&h, 2, "s", iface);
    db_hfield(&h, 3, "s", member);
    db_hfield(&h, 6, "s", dest);
    if (ay) db_hfield(&h, 8, "g", "ay");
    uint32_t serial = (*serial_io)++;
    uint8_t fix[4] = { 'l', 1, 0, 1 };
    db_put(&m, fix, 4);
    uint32_t bl = (uint32_t)body.n; db_put(&m, &bl, 4);
    db_put(&m, &serial, 4);
    uint32_t hl = (uint32_t)h.n; db_put(&m, &hl, 4);
    db_put(&m, h.b, h.n); db_pad(&m, 8);
    if (body.n) db_put(&m, body.b, body.n);
    int r = wr_all(fd, m.b, m.n);
    free(body.b); free(h.b); free(m.b);
    return r < 0 ? 0 : serial;
}

static int wait_dbus_reply(int fd, uint32_t want_serial, int tmo_ms) {
    int64_t until = now_mono_ms() + tmo_ms;
    for (;;) {
        int64_t left = until - now_mono_ms();
        if (left <= 0) return -1;
        uint8_t fx[16];
        if (rd_all(fd, fx, 16, (int)left) < 0) return -1;
        if (fx[0] != 'l') return -1;
        uint32_t bl = 0, hl = 0;
        memcpy(&bl, fx + 4, 4);
        memcpy(&hl, fx + 12, 4);
        size_t pad = (8 - ((16 + hl) % 8)) % 8;
        size_t rest = hl + pad + bl;
        if (rest > (1u << 18)) return -1;
        uint8_t *x = malloc(rest + 1);
        if (!x || rd_all(fd, x, rest, 1000) < 0) { free(x); return -1; }
        uint32_t rs = 0;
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
                uint32_t l; memcpy(&l, x + o, 4); o += 4 + l + 1;
            } else if (sig == 'g') {
                uint8_t l = x[o++]; o += l + 1;
            } else {
                break;
            }
        }
        free(x);
        if ((fx[1] == 2 || fx[1] == 3) && rs == want_serial) {
            return (fx[1] == 2) ? 0 : -2;
        }
    }
}

static int send_osd_notification(const char *tag, const char *msg, int style_id, int duration_ms) {
    uint8_t payload[512];
    size_t plen = build_osd_payload(payload, sizeof(payload), tag, msg, style_id, duration_ms);
    if (plen < 48) return -1;

    char addr[384] = "";
    if (find_session_bus_addr(addr, sizeof(addr)) < 0) return -2;

    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) return -3;

    struct sockaddr_un a;
    memset(&a, 0, sizeof(a));
    a.sun_family = AF_UNIX;
    socklen_t al = sizeof(a);
    const char *v = NULL;
    char tmp[104];
    if ((v = strstr(addr, "unix:path=")) != NULL) {
        snprintf(tmp, sizeof(tmp), "%s", v + 10);
        tmp[strcspn(tmp, ",;\r\n")] = '\0';
        snprintf(a.sun_path, sizeof(a.sun_path), "%s", tmp);
    } else if ((v = strstr(addr, "unix:abstract=")) != NULL) {
        snprintf(tmp, sizeof(tmp), "%s", v + 14);
        tmp[strcspn(tmp, ",;\r\n")] = '\0';
        memset(a.sun_path, 0, sizeof(a.sun_path));
        size_t sl = strlen(tmp);
        if (sl > sizeof(a.sun_path) - 2) sl = sizeof(a.sun_path) - 2;
        memcpy(a.sun_path + 1, tmp, sl);
        al = (socklen_t)(offsetof(struct sockaddr_un, sun_path) + 1 + sl);
    } else {
        close(fd);
        return -4;
    }

    if (connect(fd, (struct sockaddr *)&a, al) < 0) {
        close(fd);
        return -5;
    }

    char uid[16], hex[40] = "", line[256];
    snprintf(uid, sizeof(uid), "%u", (unsigned)getuid());
    for (char *p = uid; *p; p++) {
        snprintf(hex + strlen(hex), sizeof(hex) - strlen(hex), "%02x", (unsigned char)*p);
    }
    char auth[96];
    int n = snprintf(auth, sizeof(auth), "AUTH EXTERNAL %s\r\n", hex);
    if (wr_all(fd, "\0", 1) < 0 || wr_all(fd, auth, (size_t)n) < 0) { close(fd); return -6; }
    size_t k = 0;
    while (k < sizeof(line) - 1) {
        if (rd_all(fd, line + k, 1, 2000) < 0) break;
        if (line[k++] == '\n') break;
    }
    line[k] = '\0';
    if (strncmp(line, "OK ", 3) != 0 || wr_all(fd, "BEGIN\r\n", 7) < 0) { close(fd); return -7; }

    uint32_t serial = 1;
    uint32_t s_hello = send_dbus_call(fd, &serial, "org.freedesktop.DBus", "/org/freedesktop/DBus",
                                      "org.freedesktop.DBus", "Hello", NULL, 0);
    if (!s_hello || wait_dbus_reply(fd, s_hello, 2000) < 0) { close(fd); return -8; }

    uint32_t s_osd = send_dbus_call(fd, &serial, OSD_DEST, OSD_PATH, OSD_IFACE, OSD_METHOD, payload, plen);
    int rc = (!s_osd || wait_dbus_reply(fd, s_osd, 2500) < 0) ? -9 : 0;
    close(fd);
    return rc;
}

/* ==================== 90 °C Optimal Engine Oil Temperature Watcher ==================== */
static int read_setting_enabled(void) {
    FILE *f = fopen(CONF_FILE, "r");
    if (!f) return 1;
    char line[128];
    int val = 1;
    while (fgets(line, sizeof(line), f)) {
        if (strncmp(line, "OIL_WARM_NOTIFY=", 16) == 0) {
            val = (atoi(line + 16) != 0) ? 1 : 0;
        }
    }
    fclose(f);
    return val;
}

static int read_json_num(const char *buf, const char *key, double *out) {
    char pat[48];
    snprintf(pat, sizeof(pat), "\"%s\":", key);
    const char *p = strstr(buf, pat);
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

typedef struct {
    int armed;           /* 1 once engine observed warming up (< 85 °C while running) */
    int notified;        /* 1 once 90 °C popup has been shown for this warm-up cycle */
    int cold_streak;     /* consecutive valid running samples < 85 °C */
    int warm_streak;     /* consecutive valid running samples >= 90 °C */
    int initial_checked; /* 1 if we already saw >= 3 running samples >= 88 °C at boot (already warm!) */
    int hot_boot_streak;
} OilState;

/* Returns 1 when the 90 °C notification should fire on this sample */
static int oil_step(OilState *st, int oil_ok, double oil_c, int rpm_ok, double rpm) {
    if (!oil_ok || oil_c < -35.0 || oil_c > 155.0) return 0;
    int engine_running = (!rpm_ok) ? 0 : (rpm >= 480.0);
    if (!engine_running) return 0;

    /* Re-arm if engine genuinely cooled back down below 70 °C */
    if (st->notified && oil_c < 70.0) {
        st->cold_streak++;
        if (st->cold_streak >= 3) {
            st->notified = 0;
            st->armed = 1;
            st->warm_streak = 0;
        }
        return 0;
    }

    if (st->notified) return 0;

    if (!st->armed) {
        if (oil_c < 85.0) {
            st->cold_streak++;
            st->hot_boot_streak = 0;
            if (st->cold_streak >= 3) {
                st->armed = 1;
                st->warm_streak = 0;
            }
        } else if (!st->initial_checked && oil_c >= 88.0) {
            /* Engine was already at operating temp (>= 88 °C) when head unit booted -> suppress redundant hot-restart popup */
            st->hot_boot_streak++;
            if (st->hot_boot_streak >= 3) {
                st->initial_checked = 1;
                st->notified = 1;
                st->cold_streak = 0;
            }
        } else if (!st->initial_checked && oil_c >= 85.0 && oil_c < 88.0) {
            /* Started between 85..87.9 °C and climbing towards 90 °C -> arm it */
            st->cold_streak++;
            if (st->cold_streak >= 3) {
                st->armed = 1;
                st->warm_streak = 0;
            }
        }
        return 0;
    }

    /* Armed: wait for 3 consecutive running readings >= 90.0 °C (~6 s sustained, immune to single-frame glitches) */
    if (oil_c >= 90.0) {
        st->warm_streak++;
        if (st->warm_streak >= 3) {
            st->notified = 1;
            st->cold_streak = 0;
            return 1;
        }
    } else {
        st->warm_streak = 0;
    }
    return 0;
}

static int run_oil_daemon(void) {
    signal(SIGTERM, on_sig);
    signal(SIGINT, on_sig);

    OilState st;
    memset(&st, 0, sizeof(st));

    while (!g_stop) {
        if (!read_setting_enabled()) {
            write_atomic(STATE_FILE, "{\"enabled\":0,\"state\":\"off\"}\n");
            for (int i = 0; i < 20 && !g_stop; i++) usleep(100000);
            continue;
        }

        char buf[8192];
        int fd = open(CAN_JSON, O_RDONLY);
        double oil_c = 0.0, oil_ok_d = 0.0, rpm = 0.0, rpm_ok_d = 0.0;
        int have_oil = 0, have_rpm = 0;
        if (fd >= 0) {
            ssize_t n = read(fd, buf, sizeof(buf) - 1);
            close(fd);
            if (n > 0) {
                buf[n] = '\0';
                have_oil = read_json_num(buf, "OIL_C_OK", &oil_ok_d) && ((int)oil_ok_d == 1) &&
                           read_json_num(buf, "OIL_C", &oil_c);
                have_rpm = read_json_num(buf, "RPM_OK", &rpm_ok_d) && ((int)rpm_ok_d == 1) &&
                           read_json_num(buf, "RPM", &rpm);
            }
        }

        if (oil_step(&st, have_oil, oil_c, have_rpm, rpm)) {
            char msg[160];
            snprintf(msg, sizeof(msg), "Optimale Öltemperatur erreicht (%.0f °C) — Motor warm", oil_c);
            int rc = send_osd_notification("MOTOR · 90 °C", msg, STYLE_OIL, 5500);
            if (rc < 0) {
                /* Retry once after 1.5 s if AppOSDManager was mid-reload */
                usleep(1500000);
                (void)send_osd_notification("MOTOR · 90 °C", msg, STYLE_OIL, 5500);
            }
        }

        char sjson[256];
        snprintf(sjson, sizeof(sjson),
                 "{\"enabled\":1,\"oil_ok\":%d,\"oil_c\":%.1f,\"armed\":%d,\"notified\":%d}\n",
                 have_oil, have_oil ? oil_c : 0.0, st.armed, st.notified);
        write_atomic(STATE_FILE, sjson);

        for (int i = 0; i < 20 && !g_stop; i++) usleep(100000); /* 2.0 s interval */
    }
    return 0;
}

static int run_self_test(void) {
    /* 1. Verify binary 44-byte OSD struct + '\r' payload framing */
    uint8_t p[512];
    size_t n = build_osd_payload(p, sizeof(p), "MOTOR · 90 °C", "Optimale Öltemperatur erreicht", STYLE_OIL, 5500);
    if (n <= 44) { fprintf(stderr, "FAIL: payload len %zu\n", n); return 1; }
    int32_t hdr[11];
    memcpy(hdr, p, 44);
    if (hdr[0] != 3 || hdr[1] != 110 || hdr[2] != 0 || hdr[3] != 1 || hdr[4] != 55 || hdr[5] != 77 || hdr[7] != STYLE_OIL) {
        fprintf(stderr, "FAIL: bad header fields\n");
        return 1;
    }
    int cr_count = 0;
    for (size_t i = 44; i < n; i++) if (p[i] == '\r') cr_count++;
    if (cr_count != 3) { fprintf(stderr, "FAIL: expected 3 CR delimiters (4 parts), got %d\n", cr_count); return 1; }

    /* Single-message (no tag) uses evt=1 (osdGeneral.qml) */
    size_t n2 = build_osd_payload(p, sizeof(p), "", "Test-Nachricht", STYLE_INFO, 3500);
    memcpy(hdr, p, 44);
    if (n2 <= 44 || hdr[1] != 1 || hdr[4] != 35 || hdr[7] != STYLE_INFO) {
        fprintf(stderr, "FAIL: untagged header\n");
        return 1;
    }

    /* 2. Verify 90 °C Oil State Machine (cold start -> 90 °C fires once; hot restart >= 88 °C suppressed; cool < 70 °C re-arms) */
    OilState st;
    memset(&st, 0, sizeof(st));
    /* Cold start at 25 °C -> arms after 3 running samples, ignores single 150 °C glitch */
    for (int i = 0; i < 3; i++) if (oil_step(&st, 1, 25.0 + i, 1, 820.0)) return 1;
    if (!st.armed || st.notified) { fprintf(stderr, "FAIL: did not arm on cold start\n"); return 1; }
    if (oil_step(&st, 1, 150.0, 1, 820.0)) { fprintf(stderr, "FAIL: triggered on 1-frame spike\n"); return 1; }
    if (oil_step(&st, 1, 84.0, 1, 820.0)) return 1;
    /* Genuine warm-up crossing 90 °C for 3 samples */
    if (oil_step(&st, 1, 90.0, 1, 1500.0)) return 1;
    if (oil_step(&st, 1, 90.5, 1, 1500.0)) return 1;
    if (!oil_step(&st, 1, 91.0, 1, 1500.0)) { fprintf(stderr, "FAIL: did not fire on 3rd >=90C sample\n"); return 1; }
    /* Never fires again while warm */
    if (oil_step(&st, 1, 95.0, 1, 1800.0)) { fprintf(stderr, "FAIL: duplicate notification\n"); return 1; }
    /* Cool down below 70 °C re-arms */
    for (int i = 0; i < 3; i++) if (oil_step(&st, 1, 62.0, 1, 800.0)) return 1;
    if (st.notified || !st.armed) { fprintf(stderr, "FAIL: did not re-arm after cooldown\n"); return 1; }

    /* Hot restart at 92 °C -> suppressed */
    memset(&st, 0, sizeof(st));
    for (int i = 0; i < 5; i++) {
        if (oil_step(&st, 1, 92.0, 1, 800.0)) { fprintf(stderr, "FAIL: fired on hot restart\n"); return 1; }
    }
    if (!st.notified) { fprintf(stderr, "FAIL: hot restart not latched\n"); return 1; }

    printf("ndg_notify self-test: OK\n");
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) {
        return run_self_test();
    }
    if (argc >= 2 && strcmp(argv[1], "--oil-daemon") == 0) {
        return run_oil_daemon();
    }

    const char *msg = NULL;
    const char *tag = "";
    const char *style = "info";
    int duration_ms = 4500;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--tag") == 0 && i + 1 < argc) {
            tag = argv[++i];
        } else if (strcmp(argv[i], "--style") == 0 && i + 1 < argc) {
            style = argv[++i];
        } else if (strcmp(argv[i], "--ms") == 0 && i + 1 < argc) {
            duration_ms = atoi(argv[++i]);
        } else if (argv[i][0] != '-' && !msg) {
            msg = argv[i];
        }
    }

    if (!msg || !*msg) {
        fprintf(stderr, "Usage: ndg_notify \"<message>\" [--tag \"<badge>\"] [--style info|ok|oil|warn|alert] [--ms 4500]\n"
                        "       ndg_notify --oil-daemon\n");
        return 2;
    }

    int rc = send_osd_notification(tag, msg, parse_style(style), duration_ms);
    if (rc < 0) {
        fprintf(stderr, "ndg_notify: D-Bus OSD call failed (rc=%d)\n", rc);
        return 1;
    }
    return 0;
}
