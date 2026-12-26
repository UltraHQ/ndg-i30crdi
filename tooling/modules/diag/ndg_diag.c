/*
 * ndg_diag — Minimal ISO-TP / UDS (ISO 14229) & OBD-II (SAE J1979) DTC scanner & clearer for Gen5W can1.
 *
 * Usage:
 *   ndg_diag scan  [can1] [out.json]
 *   ndg_diag clear [can1] [out.json] [all|0x7E0]
 *   ndg_diag --self-test
 *
 * ECU address list verified against Hyundai/Kia Gen5W TmsVcrmApp (260128).
 */
#define _GNU_SOURCE
#include <errno.h>
#include <linux/can.h>
#include <linux/can/raw.h>
#include <net/if.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

typedef struct {
    uint32_t tx_id;
    uint32_t rx_id;
    const char *name;
    const char *short_name;
    int try_obd;
} EcuDef;

static const EcuDef ECUS[] = {
    { 0x7E0, 0x7E8, "Motor (ECM)",            "Motor",   1 },
    { 0x7E1, 0x7E9, "Getriebe (7-DCT)",       "TCU",     1 },
    { 0x7D1, 0x7D9, "ABS / ESP",              "ABS/ESP", 0 },
    { 0x7D4, 0x7DC, "Lenkung (MDPS)",         "MDPS",    0 },
    { 0x7C6, 0x7CE, "Tacho (Cluster)",        "CLU",     0 },
    { 0x7D0, 0x7D8, "Airbag (ACU)",           "Airbag",  0 },
    { 0x7C4, 0x7CC, "Klima (DATC)",           "Klima",   0 },
    { 0x770, 0x778, "Karosserie (BCM)",       "BCM",     0 },
    { 0x7A0, 0x7A8, "Smart Key / TPMS (IBU)", "IBU",     0 },
    { 0x7D3, 0x7DB, "EPB / ADAS",             "EPB",     0 },
};
#define NUM_ECUS ((int)(sizeof(ECUS) / sizeof(ECUS[0])))

typedef struct {
    const char *code;
    const char *desc;
} DtcDesc;

