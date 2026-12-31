/*
 * ndg_web — Lightweight RAM-only HTTP/1.1 Mobile WebUI server for NDG (i30 CRDi).
 *
 * Serves the Material 3 Mobile PWA over the Wireless Android Auto SoftAP (10.10.0.1:8080).
 * Reads live JSON state from /tmp/.ndg_*.json and dispatches actions strictly through
 * the existing /tmp/.ndg_tap/ channel (same safety guarantees as NdgHub.qml).
 *
 * Usage:
 *   ndg_web [port]        (default 8080, binds 0.0.0.0; firewall restricts to 10.10.0.0/24)
 *   ndg_web --self-test
 */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>
#include <utime.h>

#include "ndg_web_ui.h"

static volatile sig_atomic_t g_stop = 0;
static void on_sig(int sig) { (void)sig; g_stop = 1; }

static int write_all(int fd, const void *buf, size_t len) {
    const char *p = (const char *)buf;
    while (len > 0) {
        ssize_t n = write(fd, p, len);
        if (n < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        p += n;
        len -= (size_t)n;
    }
    return 0;
}

static void send_resp(int fd, const char *status, const char *ctype, const char *body, size_t blen) {
    char hdr[512];
    int n = snprintf(hdr, sizeof(hdr),
        "HTTP/1.1 %s\r\n"
        "Content-Type: %s\r\n"
        "Content-Length: %zu\r\n"
        "Cache-Control: no-store\r\n"
        "Connection: close\r\n\r\n",
        status, ctype, blen);
    if (n > 0) write_all(fd, hdr, (size_t)n);
    if (body && blen > 0) write_all(fd, body, blen);
}

static char *read_file_text(const char *path, size_t max_bytes) {
    int fd = open(path, O_RDONLY);
    if (fd < 0) return NULL;
    char *buf = (char *)malloc(max_bytes + 1);
    if (!buf) { close(fd); return NULL; }
    size_t got = 0;
    while (got < max_bytes) {
        ssize_t n = read(fd, buf + got, max_bytes - got);
        if (n <= 0) break;
        got += (size_t)n;
    }
    close(fd);
    buf[got] = '\0';
    return buf;
}

static int looks_json(const char *s) {
    if (!s) return 0;
    while (*s && isspace((unsigned char)*s)) s++;
    return (*s == '{' || *s == '[');
}

static int query_param(const char *query, const char *key, char *out, size_t cap) {
    size_t klen = strlen(key);
    const char *p = query;
    while (p && *p) {
        if (strncmp(p, key, klen) == 0 && p[klen] == '=') {
            const char *v = p + klen + 1;
            size_t i = 0;
            while (*v && *v != '&' && *v != ' ' && i + 1 < cap) {
                if (*v == '%' && isxdigit((unsigned char)v[1]) && isxdigit((unsigned char)v[2])) {
                    char hx[3] = { v[1], v[2], 0 };
                    out[i++] = (char)strtol(hx, NULL, 16);
                    v += 3;
                } else if (*v == '+') {
                    out[i++] = ' ';
                    v++;
                } else {
                    out[i++] = *v++;
                }
            }
            out[i] = '\0';
            return 1;
        }
        p = strchr(p, '&');
        if (p) p++;
    }
    return 0;
}

static int valid_tap_id(const char *s) {
    if (!s || !s[0] || strlen(s) > 64) return 0;
    if (strstr(s, "..")) return 0;
    for (; *s; s++) {
        if (!(isalnum((unsigned char)*s) || *s == '.' || *s == '-' || *s == '_')) return 0;
    }
    return 1;
}

static int trigger_tap(const char *tap_id) {
    if (!valid_tap_id(tap_id)) return -1;
    char path[160];
    snprintf(path, sizeof(path), "/tmp/.ndg_tap/%s", tap_id);
    int fd = open(path, O_RDONLY);
    if (fd < 0) return -1;
    char tmp[16];
    ssize_t r = read(fd, tmp, sizeof(tmp));
    (void)r;
    close(fd);
    /* Also bump atime explicitly in case /tmp is mounted relatime/noatime */
    struct stat st;
    if (stat(path, &st) == 0) {
        struct timeval tv[2];
        gettimeofday(&tv[0], NULL);
        tv[1].tv_sec = st.st_mtime;
        tv[1].tv_usec = 0;
        utimes(path, tv);
    }
    return 0;
}

static int handle_set_setting(const char *key, const char *val) {
    if (!key || !key[0] || strlen(key) > 32 || !val || !val[0] || strlen(val) > 8) return -1;
    for (const char *p = key; *p; p++) {
        if (!(isupper((unsigned char)*p) || isdigit((unsigned char)*p) || *p == '_')) return -1;
    }
    for (const char *p = val; *p; p++) {
        if (!isdigit((unsigned char)*p)) return -1;
    }
    /* Match NdgHub.qml: touch/read /tmp/.ndg_tap/aa/<KEY>_<VAL>, then tap core.settings-apply */
    char choice[160];
    snprintf(choice, sizeof(choice), "/tmp/.ndg_tap/aa/%s_%s", key, val);
    int fd = open(choice, O_RDONLY);
    if (fd < 0) {
        /* Create choice file if key/val wasn't pre-populated by payload.sh */
        fd = open(choice, O_CREAT | O_RDWR, 0644);
    }
    if (fd >= 0) {
        char tmp[8];
        ssize_t r = read(fd, tmp, sizeof(tmp));
        (void)r;
        close(fd);
        struct timeval tv[2];
        gettimeofday(&tv[0], NULL);
        tv[1] = tv[0];
        utimes(choice, tv);
    }
    return trigger_tap("core.settings-apply");
}

static void build_settings_json(char *out, size_t cap) {
    size_t pos = 0;
    pos += (size_t)snprintf(out + pos, cap - pos, "{");
    FILE *f = fopen("/tmp/.ndg_settings.conf", "r");
    if (f) {
        char line[128];
        int first = 1;
        while (fgets(line, sizeof(line), f)) {
            if (line[0] == '#' || !isupper((unsigned char)line[0])) continue;
            char *eq = strchr(line, '=');
            if (!eq) continue;
            *eq = '\0';
            char *v = eq + 1;
            char *nl = strpbrk(v, "\r\n ");
            if (nl) *nl = '\0';
            if (!v[0] || !isdigit((unsigned char)v[0])) continue;
            if (pos + strlen(line) + strlen(v) + 12 >= cap) break;
            pos += (size_t)snprintf(out + pos, cap - pos, "%s\"%s\":%s", first ? "" : ",", line, v);
            first = 0;
        }
        fclose(f);
    }
    snprintf(out + pos, cap - pos, "}");
}

static void handle_api_all(int fd) {
    char *st = read_file_text("/tmp/.ndg_state.json", 32768);
    if (!looks_json(st)) { free(st); st = read_file_text("/tmp/.ndg_ui.json", 32768); }
    char *cn = read_file_text("/tmp/.ndg_can.json", 32768);
    char *fs = read_file_text("/tmp/.ndg_fast.json", 8192);
    char *dg = read_file_text("/tmp/.ndg_diag.json", 32768);
    char *lv = read_file_text("/tmp/.ndg_diag_live.json", 8192);
    char *ot = read_file_text("/tmp/.ndg_ota_status.json", 1024);
    char *md = read_file_text("/tmp/.ndg_macdev.json", 1024);
    char *sv = read_file_text("/tmp/.ndg_svol_status.json", 512);
    char setj[4096];
    build_settings_json(setj, sizeof(setj));

    /* Read installed build version from stick's or RAM's ndg-build.conf */
    char ver[64] = "";
    char *sdir = read_file_text("/tmp/.ndg_stick_dir", 256);
    const char *bpaths[3] = { NULL, "/tmp/.ndg_rt/ndg-build.conf", "/tmp/.ndg_code/ndg-build.conf" };
    char sbpath[320];
    if (sdir) {
        char *nl = strpbrk(sdir, "\r\n");
        if (nl) *nl = '\0';
        snprintf(sbpath, sizeof(sbpath), "%s/ndg-build.conf", sdir);
        bpaths[0] = sbpath;
    }
    for (int bi = 0; bi < 3 && !ver[0]; bi++) {
        if (!bpaths[bi]) continue;
        FILE *bf = fopen(bpaths[bi], "r");
        if (!bf) continue;
        char line[128];
        while (fgets(line, sizeof(line), bf)) {
            char *v = NULL;
            if (strncmp(line, "NDG_VER=", 8) == 0) v = line + 8;
            else if (strncmp(line, "ver=", 4) == 0) v = line + 4;
            if (v) {
                char *e = strpbrk(v, "\r\n\"' ");
                if (e) *e = '\0';
                snprintf(ver, sizeof(ver), "%.63s", v);
                break;
            }
        }
        fclose(bf);
    }
    free(sdir);

    size_t cap = 131072;
    char *out = (char *)malloc(cap);
    if (out) {
        int n = snprintf(out, cap,
            "{\"ver\":\"%s\",\"macdev\":%s,\"speedvol\":%s,\"state\":%s,\"can\":%s,\"fast\":%s,\"diag\":%s,\"live\":%s,\"ota\":%s,\"settings\":%s}",
            ver,
            looks_json(md) ? md : "null",
            looks_json(sv) ? sv : "null",
            looks_json(st) ? st : "null",
            looks_json(cn) ? cn : "null",
            looks_json(fs) ? fs : "null",
            looks_json(dg) ? dg : "null",
            looks_json(lv) ? lv : "null",
            looks_json(ot) ? ot : "null",
            setj);
        if (n > 0) send_resp(fd, "200 OK", "application/json", out, (size_t)n);
        free(out);
    }
    free(st); free(cn); free(fs); free(dg); free(lv); free(ot); free(md); free(sv);
}

static void handle_upload(int cfd, const char *hdr, const char *body_start, size_t body_have) {
    /* Find Content-Length (case-insensitive) */
    long clen = -1;
    const char *p = hdr;
    while (p && *p) {
        if (strncasecmp(p, "Content-Length:", 15) == 0) {
            clen = strtol(p + 15, NULL, 10);
            break;
        }
        p = strchr(p, '\n');
        if (p) p++;
    }
    if (clen < 4096 || clen > 24 * 1024 * 1024) {
        send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"ZIP Groesse ungueltig (4KB..24MB)\"}", 49);
        return;
    }

    struct timeval tv = { .tv_sec = 30, .tv_usec = 0 };
    setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));

    int ofd = open("/tmp/.ndg_ota.zip", O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (ofd < 0) {
        send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"kann /tmp/.ndg_ota.zip nicht schreiben\"}", 55);
        return;
    }

    unsigned char magic[4] = {0, 0, 0, 0};
    size_t written = 0;
    if (body_have > 0) {
        size_t w = body_have > (size_t)clen ? (size_t)clen : body_have;
        for (size_t i = 0; i < w && i < 4; i++) magic[i] = (unsigned char)body_start[i];
        if (write_all(ofd, body_start, w) < 0) { close(ofd); unlink("/tmp/.ndg_ota.zip"); send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"write failed\"}", 29); return; }
        written += w;
    }

    char buf[8192];
    while (written < (size_t)clen) {
        size_t need = (size_t)clen - written;
        if (need > sizeof(buf)) need = sizeof(buf);
        ssize_t n = read(cfd, buf, need);
        if (n <= 0) {
            if (n < 0 && errno == EINTR) continue;
            close(ofd); unlink("/tmp/.ndg_ota.zip");
            send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"Upload abgebrochen\"}", 35);
            return;
        }
        for (size_t i = 0; i < (size_t)n && written + i < 4; i++) magic[written + i] = (unsigned char)buf[i];
        if (write_all(ofd, buf, (size_t)n) < 0) { close(ofd); unlink("/tmp/.ndg_ota.zip"); send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"write failed\"}", 29); return; }
        written += (size_t)n;
    }
    close(ofd);

    if (magic[0] != 'P' || magic[1] != 'K' || magic[2] != 0x03 || magic[3] != 0x04) {
        unlink("/tmp/.ndg_ota.zip");
        send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"Keine gueltige ZIP-Datei\"}", 39);
        return;
    }

    FILE *sf = fopen("/tmp/.ndg_ota_status.json", "w");
    if (sf) {
        fprintf(sf, "{\"state\":\"installing\",\"msg\":\"ZIP empfangen (%zu KB), installiere auf USB...\"}\n", written / 1024);
        fclose(sf);
    }
    if (trigger_tap("core.ota-update") != 0) {
        send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"ota-update tap fehlt\"}", 37);
        return;
    }
    char resp[96];
    int rn = snprintf(resp, sizeof(resp), "{\"ok\":1,\"bytes\":%zu}", written);
    send_resp(cfd, "200 OK", "application/json", resp, (size_t)rn);
}

