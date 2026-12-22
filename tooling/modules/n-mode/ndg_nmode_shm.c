/* ndg_nmode_shm - RAM-only MICOM_STATUS_MESSAGE HighPerformanceCar flag helper for Gen5W S5W_L (260128/260319).
 *
 * Verified in AppHomeScreen (0x79b7a0 loadBootInfoFromAppLauncher, 0x704ce0 setNModeVariantFlg, 0x7036d6 checkItem)
 * and AppOSDManager (0x49a5a): both attach QSharedMemory("MICOM_STATUS_MESSAGE") (35 bytes = 0x23) and read bit 3
 * (0x08) of byte 0x21 as HighPerformanceCar -> enables AppNModeModel + N Mode menu/widget items in RAM.
 *
 * Modes:
 *   ndg_nmode_shm status   read-only attach; writes /tmp/.ndg_nmode.json and prints summary
 *   ndg_nmode_shm unlock   saves original byte 0x21 in /tmp/.ndg_nmode_orig, sets bit 3 (0x08), updates json
 *   ndg_nmode_shm restore  restores original byte 0x21 from /tmp/.ndg_nmode_orig (or clears bit 3), updates json
 *
 * Touches ONLY the 35-byte SysV shared-memory segment in RAM and /tmp/.ndg_nmode*; /app and /rw_data untouched.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <dirent.h>
#include <errno.h>
#include <sys/ipc.h>
#include <sys/shm.h>

#define SHM_LEN    0x23
#define HP_OFF     0x21
#define HP_BIT     0x08
#define ORIG_PATH  "/tmp/.ndg_nmode_orig"
#define JSON_PATH  "/tmp/.ndg_nmode.json"

static int check_seg(int id, struct shmid_ds *ds_out) {
    struct shmid_ds ds;
    if (id < 0) return 0;
    if (shmctl(id, IPC_STAT, &ds) < 0) return 0;
    if (ds.shm_segsz != SHM_LEN) return 0;
    const unsigned char *p = (const unsigned char *)shmat(id, NULL, SHM_RDONLY);
    if (p == (const unsigned char *)-1) return 0;
    /* MICOM_STATUS_MESSAGE starts with length/header bytes (00 00 08 <cartype> in 260128) */
    int ok = (p[2] == 0x08 || p[3] != 0x00);
    shmdt(p);
    if (ok && ds_out) *ds_out = ds;
    return ok;
}

static int find_micom_shm(const char **how) {
    /* 1. Exact Qt5 QSharedMemory backing file in /tmp: ftok(path, 'Q') */
    DIR *d = opendir("/tmp");
    if (d) {
        struct dirent *e;
        while ((e = readdir(d)) != NULL) {
            if (strncmp(e->d_name, "qipc_sharedmemory_MICOM_STATUS_MESSAGE", 38) == 0) {
                char path[320];
                snprintf(path, sizeof path, "/tmp/%s", e->d_name);
                key_t k = ftok(path, 'Q');
                if (k != (key_t)-1) {
                    int id = shmget(k, 0, 0);
                    if (check_seg(id, NULL)) {
                        closedir(d);
                        *how = "qipc_ftok";
                        return id;
                    }
                }
            }
        }
        closedir(d);
    }
    /* 2. Fallback: scan /proc/sysvipc/shm for a 35-byte (0x23) root segment */
    FILE *f = fopen("/proc/sysvipc/shm", "r");
    if (f) {
        char line[256];
        if (fgets(line, sizeof line, f)) { /* header */
            while (fgets(line, sizeof line, f)) {
                long key = 0; int shmid = -1, perms = 0; unsigned long size = 0;
                int cpid = 0, lpid = 0, nattch = 0, uid = -1;
                if (sscanf(line, " %ld %d %o %lu %d %d %d %d",
                           &key, &shmid, &perms, &size, &cpid, &lpid, &nattch, &uid) >= 8) {
                    if (size == SHM_LEN && uid == 0 && check_seg(shmid, NULL)) {
                        fclose(f);
                        *how = "proc_sysvipc";
                        return shmid;
                    }
                }
            }
        }
        fclose(f);
    }
    *how = "not_found";
    return -1;
}

static void write_json(int found, int id, const char *how, int car, int b21, int orig) {
    char tmp[128];
    snprintf(tmp, sizeof tmp, "%s.tmp", JSON_PATH);
    FILE *o = fopen(tmp, "w");
    if (!o) return;
    int unl = found && ((b21 & HP_BIT) != 0);
    fprintf(o, "{\"found\":%d,\"shmid\":%d,\"how\":\"%s\",\"car_byte\":%d,\"byte21\":%d,\"unlocked\":%d,\"orig\":%d}\n",
            found, id, how, car, b21, unl, orig);
    fclose(o);
    rename(tmp, JSON_PATH);
}

static int read_orig(int *out) {
    FILE *f = fopen(ORIG_PATH, "r");
    if (!f) return 0;
    int v = -1;
    int ok = (fscanf(f, "%d", &v) == 1 && v >= 0 && v <= 255);
    fclose(f);
    if (ok) *out = v;
    return ok;
}

int main(int argc, char **argv) {
    const char *cmd = (argc > 1) ? argv[1] : "status";
    int wr = (!strcmp(cmd, "unlock") || !strcmp(cmd, "restore"));
    if (!wr && strcmp(cmd, "status") != 0) {
        fprintf(stderr, "usage: ndg_nmode_shm [status|unlock|restore]\n");
        return 2;
    }
    const char *how = "not_found";
    int id = find_micom_shm(&how);
    int orig = -1;
    read_orig(&orig);
    if (id < 0) {
        write_json(0, -1, how, -1, -1, orig);
        printf("nmode-shm: MICOM_STATUS_MESSAGE (35 B) not found (%s)\n", how);
        return wr ? 3 : 0;
    }
    unsigned char *p = (unsigned char *)shmat(id, NULL, wr ? 0 : SHM_RDONLY);
    if (p == (unsigned char *)-1) {
        write_json(0, id, "shmat_failed", -1, -1, orig);
        printf("nmode-shm: shmat(%d) failed: %s\n", id, strerror(errno));
        return 4;
    }
    int car = p[3];
    int before = p[HP_OFF];
    int after = before;
    if (!strcmp(cmd, "unlock")) {
        if (orig < 0) {
            orig = before;
            FILE *f = fopen(ORIG_PATH, "w");
            if (f) { fprintf(f, "%d\n", orig); fclose(f); }
        }
        after = before | HP_BIT;
        p[HP_OFF] = (unsigned char)after;
    } else if (!strcmp(cmd, "restore")) {
        after = (orig >= 0) ? orig : (before & ~HP_BIT);
        p[HP_OFF] = (unsigned char)after;
        remove(ORIG_PATH);
        orig = -1;
    }
    shmdt(p);
    write_json(1, id, how, car, after, orig);
    printf("nmode-shm: %s shmid=%d (%s) car=0x%02x byte[0x21]: 0x%02x -> 0x%02x (HighPerformanceCar=%d)\n",
           cmd, id, how, car, before, after, (after & HP_BIT) ? 1 : 0);
    return 0;
}