static const DtcDesc DTC_DB[] = {
    /* DPF & Exhaust (1.6 CRDi) */
    { "P2002", "DPF Wirkungsgrad unter Grenzwert" },
    { "P2003", "DPF Wirkungsgrad unter Grenzwert (Bank 2)" },
    { "P2452", "DPF Differenzdrucksensor Stromkreis" },
    { "P2453", "DPF Differenzdrucksensor Bereich/Leistung" },
    { "P2454", "DPF Differenzdrucksensor Signal zu niedrig" },
    { "P2455", "DPF Differenzdrucksensor Signal zu hoch" },
    { "P2458", "DPF Regenerationsdauer ueberschritten" },
    { "P2459", "DPF Regenerationshaeufigkeit zu hoch" },
    { "P2463", "DPF Russbeladung kritisch voll" },
    { "P0544", "Abgastemperatursensor 1 Stromkreis" },
    { "P0546", "Abgastemperatursensor 1 Signal zu hoch" },
    { "P2032", "Abgastemperatursensor 2 Signal zu niedrig" },
    { "P2033", "Abgastemperatursensor 2 Signal zu hoch" },
    { "P20EE", "SCR NOx-Katalysator Wirkungsgrad zu niedrig" },
    { "P204F", "SCR AdBlue-System Leistung" },
    { "P2200", "NOx-Sensor Stromkreis (Bank 1)" },
    { "P2201", "NOx-Sensor Bereich/Leistung" },
    /* EGR */
    { "P0401", "AGR-Durchfluss zu gering" },
    { "P0402", "AGR-Durchfluss zu hoch" },
    { "P0404", "AGR-Ventil Regelbereich/Leistung" },
    { "P0405", "AGR-Positionssensor Signal zu niedrig" },
    { "P0406", "AGR-Positionssensor Signal zu hoch" },
    /* Turbo / Boost / Air */
    { "P0299", "Turbolader Ladedruck zu niedrig (Unterdruck)" },
    { "P0234", "Turbolader Ladedruck zu hoch (Ueberdruck)" },
    { "P0045", "VGT-Turbolader Ladedrucksteller Stromkreis" },
    { "P0046", "VGT-Turbolader Ladedrucksteller Bereich" },
    { "P0101", "Luftmassenmesser (MAF) Bereich/Leistung" },
    { "P0102", "Luftmassenmesser (MAF) Signal zu niedrig" },
    { "P0106", "Ladedrucksensor (MAP) Bereich/Leistung" },
    { "P0113", "Ansaugluft-Temperatursensor Signal zu hoch" },
    /* Common-Rail & Injectors */
    { "P0087", "Common-Rail Kraftstoffdruck zu niedrig" },
    { "P0088", "Common-Rail Kraftstoffdruck zu hoch" },
    { "P0089", "Kraftstoffdruckregler Leistung" },
    { "P0191", "Raildrucksensor Bereich/Leistung" },
    { "P0192", "Raildrucksensor Signal zu niedrig" },
    { "P0193", "Raildrucksensor Signal zu hoch" },
    { "P0201", "Injektor Zylinder 1 Stromkreis" },
    { "P0202", "Injektor Zylinder 2 Stromkreis" },
    { "P0203", "Injektor Zylinder 3 Stromkreis" },
    { "P0204", "Injektor Zylinder 4 Stromkreis" },
    { "P0183", "Kraftstofftemperatursensor Signal zu hoch" },
    /* Glow plugs & Engine Sensors */
    { "P0670", "Gluehkerzen-Steuergeraet Stromkreis" },
    { "P0671", "Gluehkerze Zylinder 1 Stromkreis" },
    { "P0672", "Gluehkerze Zylinder 2 Stromkreis" },
    { "P0673", "Gluehkerze Zylinder 3 Stromkreis" },
    { "P0674", "Gluehkerze Zylinder 4 Stromkreis" },
    { "P0118", "Kuehlmitteltemperatursensor Signal zu hoch" },
    { "P0128", "Kuehlmittelthermostat unter Solltemperatur" },
    { "P0335", "Kurbelwellensensor Stromkreis" },
    { "P0340", "Nockenwellensensor Stromkreis" },
    /* 7-DCT / Gearbox */
    { "P0700", "Getriebesteuergeraet (TCU) Fehleranforderung" },
    { "P0730", "Getriebe Uebersetzungsverhaeltnis falsch" },
    { "P0805", "Kupplungspositionssensor Stromkreis" },
    { "P1744", "DCT Kupplungsschlupf / Uebertemperatur" },
    { "P1805", "Bremspedalschalter Signal ungueltig" },
    /* Battery / 12V / Charging */
    { "P0560", "Bordnetzspannung Stoerung" },
    { "P0562", "Bordnetzspannung zu niedrig" },
    { "P0563", "Bordnetzspannung zu hoch" },
    { "P0620", "Lichtmaschine / Generator Steuerung" },
    /* Chassis / ABS / Steering / Network */
    { "C1200", "Raddrehzahlsensor VL Stromkreis" },
    { "C1203", "Raddrehzahlsensor VR Stromkreis" },
    { "C1206", "Raddrehzahlsensor HL Stromkreis" },
    { "C1209", "Raddrehzahlsensor HR Stromkreis" },
    { "C1260", "Lenkwinkelsensor Signal/Kalibrierung" },
    { "C1611", "CAN-Timeout Motorsteuergeraet (ECM)" },
    { "C1612", "CAN-Timeout Getriebesteuergeraet (TCU)" },
    { "U0100", "CAN-Kommunikation zum Motor (ECM) verloren" },
    { "U0101", "CAN-Kommunikation zum Getriebe (TCU) verloren" },
    { "U0121", "CAN-Kommunikation zum ABS/ESP verloren" },
    { "U0140", "CAN-Kommunikation zum BCM verloren" },
    { "U0155", "CAN-Kommunikation zum Tacho verloren" },
    { "B1620", "Airbag-Steuergeraet interner Fehler" },
    { NULL, NULL }
};