static size_t json_escape(const char *src, size_t slen, char *dst, size_t dcap) {
    size_t j = 0;
    for (size_t i = 0; i < slen && j + 6 < dcap; i++) {
        unsigned char c = (unsigned char)src[i];
        if (c == '"' || c == '\\') { dst[j++] = '\\'; dst[j++] = (char)c; }
        else if (c == '\n') { dst[j++] = '\\'; dst[j++] = 'n'; }
        else if (c == '\r') { dst[j++] = '\\'; dst[j++] = 'r'; }
        else if (c == '\t') { dst[j++] = '\\'; dst[j++] = 't'; }
        else if (c < 0x20) { j += (size_t)snprintf(dst + j, dcap - j, "\\u%04x", c); }
        else { dst[j++] = (char)c; }
    }
    dst[j] = '\0';
    return j;
}

static void handle_exec(int cfd, const char *hdr, const char *body_start, size_t body_have) {
    long clen = -1;
    const char *p = hdr;
    while (p && *p) {
        if (strncasecmp(p, "Content-Length:", 15) == 0) { clen = strtol(p + 15, NULL, 10); break; }
        p = strchr(p, '\n');
        if (p) p++;
    }
    if (clen <= 0 || clen > 8192) {
        send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"Snippet leer oder >8KB\"}", 39);
        return;
    }

    char cmd[8193];
    size_t got = 0;
    if (body_have > 0) {
        size_t cp = body_have > (size_t)clen ? (size_t)clen : body_have;
        memcpy(cmd, body_start, cp);
        got = cp;
    }
    while (got < (size_t)clen) {
        ssize_t n = read(cfd, cmd + got, (size_t)clen - got);
        if (n <= 0) { if (n < 0 && errno == EINTR) continue; break; }
        got += (size_t)n;
    }
    cmd[got] = '\0';

    int sfd = open("/tmp/.ndg_exec.sh", O_WRONLY | O_CREAT | O_TRUNC, 0700);
    if (sfd < 0) {
        send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"write script failed\"}", 36);
        return;
    }
    write_all(sfd, cmd, got);
    write_all(sfd, "\n", 1);
    close(sfd);

    int pfd[2];
    if (pipe(pfd) < 0) {
        send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"pipe failed\"}", 28);
        return;
    }
    pid_t pid = fork();
    if (pid < 0) {
        close(pfd[0]); close(pfd[1]);
        send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"fork failed\"}", 28);
        return;
    }
    if (pid == 0) {
        setpgid(0, 0);
        close(pfd[0]);
        dup2(pfd[1], STDOUT_FILENO);
        dup2(pfd[1], STDERR_FILENO);
        close(pfd[1]);
        execl("/bin/sh", "sh", "/tmp/.ndg_exec.sh", (char *)NULL);
        _exit(127);
    }
    close(pfd[1]);

    size_t out_cap = 32768;
    char *raw = (char *)malloc(out_cap);
    size_t out_len = 0;
    int timed_out = 0;
    struct timeval tv_start, tv_now;
    gettimeofday(&tv_start, NULL);
    const int limit_ms = 18000;

    if (raw) {
        while (out_len < out_cap - 1) {
            gettimeofday(&tv_now, NULL);
            int el = (int)((tv_now.tv_sec - tv_start.tv_sec) * 1000 + (tv_now.tv_usec - tv_start.tv_usec) / 1000);
            int rem = limit_ms - el;
            if (rem <= 0) { timed_out = 1; break; }
            struct pollfd pf = { .fd = pfd[0], .events = POLLIN };
            int pr = poll(&pf, 1, rem > 500 ? 500 : rem);
            if (pr > 0) {
                ssize_t n = read(pfd[0], raw + out_len, out_cap - 1 - out_len);
                if (n <= 0) break;
                out_len += (size_t)n;
            } else if (pr < 0 && errno != EINTR) {
                break;
            }
        }
    }
    close(pfd[0]);
    if (timed_out) kill(-pid, SIGKILL);
    int st = 0;
    waitpid(pid, &st, 0);
    int rc = WIFEXITED(st) ? WEXITSTATUS(st) : (timed_out ? 124 : 1);

    size_t jcap = out_len * 6 + 128;
    char *jbuf = (char *)malloc(jcap);
    if (jbuf) {
        int h = snprintf(jbuf, jcap, "{\"ok\":1,\"rc\":%d,\"timeout\":%d,\"out\":\"", rc, timed_out);
        size_t pos = (h > 0) ? (size_t)h : 0;
        if (raw) pos += json_escape(raw, out_len, jbuf + pos, jcap - pos - 4);
        pos += (size_t)snprintf(jbuf + pos, jcap - pos, "\"}");
        send_resp(cfd, "200 OK", "application/json", jbuf, pos);
        free(jbuf);
    }
    free(raw);
}

