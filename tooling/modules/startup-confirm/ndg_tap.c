/* ndg_tap.c — minimal evdev touchscreen tap helper (RAM-only fallback for startup-confirm).
 * Usage: ndg_tap <x_permille> <y_permille>   (0..1000 of touchscreen ABS range, e.g. 430 910)
 * Finds the first /dev/input/eventN advertising EV_ABS + BTN_TOUCH + (ABS_MT_POSITION_X/Y or ABS_X/Y),
 * reads EVIOCGABS min/max, and injects one clean 50 ms tap. Never touches anything else. */
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/time.h>
#include <unistd.h>

#define BITS_PER_LONG (sizeof(unsigned long) * 8)
#define NBITS(x) ((((x) - 1) / BITS_PER_LONG) + 1)
#define TEST_BIT(bit, arr) ((arr[(bit) / BITS_PER_LONG] >> ((bit) % BITS_PER_LONG)) & 1UL)

static void emit(int fd, uint16_t type, uint16_t code, int32_t value) {
    struct input_event ev;
    memset(&ev, 0, sizeof(ev));
    gettimeofday(&ev.time, NULL);
    ev.type = type;
    ev.code = code;
    ev.value = value;
    (void)write(fd, &ev, sizeof(ev));
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: %s <x_permille> <y_permille>\n", argv[0]);
        return 2;
    }
    int xpm = atoi(argv[1]);
    int ypm = atoi(argv[2]);
    if (xpm < 0 || xpm > 1000 || ypm < 0 || ypm > 1000) {
        fprintf(stderr, "coords out of range (0..1000)\n");
        return 2;
    }

    for (int i = 0; i < 32; i++) {
        char path[64];
        snprintf(path, sizeof(path), "/dev/input/event%d", i);
        int fd = open(path, O_RDWR);
        if (fd < 0) continue;

        unsigned long evbits[NBITS(EV_MAX)] = {0};
        unsigned long keybits[NBITS(KEY_MAX)] = {0};
        unsigned long absbits[NBITS(ABS_MAX)] = {0};
        if (ioctl(fd, EVIOCGBIT(0, sizeof(evbits)), evbits) < 0 ||
            !TEST_BIT(EV_ABS, evbits) || !TEST_BIT(EV_KEY, evbits)) {
            close(fd);
            continue;
        }
        if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keybits)), keybits) < 0 ||
            !TEST_BIT(BTN_TOUCH, keybits)) {
            close(fd);
            continue;
        }
        if (ioctl(fd, EVIOCGBIT(EV_ABS, sizeof(absbits)), absbits) < 0) {
            close(fd);
            continue;
        }

        int has_mt = TEST_BIT(ABS_MT_POSITION_X, absbits) && TEST_BIT(ABS_MT_POSITION_Y, absbits);
        int has_st = TEST_BIT(ABS_X, absbits) && TEST_BIT(ABS_Y, absbits);
        if (!has_mt && !has_st) {
            close(fd);
            continue;
        }

        struct input_absinfo ax, ay;
        memset(&ax, 0, sizeof(ax));
        memset(&ay, 0, sizeof(ay));
        int rx = ioctl(fd, EVIOCGABS(has_mt ? ABS_MT_POSITION_X : ABS_X), &ax);
        int ry = ioctl(fd, EVIOCGABS(has_mt ? ABS_MT_POSITION_Y : ABS_Y), &ay);
        if (rx < 0 || ry < 0 || ax.maximum <= ax.minimum || ay.maximum <= ay.minimum) {
            close(fd);
            continue;
        }

        int32_t tx = ax.minimum + (int32_t)(((int64_t)(ax.maximum - ax.minimum) * xpm) / 1000);
        int32_t ty = ay.minimum + (int32_t)(((int64_t)(ay.maximum - ay.minimum) * ypm) / 1000);

        char name[128] = "unknown";
        (void)ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name);

        /* Touch down */
        if (has_mt) {
            emit(fd, EV_ABS, ABS_MT_SLOT, 0);
            emit(fd, EV_ABS, ABS_MT_TRACKING_ID, 1);
            emit(fd, EV_ABS, ABS_MT_POSITION_X, tx);
            emit(fd, EV_ABS, ABS_MT_POSITION_Y, ty);
        }
        if (has_st) {
            emit(fd, EV_ABS, ABS_X, tx);
            emit(fd, EV_ABS, ABS_Y, ty);
        }
        emit(fd, EV_KEY, BTN_TOUCH, 1);
        emit(fd, EV_SYN, SYN_REPORT, 0);

        usleep(50000);

        /* Touch up */
        if (has_mt) {
            emit(fd, EV_ABS, ABS_MT_SLOT, 0);
            emit(fd, EV_ABS, ABS_MT_TRACKING_ID, -1);
        }
        emit(fd, EV_KEY, BTN_TOUCH, 0);
        emit(fd, EV_SYN, SYN_REPORT, 0);

        close(fd);
        printf("tapped %s (%s) at (%d,%d) [%d..%d, %d..%d]\n",
               path, name, tx, ty, ax.minimum, ax.maximum, ay.minimum, ay.maximum);
        return 0;
    }

    fprintf(stderr, "no touchscreen evdev found\n");
    return 1;
}