static const char *lookup_desc(const char *code5) {
    for (int i = 0; DTC_DB[i].code; i++) {
        if (strcmp(DTC_DB[i].code, code5) == 0) return DTC_DB[i].desc;
    }
    switch (code5[0]) {
        case 'P': return "Antrieb / Motor-Fehlercode";
        case 'C': return "Fahrwerk / ABS / Lenkung";
        case 'B': return "Karosserie / Komfort / Airbag";
        case 'U': return "CAN-Bus / Kommunikation";
        default:  return "Unbekannter Fehlercode";
    }
}

typedef struct {
    char code[16];     /* e.g. P2002-00 or P2002 */
    char base[8];      /* e.g. P2002 */
    uint8_t status;    /* UDS status mask (or 0x08 for OBD-II Mode 03) */
    int ecu_idx;
} DtcItem;

#define MAX_DTCS 128

static void decode_dtc_bytes(uint8_t b0, uint8_t b1, int has_ftb, uint8_t ftb, char *out, char *base5) {
    static const char pfx[4] = { 'P', 'C', 'B', 'U' };
    char c = pfx[(b0 >> 6) & 0x03];
    unsigned d1 = (b0 >> 4) & 0x03;
    unsigned d2 = b0 & 0x0F;
    unsigned d3 = (b1 >> 4) & 0x0F;
    unsigned d4 = b1 & 0x0F;
    snprintf(base5, 8, "%c%u%X%X%X", c, d1, d2, d3, d4);
    if (has_ftb && ftb != 0x00) {
        snprintf(out, 16, "%s-%02X", base5, ftb);
    } else {
        snprintf(out, 16, "%s", base5);
    }
}