static void handle_client(int cfd) {
    struct timeval tv = { .tv_sec = 2, .tv_usec = 0 };
    setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(cfd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    char req[4096];
    size_t got = 0;
    char *hend = NULL;
    while (got < sizeof(req) - 1) {
        ssize_t n = read(cfd, req + got, sizeof(req) - 1 - got);
        if (n <= 0) break;
        got += (size_t)n;
        req[got] = '\0';
        hend = strstr(req, "\r\n\r\n");
        if (hend) break;
    }
    if (got == 0) return;

    char method[16] = "", target[512] = "";
    if (sscanf(req, "%15s %511s", method, target) != 2) {
        send_resp(cfd, "400 Bad Request", "text/plain", "bad request", 11);
        return;
    }

    char *q = strchr(target, '?');
    if (q) *q++ = '\0';

    if (strcmp(target, "/api/upload") == 0 && strcmp(method, "POST") == 0) {
        const char *bstart = hend ? (hend + 4) : (req + got);
        size_t bhave = hend ? (got - (size_t)(bstart - req)) : 0;
        handle_upload(cfd, req, bstart, bhave);
        return;
    }
    if (strcmp(target, "/api/exec") == 0 && strcmp(method, "POST") == 0) {
        const char *bstart = hend ? (hend + 4) : (req + got);
        size_t bhave = hend ? (got - (size_t)(bstart - req)) : 0;
        handle_exec(cfd, req, bstart, bhave);
        return;
    }

    if (strcmp(target, "/") == 0 || strcmp(target, "/index.html") == 0) {
        send_resp(cfd, "200 OK", "text/html; charset=utf-8", NDG_WEB_INDEX_HTML, strlen(NDG_WEB_INDEX_HTML));
    } else if (strcmp(target, "/manifest.json") == 0) {
        send_resp(cfd, "200 OK", "application/manifest+json", NDG_WEB_MANIFEST, strlen(NDG_WEB_MANIFEST));
    } else if (strcmp(target, "/api/all") == 0) {
        handle_api_all(cfd);
    } else if (strcmp(target, "/api/tap") == 0) {
        char id[96] = "";
        if (q && query_param(q, "id", id, sizeof(id)) && trigger_tap(id) == 0) {
            send_resp(cfd, "200 OK", "application/json", "{\"ok\":1}", 8);
        } else {
            send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"invalid tap\"}", 28);
        }
    } else if (strcmp(target, "/api/notify") == 0) {
        char msg[240] = "", tag[72] = "", style[24] = "info", ms[16] = "4500";
        if (!q || !query_param(q, "msg", msg, sizeof(msg)) || !msg[0]) {
            send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"missing msg\"}", 28);
        } else {
            (void)query_param(q, "tag", tag, sizeof(tag));
            (void)query_param(q, "style", style, sizeof(style));
            (void)query_param(q, "ms", ms, sizeof(ms));
            const char *bins[] = { "/tmp/.ndg_oil_bin/ndg_notify", "/tmp/.ndg_rt/bin/ndg_notify", NULL };
            char stick_bin[256] = "";
            char *sd = read_file_text("/tmp/.ndg_stick_dir", 200);
            if (sd) {
                sd[strcspn(sd, "\r\n")] = '\0';
                snprintf(stick_bin, sizeof(stick_bin), "%s/bin/ndg_notify", sd);
                free(sd);
            }
            const char *bpath = NULL;
            for (int bi = 0; bins[bi]; bi++) if (access(bins[bi], X_OK) == 0) { bpath = bins[bi]; break; }
            if (!bpath && stick_bin[0] && access(stick_bin, X_OK) == 0) bpath = stick_bin;
            if (!bpath) {
                send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"ndg_notify missing\"}", 35);
            } else {
                pid_t pid = fork();
                if (pid == 0) {
                    if (tag[0]) execl(bpath, "ndg_notify", msg, "--tag", tag, "--style", style, "--ms", ms, (char *)NULL);
                    else execl(bpath, "ndg_notify", msg, "--style", style, "--ms", ms, (char *)NULL);
                    _exit(127);
                }
                int st = 0;
                if (pid > 0) (void)waitpid(pid, &st, 0);
                if (pid > 0 && WIFEXITED(st) && WEXITSTATUS(st) == 0) {
                    send_resp(cfd, "200 OK", "application/json", "{\"ok\":1}", 8);
                } else {
                    send_resp(cfd, "500 Internal Server Error", "application/json", "{\"ok\":0,\"err\":\"osd dbus failed\"}", 32);
                }
            }
        }
    } else if (strcmp(target, "/api/set") == 0) {
        char k[64] = "", v[32] = "";
        if (q && query_param(q, "k", k, sizeof(k)) && query_param(q, "v", v, sizeof(v)) && handle_set_setting(k, v) == 0) {
            send_resp(cfd, "200 OK", "application/json", "{\"ok\":1}", 8);
        } else {
            send_resp(cfd, "400 Bad Request", "application/json", "{\"ok\":0,\"err\":\"invalid setting\"}", 32);
        }
    } else {
        send_resp(cfd, "404 Not Found", "text/plain", "not found", 9);
    }
}

