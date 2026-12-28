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
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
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
    char *cn = read_file_text("/tmp/.ndg_can.json", 32768);
    char *fs = read_file_text("/tmp/.ndg_fast.json", 8192);
    char *dg = read_file_text("/tmp/.ndg_diag.json", 32768);
    char *lv = read_file_text("/tmp/.ndg_diag_live.json", 8192);
    char setj[4096];
    build_settings_json(setj, sizeof(setj));

    size_t cap = 128000;
    char *out = (char *)malloc(cap);
    if (out) {
        int n = snprintf(out, cap,
            "{\"state\":%s,\"can\":%s,\"fast\":%s,\"diag\":%s,\"live\":%s,\"settings\":%s}",
            looks_json(st) ? st : "null",
            looks_json(cn) ? cn : "null",
            looks_json(fs) ? fs : "null",
            looks_json(dg) ? dg : "null",
            looks_json(lv) ? lv : "null",
            setj);
        if (n > 0) send_resp(fd, "200 OK", "application/json", out, (size_t)n);
        free(out);
    }
    free(st); free(cn); free(fs); free(dg); free(lv);
}

static void handle_client(int cfd) {
    struct timeval tv = { .tv_sec = 2, .tv_usec = 0 };
    setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(cfd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

    char req[2048];
    ssize_t n = read(cfd, req, sizeof(req) - 1);
    if (n <= 0) return;
    req[n] = '\0';

    char method[16] = "", target[512] = "";
    if (sscanf(req, "%15s %511s", method, target) != 2) {
        send_resp(cfd, "400 Bad Request", "text/plain", "bad request", 11);
        return;
    }

    char *q = strchr(target, '?');
    if (q) *q++ = '\0';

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