static int64_t now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static int can_open(const char *ifname) {
    int s = socket(PF_CAN, SOCK_RAW, CAN_RAW);
    if (s < 0) return -1;
    struct ifreq ifr;
    memset(&ifr, 0, sizeof(ifr));
    snprintf(ifr.ifr_name, IFNAMSIZ, "%s", ifname);
    if (ioctl(s, SIOCGIFINDEX, &ifr) < 0) {
        close(s);
        return -1;
    }
    struct sockaddr_can addr;
    memset(&addr, 0, sizeof(addr));
    addr.can_family = AF_CAN;
    addr.can_ifindex = ifr.ifr_ifindex;
    if (bind(s, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(s);
        return -1;
    }
    return s;
}

static int can_set_rx_filter(int s, uint32_t rx_id) {
    struct can_filter f;
    f.can_id = rx_id;
    f.can_mask = CAN_SFF_MASK;
    return setsockopt(s, SOL_CAN_RAW, CAN_RAW_FILTER, &f, sizeof(f));
}

static void can_drain(int s) {
    struct pollfd pfd = { .fd = s, .events = POLLIN };
    struct can_frame cf;
    while (poll(&pfd, 1, 0) > 0) {
        if (read(s, &cf, sizeof(cf)) <= 0) break;
    }
}

static int can_send_sf(int s, uint32_t tx_id, const uint8_t *req, int len) {
    if (len < 1 || len > 7) return -1;
    struct can_frame cf;
    memset(&cf, 0, sizeof(cf));
    cf.can_id = tx_id;
    cf.can_dlc = 8;
    cf.data[0] = (uint8_t)len;
    memcpy(&cf.data[1], req, (size_t)len);
    return (write(s, &cf, sizeof(cf)) == (ssize_t)sizeof(cf)) ? 0 : -1;
}

static int can_send_fc(int s, uint32_t tx_id) {
    struct can_frame cf;
    memset(&cf, 0, sizeof(cf));
    cf.can_id = tx_id;
    cf.can_dlc = 8;
    cf.data[0] = 0x30; /* ContinueToSend */
    cf.data[1] = 0x00; /* BlockSize = unlimited */
    cf.data[2] = 0x00; /* STmin = 0 ms */
    return (write(s, &cf, sizeof(cf)) == (ssize_t)sizeof(cf)) ? 0 : -1;
}

/*
 * Send single-frame ISO-TP request and receive full single- or multi-frame response.
 * Returns payload length >= 1 on success, 0 on timeout, -1 on error.
 */
static int isotp_txrx(int s, uint32_t tx_id, uint32_t rx_id,
                      const uint8_t *req, int req_len,
                      uint8_t *resp, int resp_cap, int timeout_ms) {
    if (can_set_rx_filter(s, rx_id) < 0) return -1;
    can_drain(s);
    if (can_send_sf(s, tx_id, req, req_len) < 0) return -1;

    int total_len = -1;
    int got = 0;
    uint8_t expect_sn = 1;
    int64_t deadline = now_ms() + timeout_ms;

    while (1) {
        int64_t rem = deadline - now_ms();
        if (rem <= 0) return got > 0 ? -1 : 0;

        struct pollfd pfd = { .fd = s, .events = POLLIN };
        int pr = poll(&pfd, 1, (int)rem);
        if (pr <= 0) return got > 0 ? -1 : 0;

        struct can_frame cf;
        ssize_t n = read(s, &cf, sizeof(cf));
        if (n != (ssize_t)sizeof(cf)) continue;
        if ((cf.can_id & CAN_SFF_MASK) != rx_id || cf.can_dlc < 2) continue;

        uint8_t pci = cf.data[0] & 0xF0;
        if (total_len < 0) {
            if (pci == 0x00) {
                /* Single Frame */
                int sf_len = cf.data[0] & 0x0F;
                if (sf_len < 1 || sf_len > 7 || sf_len > cf.can_dlc - 1) continue;
                /* Handle UDS 0x7F <sid> 0x78 ResponsePending */
                if (sf_len >= 3 && cf.data[1] == 0x7F && cf.data[2] == req[0] && cf.data[3] == 0x78) {
                    deadline = now_ms() + 1500;
                    continue;
                }
                int cp = sf_len < resp_cap ? sf_len : resp_cap;
                memcpy(resp, &cf.data[1], (size_t)cp);
                return cp;
            } else if (pci == 0x10) {
                /* First Frame */
                total_len = ((cf.data[0] & 0x0F) << 8) | cf.data[1];
                if (total_len < 8) continue;
                if (total_len > resp_cap) total_len = resp_cap;
                int avail = cf.can_dlc - 2;
                if (avail > 6) avail = 6;
                int cp = avail < total_len ? avail : total_len;
                memcpy(resp, &cf.data[2], (size_t)cp);
                got = cp;
                expect_sn = 1;
                if (can_send_fc(s, tx_id) < 0) return -1;
                deadline = now_ms() + 500;
            }
        } else {
            if (pci == 0x20) {
                /* Consecutive Frame */
                uint8_t sn = cf.data[0] & 0x0F;
                if (sn != (expect_sn & 0x0F)) continue;
                expect_sn = (uint8_t)((expect_sn + 1) & 0x0F);
                int avail = cf.can_dlc - 1;
                if (avail > 7) avail = 7;
                int need = total_len - got;
                int cp = avail < need ? avail : need;
                memcpy(resp + got, &cf.data[1], (size_t)cp);
                got += cp;
                if (got >= total_len) return got;
                deadline = now_ms() + 400;
            }
        }
    }
}

static int parse_uds_1902(const uint8_t *resp, int len, int ecu_idx, DtcItem *out, int count, int max_out) {
    /* Response: 0x59 0x02 <availStatusMask> [b0 b1 b2 status]... */
    if (len < 3 || resp[0] != 0x59 || resp[1] != 0x02) return count;
    for (int i = 3; i + 3 < len && count < max_out; i += 4) {
        uint8_t b0 = resp[i], b1 = resp[i + 1], b2 = resp[i + 2], st = resp[i + 3];
        if (b0 == 0 && b1 == 0 && b2 == 0) continue;
        DtcItem *d = &out[count++];
        decode_dtc_bytes(b0, b1, 1, b2, d->code, d->base);
        d->status = st;
        d->ecu_idx = ecu_idx;
    }
    return count;
}

static int parse_obd_03(const uint8_t *resp, int len, int ecu_idx, DtcItem *out, int count, int max_out) {
    /* Response: 0x43 <numDtcs> [b0 b1]... (or 0x43 [b0 b1]...) */
    if (len < 2 || resp[0] != 0x43) return count;
    int start = (len >= 2 && (len - 2) == resp[1] * 2) ? 2 : 1;
    for (int i = start; i + 1 < len && count < max_out; i += 2) {
        uint8_t b0 = resp[i], b1 = resp[i + 1];
        if (b0 == 0 && b1 == 0) continue;
        DtcItem *d = &out[count++];
        decode_dtc_bytes(b0, b1, 0, 0, d->code, d->base);
        d->status = 0x08; /* confirmed */
        d->ecu_idx = ecu_idx;
    }
    return count;
}

static void json_str(FILE *f, const char *s) {
    fputc('"', f);
    for (; *s; s++) {
        if (*s == '"' || *s == '\\') { fputc('\\', f); fputc(*s, f); }
        else if ((unsigned char)*s >= 0x20) fputc(*s, f);
    }
    fputc('"', f);
}

static int write_result_json(const char *path, const char *ifname, const char *action,
                             const char *err_msg, const int ecu_ok[NUM_ECUS],
                             const int ecu_cnt[NUM_ECUS], const DtcItem *dtcs, int ndtcs) {
    char tmp[256];
    snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    FILE *f = fopen(tmp, "w");
    if (!f) return -1;

    int online = 0;
    for (int i = 0; i < NUM_ECUS; i++) if (ecu_ok[i]) online++;

    time_t t = time(NULL);
    struct tm tmv;
    localtime_r(&t, &tmv);
    char ts[32];
    strftime(ts, sizeof(ts), "%H:%M:%S", &tmv);

    fprintf(f, "{\"ok\":%d,\"action\":", err_msg ? 0 : 1);
    json_str(f, action);
    fprintf(f, ",\"iface\":");
    json_str(f, ifname);
    fprintf(f, ",\"time\":");
    json_str(f, ts);
    fprintf(f, ",\"online\":%d,\"total_ecus\":%d,\"dtc_count\":%d", online, NUM_ECUS, ndtcs);
    if (err_msg) {
        fprintf(f, ",\"error\":");
        json_str(f, err_msg);
    }
    fprintf(f, ",\"ecus\":[");
    for (int i = 0; i < NUM_ECUS; i++) {
        if (i) fputc(',', f);
        fprintf(f, "{\"tx\":\"0x%03X\",\"name\":", ECUS[i].tx_id);
        json_str(f, ECUS[i].name);
        fprintf(f, ",\"short\":");
        json_str(f, ECUS[i].short_name);
        fprintf(f, ",\"ok\":%d,\"dtcs\":%d}", ecu_ok[i], ecu_cnt[i]);
    }
    fprintf(f, "],\"dtcs\":[");
    for (int i = 0; i < ndtcs; i++) {
        if (i) fputc(',', f);
        const DtcItem *d = &dtcs[i];
        fprintf(f, "{\"code\":");
        json_str(f, d->code);
        fprintf(f, ",\"ecu\":");
        json_str(f, ECUS[d->ecu_idx].short_name);
        fprintf(f, ",\"ecu_full\":");
        json_str(f, ECUS[d->ecu_idx].name);
        fprintf(f, ",\"tx\":\"0x%03X\",\"status\":%u,\"active\":%d,\"pending\":%d,\"confirmed\":%d,\"mil\":%d,\"desc\":",
                ECUS[d->ecu_idx].tx_id, (unsigned)d->status,
                (d->status & 0x01) ? 1 : 0,
                (d->status & 0x04) ? 1 : 0,
                (d->status & 0x08) ? 1 : 0,
                (d->status & 0x80) ? 1 : 0);
        json_str(f, lookup_desc(d->base));
        fputc('}', f);
    }
    fprintf(f, "]}\n");
    fclose(f);
    return rename(tmp, path);
}

static int do_scan(int s, int ecu_ok[NUM_ECUS], int ecu_cnt[NUM_ECUS], DtcItem *dtcs, int max_dtcs) {
    int ndtcs = 0;
    uint8_t resp[512];
    for (int i = 0; i < NUM_ECUS; i++) {
        ecu_ok[i] = 0;
        ecu_cnt[i] = 0;
        int before = ndtcs;
        const uint8_t req_all[3] = { 0x19, 0x02, 0xFF };
        int n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_all, 3, resp, sizeof(resp), 260);
        if (n >= 3 && resp[0] == 0x59 && resp[1] == 0x02) {
            ecu_ok[i] = 1;
            ndtcs = parse_uds_1902(resp, n, i, dtcs, ndtcs, max_dtcs);
        } else {
            /* Fallback 1: UDS mask 0x09 (active + confirmed) */
            const uint8_t req_09[3] = { 0x19, 0x02, 0x09 };
            n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_09, 3, resp, sizeof(resp), 220);
            if (n >= 3 && resp[0] == 0x59 && resp[1] == 0x02) {
                ecu_ok[i] = 1;
                ndtcs = parse_uds_1902(resp, n, i, dtcs, ndtcs, max_dtcs);
            } else if (ECUS[i].try_obd) {
                /* Fallback 2: OBD-II Mode 03 (stored DTCs) */
                const uint8_t req_03[1] = { 0x03 };
                n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_03, 1, resp, sizeof(resp), 220);
                if (n >= 2 && resp[0] == 0x43) {
                    ecu_ok[i] = 1;
                    ndtcs = parse_obd_03(resp, n, i, dtcs, ndtcs, max_dtcs);
                }
            }
        }
        ecu_cnt[i] = ndtcs - before;
        usleep(15000);
    }
    return ndtcs;
}