static int self_test(void) {
    if (!valid_tap_id("diag.scan") || !valid_tap_id("core.settings-apply") || valid_tap_id("../etc/passwd")) {
        fprintf(stderr, "FAIL: valid_tap_id\n");
        return 1;
    }
    char out[64];
    if (!query_param("k=MATERIAL_VOL&v=1", "k", out, sizeof(out)) || strcmp(out, "MATERIAL_VOL") != 0) {
        fprintf(stderr, "FAIL: query_param\n");
        return 1;
    }
    if (strlen(NDG_WEB_INDEX_HTML) < 2000) {
        fprintf(stderr, "FAIL: HTML too short\n");
        return 1;
    }
    printf("ndg_web self-test OK (HTML %zu bytes)\n", strlen(NDG_WEB_INDEX_HTML));
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) return self_test();
    int port = (argc >= 2) ? atoi(argv[1]) : 8080;
    if (port < 1 || port > 65535) port = 8080;

    signal(SIGINT, on_sig);
    signal(SIGTERM, on_sig);
    signal(SIGPIPE, SIG_IGN);

    int lfd = socket(AF_INET, SOCK_STREAM, 0);
    if (lfd < 0) { perror("socket"); return 1; }
    int one = 1;
    setsockopt(lfd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));

    struct sockaddr_in sa;
    memset(&sa, 0, sizeof(sa));
    sa.sin_family = AF_INET;
    sa.sin_addr.s_addr = htonl(INADDR_ANY);
    sa.sin_port = htons((uint16_t)port);
    if (bind(lfd, (struct sockaddr *)&sa, sizeof(sa)) < 0) {
        perror("bind");
        close(lfd);
        return 1;
    }
    if (listen(lfd, 8) < 0) {
        perror("listen");
        close(lfd);
        return 1;
    }

    while (!g_stop) {
        int cfd = accept(lfd, NULL, NULL);
        if (cfd < 0) {
            if (errno == EINTR) continue;
            usleep(50000);
            continue;
        }
        handle_client(cfd);
        close(cfd);
    }
    close(lfd);
    return 0;
}