static void do_clear(int s, uint32_t target_tx) {
    uint8_t resp[64];
    for (int i = 0; i < NUM_ECUS; i++) {
        if (target_tx != 0 && ECUS[i].tx_id != target_tx) continue;
        const uint8_t req_14[4] = { 0x14, 0xFF, 0xFF, 0xFF };
        int n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_14, 4, resp, sizeof(resp), 400);
        if (!(n >= 1 && resp[0] == 0x54) && ECUS[i].try_obd) {
            const uint8_t req_04[1] = { 0x04 };
            isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_04, 1, resp, sizeof(resp), 400);
        }
        usleep(30000);
    }
    usleep(250000);
}

static int self_test(void) {
    /* Test UDS 0x59 0x02 parsing: P2002-00 (0x20 0x02 0x00, st 0x89), C1200-04 (0x52 0x00 0x04, st 0x08), U0100-00 (0xC1 0x00 0x00, st 0x04) */
    uint8_t uds_pkt[] = {
        0x59, 0x02, 0xFF,
        0x20, 0x02, 0x00, 0x89,
        0x52, 0x00, 0x04, 0x08,
        0xC1, 0x00, 0x00, 0x04
    };
    DtcItem items[8];
    int n = parse_uds_1902(uds_pkt, (int)sizeof(uds_pkt), 0, items, 0, 8);
    if (n != 3) { fprintf(stderr, "FAIL: expected 3 UDS DTCs, got %d\n", n); return 1; }
    if (strcmp(items[0].code, "P2002") != 0 || !(items[0].status & 0x80)) { fprintf(stderr, "FAIL: item0=%s\n", items[0].code); return 1; }
    if (strcmp(items[1].code, "C1200-04") != 0 || strcmp(items[1].base, "C1200") != 0) { fprintf(stderr, "FAIL: item1=%s\n", items[1].code); return 1; }
    if (strcmp(items[2].code, "U0100") != 0) { fprintf(stderr, "FAIL: item2=%s\n", items[2].code); return 1; }

    /* Test OBD-II Mode 03 parsing: P0401 (0x04 0x01) */
    uint8_t obd_pkt[] = { 0x43, 0x01, 0x04, 0x01 };
    n = parse_obd_03(obd_pkt, (int)sizeof(obd_pkt), 0, items, n, 8);
    if (n != 4 || strcmp(items[3].code, "P0401") != 0) { fprintf(stderr, "FAIL: obd item3=%s\n", items[3].code); return 1; }

    int ok[NUM_ECUS] = { 1, 1, 1, 0, 0, 0, 0, 0, 0, 0 };
    int cnt[NUM_ECUS] = { 4, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    if (write_result_json("/tmp/.ndg_diag_selftest.json", "can1", "self-test", NULL, ok, cnt, items, n) != 0) {
        fprintf(stderr, "FAIL: write_result_json\n");
        return 1;
    }
    unlink("/tmp/.ndg_diag_selftest.json");
    printf("ndg_diag self-test OK (4 DTCs decoded: %s, %s, %s, %s)\n",
           items[0].code, items[1].code, items[2].code, items[3].code);
    return 0;
}

int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) {
        return self_test();
    }
    if (argc < 2 || (strcmp(argv[1], "scan") != 0 && strcmp(argv[1], "clear") != 0)) {
        fprintf(stderr, "usage: %s scan|clear [can1] [out.json] [all|0x7E0]\n", argv[0]);
        return 2;
    }
    const char *mode = argv[1];
    const char *ifname = (argc >= 3 && argv[2][0]) ? argv[2] : "can1";
    const char *out_path = (argc >= 4 && argv[3][0]) ? argv[3] : "/tmp/.ndg_diag.json";
    uint32_t target_tx = 0;
    if (argc >= 5 && strcmp(argv[4], "all") != 0) {
        target_tx = (uint32_t)strtoul(argv[4], NULL, 0);
    }

    int ecu_ok[NUM_ECUS];
    int ecu_cnt[NUM_ECUS];
    memset(ecu_ok, 0, sizeof(ecu_ok));
    memset(ecu_cnt, 0, sizeof(ecu_cnt));
    DtcItem dtcs[MAX_DTCS];

    int s = can_open(ifname);
    if (s < 0) {
        char msg[128];
        snprintf(msg, sizeof(msg), "%s nicht verfuegbar (%s)", ifname, strerror(errno));
        write_result_json(out_path, ifname, mode, msg, ecu_ok, ecu_cnt, dtcs, 0);
        fprintf(stderr, "ndg_diag: %s\n", msg);
        return 1;
    }

    if (strcmp(mode, "clear") == 0) {
        do_clear(s, target_tx);
    }
    int ndtcs = do_scan(s, ecu_ok, ecu_cnt, dtcs, MAX_DTCS);
    close(s);

    write_result_json(out_path, ifname, mode, NULL, ecu_ok, ecu_cnt, dtcs, ndtcs);
    printf("ndg_diag %s on %s: %d DTC(s)\n", mode, ifname, ndtcs);
    return 0;
}
