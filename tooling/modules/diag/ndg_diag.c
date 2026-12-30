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
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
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
    /* ===== 1.6 CRDi / Smartstream D: Fuel, Common-Rail & Injectors ===== */
    { "P0087", "Common-Rail Kraftstoffdruck zu niedrig" },
    { "P0088", "Common-Rail Kraftstoffdruck zu hoch" },
    { "P0089", "Kraftstoffdruckregler 1 Leistung" },
    { "P0090", "Kraftstoffdruckregler 1 Steuerkreis" },
    { "P0091", "Kraftstoffdruckregler 1 Kurzschluss gegen Masse" },
    { "P0092", "Kraftstoffdruckregler 1 Kurzschluss gegen Plus" },
    { "P0093", "Kraftstoffsystem grosses Leck erkannt" },
    { "P0094", "Kraftstoffsystem kleines Leck erkannt" },
    { "P0180", "Kraftstofftemperatursensor A Stromkreis" },
    { "P0181", "Kraftstofftemperatursensor A Bereich/Leistung" },
    { "P0182", "Kraftstofftemperatursensor A Signal zu niedrig" },
    { "P0183", "Kraftstofftemperatursensor A Signal zu hoch" },
    { "P0190", "Raildrucksensor Stromkreis" },
    { "P0191", "Raildrucksensor Bereich/Leistung" },
    { "P0192", "Raildrucksensor Signal zu niedrig" },
    { "P0193", "Raildrucksensor Signal zu hoch" },
    { "P0194", "Raildrucksensor Signal sporadisch" },
    { "P0201", "Injektor Zylinder 1 Stromkreis" },
    { "P0202", "Injektor Zylinder 2 Stromkreis" },
    { "P0203", "Injektor Zylinder 3 Stromkreis" },
    { "P0204", "Injektor Zylinder 4 Stromkreis" },
    { "P0251", "Hochdruckpumpe Zumessventil (IMV) Steuerung" },
    { "P0252", "Hochdruckpumpe Zumessventil Bereich/Leistung" },
    { "P0253", "Hochdruckpumpe Zumessventil Signal zu niedrig" },
    { "P0254", "Hochdruckpumpe Zumessventil Signal zu hoch" },
    { "P0261", "Injektor Zylinder 1 Kurzschluss gegen Masse" },
    { "P0262", "Injektor Zylinder 1 Kurzschluss gegen Plus" },
    { "P0263", "Zylinder 1 Mengenausgleich / Leistung" },
    { "P0264", "Injektor Zylinder 2 Kurzschluss gegen Masse" },
    { "P0265", "Injektor Zylinder 2 Kurzschluss gegen Plus" },
    { "P0266", "Zylinder 2 Mengenausgleich / Leistung" },
    { "P0267", "Injektor Zylinder 3 Kurzschluss gegen Masse" },
    { "P0268", "Injektor Zylinder 3 Kurzschluss gegen Plus" },
    { "P0269", "Zylinder 3 Mengenausgleich / Leistung" },
    { "P0270", "Injektor Zylinder 4 Kurzschluss gegen Masse" },
    { "P0271", "Injektor Zylinder 4 Kurzschluss gegen Plus" },
    { "P0272", "Zylinder 4 Mengenausgleich / Leistung" },
    { "P0627", "Kraftstoffpumpe A Steuerkreis offen" },
    { "P0628", "Kraftstoffpumpe A Signal zu niedrig" },
    { "P0629", "Kraftstoffpumpe A Signal zu hoch" },
    { "P1185", "Hyundai: Kraftstoffdruck-Ueberwachung zu hoch" },
    { "P1186", "Hyundai: Kraftstoffdruck-Ueberwachung zu niedrig" },
    { "P1187", "Hyundai: Raildruck-Regelventil klemmt" },
    { "P1188", "Hyundai: Kraftstoffdruck-Ueberwachung Leck" },
    { "P2146", "Injektor-Versorgungsspannung Bank 1 offen" },
    { "P2147", "Injektor-Versorgungsspannung Bank 1 zu niedrig" },
    { "P2148", "Injektor-Versorgungsspannung Bank 1 zu hoch" },
    { "P2269", "Wasser im Kraftstofffilter erkannt" },

    /* ===== VGT Turbo, Boost, MAF, MAP & Intake ===== */
    { "P0045", "VGT-Turbolader Ladedrucksteller Stromkreis offen" },
    { "P0046", "VGT-Turbolader Ladedrucksteller Bereich/Leistung" },
    { "P0047", "VGT-Turbolader Ladedrucksteller Signal zu niedrig" },
    { "P0048", "VGT-Turbolader Ladedrucksteller Signal zu hoch" },
    { "P0069", "Ladedruck (MAP) vs. Umgebungsdruck unplausibel" },
    { "P0096", "Ansaugluft-Temperatursensor 2 Bereich/Leistung" },
    { "P0097", "Ansaugluft-Temperatursensor 2 Signal zu niedrig" },
    { "P0098", "Ansaugluft-Temperatursensor 2 Signal zu hoch" },
    { "P0100", "Luftmassenmesser (MAF) Stromkreis" },
    { "P0101", "Luftmassenmesser (MAF) Bereich/Leistung" },
    { "P0102", "Luftmassenmesser (MAF) Signal zu niedrig" },
    { "P0103", "Luftmassenmesser (MAF) Signal zu hoch" },
    { "P0104", "Luftmassenmesser (MAF) Signal sporadisch" },
    { "P0105", "Ladedrucksensor (MAP) Stromkreis" },
    { "P0106", "Ladedrucksensor (MAP) Bereich/Leistung" },
    { "P0107", "Ladedrucksensor (MAP) Signal zu niedrig" },
    { "P0108", "Ladedrucksensor (MAP) Signal zu hoch" },
    { "P0110", "Ansaugluft-Temperatursensor 1 Stromkreis" },
    { "P0111", "Ansaugluft-Temperatursensor 1 Bereich/Leistung" },
    { "P0112", "Ansaugluft-Temperatursensor 1 Signal zu niedrig" },
    { "P0113", "Ansaugluft-Temperatursensor 1 Signal zu hoch" },
    { "P0234", "Turbolader Ladedruck zu hoch (Ueberdruck)" },
    { "P0235", "Ladedrucksensor A Stromkreis" },
    { "P0236", "Ladedrucksensor A Bereich/Leistung" },
    { "P0237", "Ladedrucksensor A Signal zu niedrig" },
    { "P0238", "Ladedrucksensor A Signal zu hoch" },
    { "P0299", "Turbolader Ladedruck zu niedrig (Unterdruck)" },
    { "P2227", "Umgebungsdrucksensor (BARO) Bereich/Leistung" },
    { "P2228", "Umgebungsdrucksensor (BARO) Signal zu niedrig" },
    { "P2229", "Umgebungsdrucksensor (BARO) Signal zu hoch" },
    { "P2562", "Turbolader VGT-Positionssensor Stromkreis" },
    { "P2563", "Turbolader VGT-Positionssensor Bereich/Leistung" },
    { "P2564", "Turbolader VGT-Positionssensor Signal zu niedrig" },
    { "P2565", "Turbolader VGT-Positionssensor Signal zu hoch" },
    { "P2004", "Drallklappe (Swirl) klemmt offen" },
    { "P2006", "Drallklappe (Swirl) klemmt geschlossen" },
    { "P2008", "Drallklappen-Steller Steuerkreis offen" },
    { "P2015", "Drallklappen-Positionssensor Bereich/Leistung" },
    { "P2100", "Drosselklappen-Steller Steuerkreis offen" },
    { "P2101", "Drosselklappen-Steller Bereich/Leistung" },
    { "P2111", "Drosselklappe klemmt offen" },
    { "P2112", "Drosselklappe klemmt geschlossen" },
    { "P2122", "Gaspedalsensor D Signal zu niedrig" },
    { "P2123", "Gaspedalsensor D Signal zu hoch" },
    { "P2127", "Gaspedalsensor E Signal zu niedrig" },
    { "P2128", "Gaspedalsensor E Signal zu hoch" },
    { "P2138", "Gaspedalsensor D/E Korrelation unplausibel" },

    /* ===== DPF, EGR, Exhaust Temp, Lambda, NOx & SCR (AdBlue) ===== */
    { "P0130", "Lambdasonde Bank 1 Sensor 1 Stromkreis" },
    { "P0131", "Lambdasonde Bank 1 Sensor 1 Spannung zu niedrig" },
    { "P0132", "Lambdasonde Bank 1 Sensor 1 Spannung zu hoch" },
    { "P0133", "Lambdasonde Bank 1 Sensor 1 traeges Ansprechen" },
    { "P0135", "Lambdasonde Bank 1 Sensor 1 Heizung" },
    { "P0400", "AGR-System Durchflussstoerung" },
    { "P0401", "AGR-Durchfluss zu gering" },
    { "P0402", "AGR-Durchfluss zu hoch" },
    { "P0403", "AGR-Ventil Steuerkreis" },
    { "P0404", "AGR-Ventil Regelbereich/Leistung" },
    { "P0405", "AGR-Positionssensor A Signal zu niedrig" },
    { "P0406", "AGR-Positionssensor A Signal zu hoch" },
    { "P0409", "AGR-Positionssensor A Stromkreis" },
    { "P0420", "Katalysator Wirkungsgrad unter Grenzwert" },
    { "P0470", "Abgasdrucksensor Stromkreis" },
    { "P0471", "Abgasdrucksensor Bereich/Leistung" },
    { "P0472", "Abgasdrucksensor Signal zu niedrig" },
    { "P0473", "Abgasdrucksensor Signal zu hoch" },
    { "P0489", "AGR-Ventil Steuerkreis zu niedrig" },
    { "P0490", "AGR-Ventil Steuerkreis zu hoch" },
    { "P0544", "Abgastemperatursensor 1 (vor Turbo) Stromkreis" },
    { "P0545", "Abgastemperatursensor 1 Signal zu niedrig" },
    { "P0546", "Abgastemperatursensor 1 Signal zu hoch" },
    { "P2002", "DPF Wirkungsgrad unter Grenzwert" },
    { "P2003", "DPF Wirkungsgrad unter Grenzwert (Bank 2)" },
    { "P2031", "Abgastemperatursensor 2 (vor DPF) Stromkreis" },
    { "P2032", "Abgastemperatursensor 2 Signal zu niedrig" },
    { "P2033", "Abgastemperatursensor 2 Signal zu hoch" },
    { "P203B", "AdBlue Fuellstandssensor Bereich/Leistung" },
    { "P203D", "AdBlue Fuellstandssensor Signal zu hoch" },
    { "P203E", "AdBlue Fuellstandssensor Signal sporadisch" },
    { "P203F", "AdBlue Fuellstand zu niedrig" },
    { "P2047", "AdBlue Dosierventil Steuerkreis offen" },
    { "P2048", "AdBlue Dosierventil Kurzschluss gegen Masse" },
    { "P2049", "AdBlue Dosierventil Kurzschluss gegen Plus" },
    { "P204F", "SCR AdBlue-System Leistung unzureichend" },
    { "P207F", "AdBlue Qualitaet / Reduktionsmittel ungenuegend" },
    { "P2080", "Abgastemperatursensor 1 Bereich/Leistung" },
    { "P2084", "Abgastemperatursensor 2 Bereich/Leistung" },
    { "P208A", "AdBlue Pumpe Steuerkreis offen" },
    { "P208B", "AdBlue Pumpe Bereich/Leistung" },
    { "P20B9", "AdBlue Heizung Leitung A Steuerkreis offen" },
    { "P20BA", "AdBlue Heizung Leitung A Leistung" },
    { "P20E8", "AdBlue Systemdruck zu niedrig" },
    { "P20EE", "SCR NOx-Katalysator Wirkungsgrad zu niedrig" },
    { "P2195", "Lambdasonde Signal permanent mager" },
    { "P2196", "Lambdasonde Signal permanent fett" },
    { "P2200", "NOx-Sensor 1 Stromkreis (Bank 1)" },
    { "P2201", "NOx-Sensor 1 Bereich/Leistung" },
    { "P2202", "NOx-Sensor 1 Signal zu niedrig" },
    { "P2203", "NOx-Sensor 1 Signal zu hoch" },
    { "P220A", "NOx-Sensor 1 Versorgungsspannung" },
    { "P229E", "NOx-Sensor 2 (nach SCR) Stromkreis" },
    { "P229F", "NOx-Sensor 2 (nach SCR) Bereich/Leistung" },
    { "P242A", "Abgastemperatursensor 3 (nach DPF) Stromkreis" },
    { "P242B", "Abgastemperatursensor 3 Bereich/Leistung" },
    { "P242C", "Abgastemperatursensor 3 Signal zu niedrig" },
    { "P242D", "Abgastemperatursensor 3 Signal zu hoch" },
    { "P242F", "DPF Aschebeladung / Verstopfung" },
    { "P244A", "DPF Differenzdruck zu niedrig" },
    { "P244B", "DPF Differenzdruck zu hoch" },
    { "P2452", "DPF Differenzdrucksensor Stromkreis" },
    { "P2453", "DPF Differenzdrucksensor Bereich/Leistung" },
    { "P2454", "DPF Differenzdrucksensor Signal zu niedrig" },
    { "P2455", "DPF Differenzdrucksensor Signal zu hoch" },
    { "P2458", "DPF Regenerationsdauer ueberschritten" },
    { "P2459", "DPF Regenerationshaeufigkeit zu hoch" },
    { "P245A", "AGR-Kuehler Bypass Steuerkreis" },
    { "P2463", "DPF Russbeladung kritisch voll" },
    { "P24A4", "DPF Russbeladung ueber Grenzwert (Regen noetig)" },
    { "P24C6", "Partikelsensor (PM) Temperatursensor" },
    { "P24C7", "Partikelsensor (PM) Temperatur Bereich" },
    { "P24D1", "Partikelsensor (PM) Regeneration unvollstaendig" },

    /* ===== Engine Mechanics, Glow Plugs, Coolant, Oil, Timing & Battery ===== */
    { "P0016", "Kurbelwelle / Nockenwelle Position unplausibel" },
    { "P0115", "Kuehlmitteltemperatursensor Stromkreis" },
    { "P0116", "Kuehlmitteltemperatursensor Bereich/Leistung" },
    { "P0117", "Kuehlmitteltemperatursensor Signal zu niedrig" },
    { "P0118", "Kuehlmitteltemperatursensor Signal zu hoch" },
    { "P0125", "Kuehlmitteltemperatur zu niedrig fuer Regelung" },
    { "P0128", "Kuehlmittelthermostat unter Solltemperatur" },
    { "P0196", "Motoroel-Temperatursensor Bereich/Leistung" },
    { "P0197", "Motoroel-Temperatursensor Signal zu niedrig" },
    { "P0198", "Motoroel-Temperatursensor Signal zu hoch" },
    { "P0217", "Motor Uebertemperatur" },
    { "P0219", "Motordrehzahl ueber Grenzwert (Ueberdreht)" },
    { "P0300", "Zufallige / mehrfache Verbrennungsaussetzer" },
    { "P0301", "Verbrennungsaussetzer Zylinder 1" },
    { "P0302", "Verbrennungsaussetzer Zylinder 2" },
    { "P0303", "Verbrennungsaussetzer Zylinder 3" },
    { "P0304", "Verbrennungsaussetzer Zylinder 4" },
    { "P0335", "Kurbelwellensensor A Stromkreis" },
    { "P0336", "Kurbelwellensensor A Bereich/Leistung" },
    { "P0340", "Nockenwellensensor A Stromkreis" },
    { "P0341", "Nockenwellensensor A Bereich/Leistung" },
    { "P0380", "Gluehkerzen / Heizkreis A Stoerung" },
    { "P0381", "Gluehkerzen Kontrollleuchte Stromkreis" },
    { "P0480", "Kuehlerluefter 1 Steuerkreis" },
    { "P0481", "Kuehlerluefter 2 Steuerkreis" },
    { "P0500", "Fahrzeuggeschwindigkeitssensor (VSS) Stoerung" },
    { "P0504", "Bremspedalschalter A/B Korrelation" },
    { "P0520", "Motoroeldrucksensor Stromkreis" },
    { "P0521", "Motoroeldrucksensor Bereich/Leistung" },
    { "P0522", "Motoroeldrucksensor Signal zu niedrig" },
    { "P0523", "Motoroeldrucksensor Signal zu hoch" },
    { "P0524", "Motoroeldruck zu niedrig!" },
    { "P0560", "Bordnetzspannung Stoerung" },
    { "P0562", "Bordnetzspannung zu niedrig" },
    { "P0563", "Bordnetzspannung zu hoch" },
    { "P0571", "Bremspedalschalter A Stromkreis" },
    { "P0605", "Motorsteuergeraet (ECM) interner ROM-Fehler" },
    { "P0606", "Motorsteuergeraet (ECM) Prozessorfehler" },
    { "P0615", "Anlasser-Relais Steuerkreis" },
    { "P0620", "Lichtmaschine / Generator Steuerung" },
    { "P0625", "Generator Feldspannung zu niedrig" },
    { "P0626", "Generator Feldspannung zu hoch" },
    { "P0641", "Sensor-Referenzspannung A (5V) offen" },
    { "P0651", "Sensor-Referenzspannung B (5V) offen" },
    { "P0670", "Gluehkerzen-Steuergeraet Stromkreis" },
    { "P0671", "Gluehkerze Zylinder 1 Stromkreis" },
    { "P0672", "Gluehkerze Zylinder 2 Stromkreis" },
    { "P0673", "Gluehkerze Zylinder 3 Stromkreis" },
    { "P0674", "Gluehkerze Zylinder 4 Stromkreis" },
    { "P0685", "ECM Hauptrelais Steuerkreis offen" },
    { "P0697", "Sensor-Referenzspannung C (5V) offen" },
    { "P0A0F", "48V MHEV / Motorstart fehlgeschlagen" },
    { "P0A7F", "48V MHEV Batterie Alterung / Kapazitaet" },
    { "P0A80", "48V MHEV Batterie ersetzen" },
    { "P1586", "Hyundai: MT/AT Codierung im ECM unplausibel" },
    { "P1609", "Hyundai: Wegfahrsperre Kommunikation" },
    { "P1690", "Hyundai: Smartra / Wegfahrsperre keine Antwort" },
    { "P1693", "Hyundai: Transponder / Schluessel Fehler" },
    { "P1696", "Hyundai: Wegfahrsperre Authentifizierung fehlgeschlagen" },
    { "P1805", "Hyundai: Bremspedalschalter Signal ungueltig" },
    { "P2502", "Ladesystem Spannung unplausibel" },
    { "P2503", "Ladesystem Spannung zu niedrig" },
    { "P2504", "Ladesystem Spannung zu hoch" },

    /* ===== 7-DCT Transmission (TCU 0x7E1) ===== */
    { "P0700", "Getriebesteuergeraet (TCU) Fehleranforderung" },
    { "P0705", "Fahrstufensensor (PRND) Stromkreis" },
    { "P0711", "Getriebeoel-Temperatursensor Bereich/Leistung" },
    { "P0712", "Getriebeoel-Temperatursensor Signal zu niedrig" },
    { "P0713", "Getriebeoel-Temperatursensor Signal zu hoch" },
    { "P0715", "Getriebe-Eingangsdrehzahlsensor A" },
    { "P0720", "Getriebe-Ausgangsdrehzahlsensor" },
    { "P0730", "Getriebe Uebersetzungsverhaeltnis falsch" },
    { "P0731", "Gang 1 Uebersetzung falsch" },
    { "P0732", "Gang 2 Uebersetzung falsch" },
    { "P0733", "Gang 3 Uebersetzung falsch" },
    { "P0734", "Gang 4 Uebersetzung falsch" },
    { "P0735", "Gang 5 Uebersetzung falsch" },
    { "P0736", "Rueckwaertsgang Uebersetzung falsch" },
    { "P073F", "7-DCT Gang 1 laesst sich nicht einlegen" },
    { "P074A", "7-DCT Gang 2 laesst sich nicht einlegen" },
    { "P074B", "7-DCT Gang 3 laesst sich nicht einlegen" },
    { "P074C", "7-DCT Gang 4 laesst sich nicht einlegen" },
    { "P074D", "7-DCT Gang 5 laesst sich nicht einlegen" },
    { "P074E", "7-DCT Gang 6 laesst sich nicht einlegen" },
    { "P074F", "7-DCT Gang 7 laesst sich nicht einlegen" },
    { "P07B5", "7-DCT Kupplung A Positionssensor" },
    { "P0805", "7-DCT Kupplungspositionssensor A Stromkreis" },
    { "P0806", "7-DCT Kupplungspositionssensor A Bereich" },
    { "P080A", "7-DCT Kupplung A nicht angelernt" },
    { "P0811", "7-DCT uebermaessiger Kupplungsschlupf" },
    { "P084B", "7-DCT Kupplungsaktuator B" },
    { "P0900", "7-DCT Kupplungsaktuator A Stromkreis offen" },
    { "P0901", "7-DCT Kupplungsaktuator A Bereich/Leistung" },
    { "P0902", "7-DCT Kupplungsaktuator A Signal zu niedrig" },
    { "P0903", "7-DCT Kupplungsaktuator A Signal zu hoch" },
    { "P0919", "7-DCT Schaltaktuator Positionsfehler" },
    { "P1744", "Hyundai 7-DCT: Kupplungsschlupf / Uebertemperatur" },
    { "P17C1", "Hyundai 7-DCT: Kupplung 1 Aktuator blockiert" },
    { "P17C2", "Hyundai 7-DCT: Kupplung 2 Aktuator blockiert" },
    { "P17C5", "Hyundai 7-DCT: Gangsteller 1/3 Position" },
    { "P17C6", "Hyundai 7-DCT: Gangsteller 2/4 Position" },
    { "P17C7", "Hyundai 7-DCT: Gangsteller 5/7 Position" },
    { "P17C8", "Hyundai 7-DCT: Gangsteller 6/R Position" },
    { "P2787", "7-DCT Kupplung Uebertemperatur" },
    { "P2872", "7-DCT Kupplung A klemmt geschlossen" },
    { "P2873", "7-DCT Kupplung B klemmt geschlossen" },

    /* ===== ABS / ESP (0x7D1), MDPS (0x7D4) & EPB (0x7D3) ===== */
    { "C1101", "ABS/ESP Batteriespannung zu hoch" },
    { "C1102", "ABS/ESP Batteriespannung zu niedrig" },
    { "C1200", "Raddrehzahlsensor VL Stromkreis offen/Kurzschluss" },
    { "C1201", "Raddrehzahlsensor VL Bereich/Leistung" },
    { "C1202", "Raddrehzahlsensor VL Signal ungueltig" },
    { "C1203", "Raddrehzahlsensor VR Stromkreis offen/Kurzschluss" },
    { "C1204", "Raddrehzahlsensor VR Bereich/Leistung" },
    { "C1205", "Raddrehzahlsensor VR Signal ungueltig" },
    { "C1206", "Raddrehzahlsensor HL Stromkreis offen/Kurzschluss" },
    { "C1207", "Raddrehzahlsensor HL Bereich/Leistung" },
    { "C1208", "Raddrehzahlsensor HL Signal ungueltig" },
    { "C1209", "Raddrehzahlsensor HR Stromkreis offen/Kurzschluss" },
    { "C1210", "Raddrehzahlsensor HR Bereich/Leistung" },
    { "C1211", "Raddrehzahlsensor HR Signal ungueltig" },
    { "C1235", "ESP Bremsdrucksensor Primaerkreis" },
    { "C1237", "ESP Bremsdrucksensor Signal unplausibel" },
    { "C1259", "Lenkwinkelsensor (SAS) elektrischer Fehler" },
    { "C1260", "Lenkwinkelsensor (SAS) Signal/Kalibrierung" },
    { "C1261", "Lenkwinkelsensor (SAS) nicht kalibriert" },
    { "C1282", "ESP Gierraten- / G-Sensor Signal" },
    { "C1283", "ESP Querbeschleunigungssensor Signal" },
    { "C1503", "ESP/TCS Schalter Fehler" },
    { "C1513", "ESP Bremslichtschalter Fehler" },
    { "C1604", "ABS/ESP Steuergeraet Hardwarefehler" },
    { "C1611", "CAN-Timeout Motorsteuergeraet (ECM)" },
    { "C1612", "CAN-Timeout Getriebesteuergeraet (TCU)" },
    { "C1613", "CAN-Signal Motorsteuergeraet ungueltig" },
    { "C1616", "CAN-Bus Off (C-CAN)" },
    { "C1623", "CAN-Timeout Lenkwinkelsensor (SAS)" },
    { "C1646", "CAN-Timeout EPB (Elektrische Parkbremse)" },
    { "C1687", "CAN-Timeout MDPS (Servolenkung)" },
    { "C1688", "MDPS Signal ungueltig" },
    { "C1702", "ABS/ESP Variantencodierung Fehler" },
    { "C2112", "ABS/ESP Hauptrelais Fehler" },
    { "C2227", "Bremsscheiben Uebertemperatur (ESP Schutz)" },
    { "C2402", "ABS/ESP Pumpenmotor elektrisch" },
    { "C2412", "MDPS Lenkmotor Kurzschluss/Offen" },
    { "C2413", "MDPS Lenkmotor Stromueberwachung" },
    { "C2416", "EPB Stellmotor links Stromkreis" },
    { "C2417", "EPB Stellmotor rechts Stromkreis" },

    /* ===== Airbag (0x7D0), Klima (0x7C4), BCM (0x770) & IBU/TPMS (0x7A0) ===== */
    { "B1101", "Batteriespannung zu hoch (Karosserie)" },
    { "B1102", "Batteriespannung zu niedrig (Karosserie)" },
    { "B1200", "Klima Innentemperatursensor offen" },
    { "B1202", "Klima Aussentemperatursensor offen" },
    { "B1203", "Klima Aussentemperatursensor Kurzschluss" },
    { "B1208", "Klima Mischklappen-Potentiometer links" },
    { "B1209", "Klima Mischklappen-Potentiometer rechts" },
    { "B1214", "Klima Verdampfer-Temperatursensor" },
    { "B1233", "Klima Geblaesemotor / Regler" },
    { "B1242", "Klima Luftverteilklappe Fehler" },
    { "B1245", "Klima Umluftklappe Fehler" },
    { "B1328", "Airbag Front-Aufprallsensor links" },
    { "B1329", "Airbag Front-Aufprallsensor rechts" },
    { "B1346", "Fahrerairbag Widerstand zu hoch (Wickelfeder)" },
    { "B1347", "Fahrerairbag Widerstand zu niedrig" },
    { "B1352", "Beifahrerairbag Widerstand zu hoch" },
    { "B1361", "Gurtstraffer Fahrer Widerstand zu hoch" },
    { "B1367", "Gurtstraffer Beifahrer Widerstand zu hoch" },
    { "B1378", "Seitenairbag Fahrer Widerstand zu hoch" },
    { "B1382", "Seitenairbag Beifahrer Widerstand zu hoch" },
    { "B1400", "Seiten-Aufprallsensor Fahrer" },
    { "B1403", "Seiten-Aufprallsensor Beifahrer" },
    { "B1481", "Kopfairbag Fahrer Widerstand zu hoch" },
    { "B1485", "Kopfairbag Beifahrer Widerstand zu hoch" },
    { "B1620", "Airbag-Steuergeraet interner Fehler" },
    { "B1650", "Airbag Crash-Daten gespeichert" },
    { "B1684", "Airbag Konfiguration stimmt nicht ueberein" },
    { "B1690", "Smart Key / IBU Antenne Fehler" },
    { "B1706", "IBU / Smart Key Transponder-Fehler" },
    { "B1900", "TPMS Reifendrucksensor Stoerung" },
    { "B2500", "Airbag Warnleuchte Stromkreis" },

    /* ===== CAN-Bus & Network (U-Codes) ===== */
    { "U0001", "High-Speed CAN-Bus (C-CAN) Stoerung" },
    { "U0002", "High-Speed CAN-Bus Leistung" },
    { "U0010", "Medium-Speed CAN-Bus (B-CAN/M-CAN) Stoerung" },
    { "U0100", "CAN-Kommunikation zum Motor (ECM) verloren" },
    { "U0101", "CAN-Kommunikation zum Getriebe (TCU) verloren" },
    { "U0104", "CAN-Kommunikation zum Tempomat/Radar (SCC) verloren" },
    { "U0121", "CAN-Kommunikation zum ABS/ESP verloren" },
    { "U0122", "CAN-Kommunikation zum ESP-Sensorcluster verloren" },
    { "U0126", "CAN-Kommunikation zum Lenkwinkelsensor (SAS) verloren" },
    { "U0128", "CAN-Kommunikation zur Parkbremse (EPB) verloren" },
    { "U0131", "CAN-Kommunikation zur Lenkung (MDPS) verloren" },
    { "U0140", "CAN-Kommunikation zum BCM/IBU verloren" },
    { "U0151", "CAN-Kommunikation zum Airbag (ACU) verloren" },
    { "U0155", "CAN-Kommunikation zum Tacho (CLU) verloren" },
    { "U0164", "CAN-Kommunikation zur Klima (DATC) verloren" },
    { "U0199", "CAN-Kommunikation Tuersteuergeraet verloren" },
    { "U0212", "CAN-Kommunikation Lenksaeulenmodul verloren" },
    { "U0235", "CAN-Kommunikation Frontkamera (LDWS/LKA) verloren" },
    { "U0401", "Ungueltige Daten vom Motorsteuergeraet (ECM)" },
    { "U0402", "Ungueltige Daten vom Getriebesteuergeraet (TCU)" },
    { "U0415", "Ungueltige Daten vom ABS/ESP" },
    { "U1111", "Hyundai: Batterie-Sensor (IBS) LIN-Kommunikation" },
    { "U1112", "Hyundai: LIN-Bus Kommunikation Stoerung" },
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

/* --- Minimal raw System D-Bus client for MICOM CAN TX (com.lge.car.micom /Can) ---
 * Gen5W SocketCAN interfaces (can0/can1/can2) are receive-only kernel mirrors (state DOWN).
 * All CAN TX must go via com.lge.car.micom /Can SetCCANMicomRecv (C-CAN) or SetCANMicomRecv (M-CAN),
 * called from an executable whose canonical basename is in micommanager_userspace's binary_list
 * (staged as /tmp/.ndg_diag_bin/AppTestAgent).
 */
static int g_dfd = -1;
static uint32_t g_dserial = 1;
static char g_dbus_err[128] = "";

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
static int db_wr(const void *p, size_t n) {
    const uint8_t *c = (const uint8_t *)p;
    while (n) {
        ssize_t k = write(g_dfd, c, n);
        if (k < 0) { if (errno == EINTR) continue; return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}
static int db_rd(void *p, size_t n, int tmo) {
    uint8_t *c = (uint8_t *)p;
    while (n) {
        struct pollfd pf = { .fd = g_dfd, .events = POLLIN };
        if (poll(&pf, 1, tmo) <= 0) return -1;
        ssize_t k = read(g_dfd, c, n);
        if (k <= 0) { if (k < 0 && errno == EINTR) continue; return -1; }
        c += k; n -= (size_t)k;
    }
    return 0;
}
static uint32_t db_send_call(const char *dest, const char *path, const char *iface,
                             const char *member, const uint8_t *ay, size_t ayn) {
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
/* Drain any queued D-Bus messages without blocking */
static void db_drain(void) {
    if (g_dfd < 0) return;
    struct pollfd pf = { .fd = g_dfd, .events = POLLIN };
    uint8_t tmp[512];
    while (poll(&pf, 1, 0) > 0) {
        if (read(g_dfd, tmp, sizeof(tmp)) <= 0) break;
    }
}
/* Wait for either a method_return (serial > 0) or a NotifyTMUVCRMResponseEvent signal (serial == 0).
 * For signal, copies ay payload into out_ay and returns payload length >= 0 (or -1 on timeout/error). */
static int db_wait_msg(uint32_t serial, uint8_t *out_ay, int out_cap, int tmo) {
    int64_t until = now_ms() + tmo;
    for (;;) {
        int64_t left = until - now_ms();
        if (left <= 0) return -1;
        uint8_t fx[16];
        if (db_rd(fx, 16, (int)left) < 0) return -1;
        if (fx[0] != 'l') return -1;
        uint32_t bl, hl;
        memcpy(&bl, fx + 4, 4); memcpy(&hl, fx + 12, 4);
        size_t pad = (8 - ((16 + hl) % 8)) % 8;
        size_t rest = hl + pad + bl;
        if (rest > (1u << 20)) return -1;
        uint8_t *x = malloc(rest + 1);
        if (!x || db_rd(x, rest, (int)left) < 0) { free(x); return -1; }
        uint32_t rs = 0;
        char member[96] = "";
        size_t o = 0;
        while (o < hl) {
            o = (o + 7) & ~(size_t)7;
            if (o >= hl) break;
            uint8_t code = x[o++], sl = x[o++];
            char sig = (char)x[o]; o += sl + 1;
            if (sig == 'u') { o = (o + 3) & ~(size_t)3; uint32_t v; memcpy(&v, x + o, 4); o += 4; if (code == 5) rs = v; }
            else if (sig == 's' || sig == 'o') {
                o = (o + 3) & ~(size_t)3; uint32_t l; memcpy(&l, x + o, 4); o += 4;
                if (code == 3 && l < sizeof(member)) { memcpy(member, x + o, l); member[l] = 0; }
                o += l + 1;
            }
            else if (sig == 'g') { uint8_t l = x[o]; o += 1 + l + 1; }
            else break;
        }
        if (serial > 0 && (fx[1] == 2 || fx[1] == 3) && rs == serial) {
            free(x);
            return (fx[1] == 2) ? 0 : 1;
        }
        if (serial == 0 && fx[1] == 4 && strcmp(member, "NotifyTMUVCRMResponseEvent") == 0 && bl >= 4) {
            size_t bo = hl + pad;
            uint32_t aylen;
            memcpy(&aylen, x + bo, 4);
            if (bo + 4 + aylen <= rest) {
                int cp = (int)aylen < out_cap ? (int)aylen : out_cap;
                if (out_ay && cp > 0) memcpy(out_ay, x + bo + 4, (size_t)cp);
                free(x);
                return cp;
            }
        }
        free(x);
    }
}
static int db_wait_reply(uint32_t serial, int tmo) {
    return db_wait_msg(serial, NULL, 0, tmo);
}
static int dbus_init(void) {
    if (g_dfd >= 0) return 0;
    g_dfd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (g_dfd < 0) { snprintf(g_dbus_err, sizeof(g_dbus_err), "socket:%s", strerror(errno)); return -1; }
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
    if (connect(g_dfd, (struct sockaddr *)&a, al) < 0) {
        snprintf(g_dbus_err, sizeof(g_dbus_err), "connect:%s", strerror(errno));
        close(g_dfd); g_dfd = -1; return -1;
    }
    char uid[16], hex[40] = "", line[256];
    snprintf(uid, sizeof(uid), "%u", (unsigned)getuid());
    for (char *p = uid; *p; p++) snprintf(hex + strlen(hex), sizeof(hex) - strlen(hex), "%02x", (unsigned char)*p);
    char auth[96];
    int n = snprintf(auth, sizeof(auth), "AUTH EXTERNAL %s\r\n", hex);
    if (db_wr("\0", 1) < 0 || db_wr(auth, (size_t)n) < 0) { snprintf(g_dbus_err, sizeof(g_dbus_err), "auth_wr"); close(g_dfd); g_dfd = -1; return -1; }
    size_t k = 0;
    while (k < sizeof(line) - 1) { if (db_rd(line + k, 1, 2000) < 0) break; if (line[k++] == '\n') break; }
    line[k] = 0;
    if (strncmp(line, "OK ", 3) != 0) { snprintf(g_dbus_err, sizeof(g_dbus_err), "auth_rej"); close(g_dfd); g_dfd = -1; return -1; }
    if (db_wr("BEGIN\r\n", 7) < 0) { snprintf(g_dbus_err, sizeof(g_dbus_err), "begin"); close(g_dfd); g_dfd = -1; return -1; }
    uint32_t s = db_send_call("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "Hello", NULL, 0);
    if (!s || db_wait_reply(s, 2000) != 0) { snprintf(g_dbus_err, sizeof(g_dbus_err), "hello_fail"); close(g_dfd); g_dfd = -1; return -1; }
    /* Subscribe to MICOM VCRM UDS response signal */
    uint32_t sm = db_send_call_str("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                                   "AddMatch", "type='signal',interface='com.lge.car.micom.tmu',member='NotifyTMUVCRMResponseEvent'");
    if (sm) db_wait_reply(sm, 1000);
    snprintf(g_dbus_err, sizeof(g_dbus_err), "OK");
    return 0;
}
/* Send UDS request via MICOM SetTMUVCRMRequest (wire cmd 0x143) and wait for NotifyTMUVCRMResponseEvent.
 * Payload: [tx_id_hi, tx_id_lo, req[0..req_len-1]] (verified in TmsVcrmApp 0x29867c).
 * Loops through UDS 0x7F <sid> 0x78 (ResponsePending) and skips stale replies from other ECUs/SIDs. */
static int vcrm_txrx_raw(uint32_t tx_id, uint32_t rx_id, const uint8_t *req, int req_len,
                         uint8_t *raw_out, int raw_cap, int tmo_ms) {
    if (g_dfd < 0 && dbus_init() < 0) return -1;
    if (req_len < 1 || req_len > 8) return -1;
    db_drain();
    uint8_t ay[12];
    ay[0] = (uint8_t)((tx_id >> 8) & 0xFF);
    ay[1] = (uint8_t)(tx_id & 0xFF);
    memcpy(ay + 2, req, (size_t)req_len);
    uint32_t s = db_send_call("com.lge.car.micom", "/Tmu", "com.lge.car.micom.tmu",
                              "SetTMUVCRMRequest", ay, (size_t)(2 + req_len));
    if (!s || db_wait_reply(s, 1000) != 0) return -1;

    uint8_t pos_sid = (uint8_t)(req[0] + 0x40);
    int64_t deadline = now_ms() + tmo_ms;
    while (1) {
        int64_t rem = deadline - now_ms();
        if (rem <= 0) return 0;
        int n = db_wait_msg(0, raw_out, raw_cap, (int)rem);
        if (n <= 0) return 0;
        /* Ignore unrelated ECU replies if rx_id is specified */
        int off = 0;
        if (n >= 3 && rx_id != 0) {
            uint32_t got_id = ((uint32_t)raw_out[0] << 8) | raw_out[1];
            if (got_id != rx_id) continue;
            off = 2;
        }
        /* Handle UDS 0x7F <sid> 0x78 ResponsePending: keep waiting for the real reply! */
        if (n - off >= 3 && raw_out[off] == 0x7F && raw_out[off + 1] == req[0] && raw_out[off + 2] == 0x78) {
            deadline = now_ms() + 2000;
            continue;
        }
        /* Ignore stale 0x7F from a previous different SID */
        if (n - off >= 2 && raw_out[off] == 0x7F && raw_out[off + 1] != req[0]) {
            continue;
        }
        /* Accept matching positive response or matching negative response */
        if (n - off >= 1 && (raw_out[off] == pos_sid || raw_out[off] == 0x7F)) {
            return n;
        }
        return n;
    }
}

/*
 * Send UDS/OBD-II request via MICOM SetTMUVCRMRequest (wire cmd 0x143) -> NotifyTMUVCRMResponseEvent.
 * Auto-strips leading 2-byte rx_id / optional length header if MICOM prepends them.
 * Returns UDS payload length >= 1 on success, 0 on timeout, -1 on error.
 */
static int isotp_txrx(int s, uint32_t tx_id, uint32_t rx_id,
                      const uint8_t *req, int req_len,
                      uint8_t *resp, int resp_cap, int timeout_ms) {
    (void)s;
    uint8_t raw[512];
    int n = vcrm_txrx_raw(tx_id, rx_id, req, req_len, raw, sizeof(raw), timeout_ms);
    if (n <= 0) return n;
    int off = 0;
    /* Strip leading 2-byte rx_id (e.g. 07 E8) */
    if (n >= 3 && (((uint32_t)raw[0] << 8) | raw[1]) == rx_id) {
        off = 2;
        uint8_t pos_sid = (uint8_t)(req[0] + 0x40);
        if (n - off >= 2 && raw[off] != pos_sid && raw[off] != 0x7F) {
            if (raw[off + 1] == pos_sid || raw[off + 1] == 0x7F) off += 1;
            else if (n - off >= 3 && (raw[off + 2] == pos_sid || raw[off + 2] == 0x7F)) off += 2;
        }
    }
    int dlen = n - off;
    if (dlen <= 0) return 0;
    if (dlen > resp_cap) dlen = resp_cap;
    memcpy(resp, raw + off, (size_t)dlen);
    return dlen;
}

static int parse_uds_1902(const uint8_t *resp, int len, int ecu_idx, DtcItem *out, int count, int max_out) {
    /* Response: 0x59 0x02 <availStatusMask> [b0 b1 b2 status]... */
    if (len < 3 || resp[0] != 0x59 || resp[1] != 0x02) return count;
    for (int i = 3; i + 3 < len && count < max_out; i += 4) {
        uint8_t b0 = resp[i], b1 = resp[i + 1], b2 = resp[i + 2], st = resp[i + 3];
        if (b0 == 0 && b1 == 0 && b2 == 0) continue;
        /* Ignore non-fault "testNotCompleted" entries (0x40/0x50) where active/pending/confirmed/MIL are all 0 */
        if ((st & 0x8D) == 0) continue;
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
        /* Mask 0x8D = testFailed(0x01) | pending(0x04) | confirmed(0x08) | MIL(0x80); avoids 0x40/0x50 non-faults */
        const uint8_t req_8d[3] = { 0x19, 0x02, 0x8D };
        int n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_8d, 3, resp, sizeof(resp), 450);
        if (n >= 3 && resp[0] == 0x59 && resp[1] == 0x02) {
            ecu_ok[i] = 1;
            ndtcs = parse_uds_1902(resp, n, i, dtcs, ndtcs, max_dtcs);
        } else {
            /* Fallback 1: UDS mask 0x09 (active + confirmed) */
            const uint8_t req_09[3] = { 0x19, 0x02, 0x09 };
            n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_09, 3, resp, sizeof(resp), 350);
            if (n >= 3 && resp[0] == 0x59 && resp[1] == 0x02) {
                ecu_ok[i] = 1;
                ndtcs = parse_uds_1902(resp, n, i, dtcs, ndtcs, max_dtcs);
            } else if (ECUS[i].try_obd) {
                /* Fallback 2: OBD-II Mode 03 (stored DTCs) */
                const uint8_t req_03[1] = { 0x03 };
                n = isotp_txrx(s, ECUS[i].tx_id, ECUS[i].rx_id, req_03, 1, resp, sizeof(resp), 350);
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

static int obd01_query(int s, uint32_t tx_id, uint32_t rx_id, uint8_t pid, uint8_t *out, int cap) {
    uint8_t req[2] = { 0x01, pid };
    uint8_t resp[128];
    int n = isotp_txrx(s, tx_id, rx_id, req, 2, resp, sizeof(resp), 220);
    if (n < 3 || resp[0] != 0x41 || resp[1] != pid) return 0;
    int dlen = n - 2;
    if (dlen > cap) dlen = cap;
    memcpy(out, resp + 2, (size_t)dlen);
    return dlen;
}

static int do_live_json(int s, const char *ifname, const char *out_path) {
    uint8_t d[64];
    int n;
    int ecm_ok = 0;

    /* Standard SAE J1979 Euro-6d OBD-II Mode 0x01 PIDs on ECM 0x7E0/0x7E8 */
    int has_dpf_dp = 0; double dpf_dp_hpa = 0;
    int has_egt[4] = {0,0,0,0}; double egt[4] = {0,0,0,0};
    int has_regen = 0; int regen_act = 0; double regen_trig = -1; double regen_avg_km = -1;
    int has_exh = 0; double exh_kgh = 0;
    int has_egr = 0; double egr_pct = 0;
    int has_maf = 0; double maf_gs = 0;
    int has_rail = 0; double rail_bar = 0;
    int has_fuelrate = 0; double fuel_lh = 0;
    int has_ecuv = 0; double ecu_v = 0;
    int has_boost = 0; double boost_act_bar = 0, boost_cmd_bar = 0;

    /* 0x01 0x7A: DPF Bank 1 (Byte A = support mask, B/C = signed diff pressure * 0.01 kPa -> *0.1 hPa) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x7A, d, sizeof(d));
    if (n >= 3) {
        ecm_ok = 1;
        if (d[0] & 0x01) {
            int16_t raw = (int16_t)((d[1] << 8) | d[2]);
            dpf_dp_hpa = (double)raw * 0.1;
            if (dpf_dp_hpa < 0.0 && dpf_dp_hpa > -15.0) dpf_dp_hpa = 0.0; /* clamp small idle sensor zero-offset */
            has_dpf_dp = 1;
        }
    }
    /* 0x01 0x78: EGT Bank 1 (A = mask bits 0..3, pairs of 2 bytes: raw*0.1 - 40 °C) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x78, d, sizeof(d));
    if (n >= 3) {
        ecm_ok = 1;
        for (int k = 0; k < 4; k++) {
            if ((d[0] & (1 << k)) && (1 + k * 2 + 1) < n) {
                egt[k] = ((d[1 + k * 2] << 8) | d[2 + k * 2]) * 0.1 - 40.0;
                has_egt[k] = 1;
            }
        }
    }
    /* 0x01 0x8B: Diesel Aftertreatment Status
     * SAE J1979: A=mask, B=status (bit0=active), C=norm trigger (%/2.55), D:E=avg time (min), F:G=avg dist (km) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x8B, d, sizeof(d));
    if (n >= 2) {
        ecm_ok = 1;
        has_regen = 1;
        regen_act = (d[1] & 0x01) ? 1 : 0;
        if (n >= 3 && (d[0] & 0x04)) regen_trig = d[2] * 100.0 / 255.0;
        if (n >= 7 && (d[0] & 0x10)) regen_avg_km = (double)((d[5] << 8) | d[6]);
        else if (n >= 5 && (d[0] & 0x08)) regen_avg_km = (double)((d[3] << 8) | d[4]);
    }
    /* 0x01 0x9E: Exhaust Gas Mass Flow Rate (0.2 kg/h per bit) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x9E, d, sizeof(d));
    if (n >= 2) { ecm_ok = 1; exh_kgh = ((d[0] << 8) | d[1]) * 0.2; has_exh = 1; }
    /* 0x01 0x69: Actual EGR A (A=mask, B=commanded, C=actual: raw*100/255 %) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x69, d, sizeof(d));
    if (n >= 3 && (d[0] & 0x02)) { ecm_ok = 1; egr_pct = d[2] * 100.0 / 255.0; has_egr = 1; }
    else if (n >= 2 && (d[0] & 0x01)) { ecm_ok = 1; egr_pct = d[1] * 100.0 / 255.0; has_egr = 1; }
    /* 0x01 0x10: MAF g/s */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x10, d, sizeof(d));
    if (n >= 2) { ecm_ok = 1; maf_gs = ((d[0] << 8) | d[1]) * 0.01; has_maf = 1; }
    /* 0x01 0x59: Fuel Rail Absolute Pressure (10 kPa/bit -> 0.1 bar/bit) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x59, d, sizeof(d));
    if (n >= 2) { ecm_ok = 1; rail_bar = ((d[0] << 8) | d[1]) * 0.1; has_rail = 1; }
    /* 0x01 0x5E: Engine Fuel Rate (0.05 L/h per bit) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x5E, d, sizeof(d));
    if (n >= 2) { ecm_ok = 1; fuel_lh = ((d[0] << 8) | d[1]) * 0.05; has_fuelrate = 1; }
    /* 0x01 0x42: Control Module Voltage */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x42, d, sizeof(d));
    if (n >= 2) { ecm_ok = 1; ecu_v = ((d[0] << 8) | d[1]) * 0.001; has_ecuv = 1; }
    /* 0x01 0x70: Boost Pressure Control (A=mask, B:C=Commanded * 0.03125 kPa, D:E=Actual * 0.03125 kPa) */
    n = obd01_query(s, 0x7E0, 0x7E8, 0x70, d, sizeof(d));
    if (n >= 5 && (d[0] & 0x03) == 0x03) {
        ecm_ok = 1;
        boost_cmd_bar = (((d[1] << 8) | d[2]) * 0.03125) * 0.01;
        boost_act_bar = (((d[3] << 8) | d[4]) * 0.03125) * 0.01;
        has_boost = 1;
    }

    /* 7-DCT TCU (0x7E1 / 0x7E9, Hyundai D7UF1 / 954A22D000):
     * 10 03 Extended Session + 22 01 A4: p[29..30]=Clutch K1 (°C), p[31..32]=Clutch K2 (°C)
     * (Verified on-car: 46/46 °C cool, 68/68 °C warm; 22 01 A5 p[6..15] were fast actuator values.) */
    int dct_ok = 0;
    int dct_k1_c = -999, dct_k2_c = -999, dct_tcu_c = -999;
    {
        uint8_t dresp[128];
        const uint8_t ext[2] = { 0x10, 0x03 };
        int dn = isotp_txrx(s, 0x7E1, 0x7E9, ext, 2, dresp, sizeof(dresp), 250);
        if (dn >= 2 && dresp[0] == 0x50) {
            const uint8_t ra4[3] = { 0x22, 0x01, 0xA4 };
            dn = isotp_txrx(s, 0x7E1, 0x7E9, ra4, 3, dresp, sizeof(dresp), 280);
            if (dn >= 36 && dresp[0] == 0x62 && dresp[1] == 0x01 && dresp[2] == 0xA4) {
                const uint8_t *p = dresp + 3;
                int16_t k1 = (int16_t)((p[29] << 8) | p[30]);
                int16_t k2 = (int16_t)((p[31] << 8) | p[32]);
                if (k1 >= -40 && k1 <= 350 && k2 >= -40 && k2 <= 350) {
                    dct_ok = 1;
                    dct_k1_c = k1;
                    dct_k2_c = k2;
                }
            }
        }
    }

    /* 48V MHEV BMS (0x7E4 / 0x7EC, Hyundai BMS600PD / 375M0-G4000):
     * Enter Extended Diagnostic Session (10 03), then read:
     *   22 02 00: p[8..9]*0.01 = Pack V (43.66V), p[24..25]*0.01 = SOC % (52.0%)
     *   22 02 03: p[6..29] = 12x uint16 BE cell voltages in mV (3616..3631 mV)
     *   22 02 04: p[4..11] = 4x int16 BE cell temps * 0.1 °C (8.9 °C), p[24..25]*0.01 = SOH % */
    int bms_ok = 0; uint32_t bms_tx = 0;
    double bms_soc = -1, bms_v = -1, bms_cmin = -1, bms_cmax = -1, bms_temp = -999, bms_soh = -1, bms_curr_a = -9999;
    int bms_cdelta_mv = -1;
    {
        uint8_t bresp[128];
        const uint8_t ext[2] = { 0x10, 0x03 };
        int bn = isotp_txrx(s, 0x7E4, 0x7EC, ext, 2, bresp, sizeof(bresp), 250);
        if (bn >= 2 && bresp[0] == 0x50) {
            bms_ok = 1;
            bms_tx = 0x7E4;

            const uint8_t r200[3] = { 0x22, 0x02, 0x00 };
            bn = isotp_txrx(s, 0x7E4, 0x7EC, r200, 3, bresp, sizeof(bresp), 280);
            if (bn >= 30 && bresp[0] == 0x62 && bresp[1] == 0x02 && bresp[2] == 0x00) {
                const uint8_t *p = bresp + 3;
                double v = ((uint16_t)((p[8] << 8) | p[9])) * 0.01;
                double soc = ((uint16_t)((p[24] << 8) | p[25])) * 0.01;
                if (v >= 25.0 && v <= 60.0) bms_v = v;
                if (soc >= 0.0 && soc <= 100.0) bms_soc = soc;
            }

            const uint8_t r203[3] = { 0x22, 0x02, 0x03 };
            bn = isotp_txrx(s, 0x7E4, 0x7EC, r203, 3, bresp, sizeof(bresp), 280);
            if (bn >= 33 && bresp[0] == 0x62 && bresp[1] == 0x02 && bresp[2] == 0x03) {
                const uint8_t *p = bresp + 3;
                int mn = 99999, mx = 0, sum_mv = 0, valid = 0;
                for (int c = 0; c < 12; c++) {
                    int mv = (p[6 + c * 2] << 8) | p[7 + c * 2];
                    if (mv >= 2000 && mv <= 4500) {
                        if (mv < mn) mn = mv;
                        if (mv > mx) mx = mv;
                        sum_mv += mv;
                        valid++;
                    }
                }
                if (valid == 12) {
                    bms_cmin = mn * 0.001;
                    bms_cmax = mx * 0.001;
                    bms_cdelta_mv = mx - mn;
                    if (bms_v < 0) bms_v = sum_mv * 0.001;
                }
            }

            /* 22 02 04 (verified on-car via NTC voltage correlation):
             *   p[4..11]  = 4x int16 BE 48V pack current * 0.1 A (+ = charge, - = discharge)
             *   p[12..15] = 2x int16 BE 48V cell temps (max/min) * 0.1 °C
             *   p[24..25] = uint16 BE SOH * 0.01 % */
            const uint8_t r204[3] = { 0x22, 0x02, 0x04 };
            bn = isotp_txrx(s, 0x7E4, 0x7EC, r204, 3, bresp, sizeof(bresp), 280);
            if (bn >= 29 && bresp[0] == 0x62 && bresp[1] == 0x02 && bresp[2] == 0x04) {
                const uint8_t *p = bresp + 3;
                double asum = 0; int acnt = 0;
                for (int k = 0; k < 4; k++) {
                    int16_t ar = (int16_t)((p[4 + k * 2] << 8) | p[5 + k * 2]);
                    double ca = ar * 0.1;
                    if (ca >= -300.0 && ca <= 300.0) { asum += ca; acnt++; }
                }
                if (acnt > 0) bms_curr_a = asum / acnt;
                int16_t t1 = (int16_t)((p[12] << 8) | p[13]);
                int16_t t2 = (int16_t)((p[14] << 8) | p[15]);
                double tc1 = t1 * 0.1, tc2 = t2 * 0.1;
                if (tc1 >= -40.0 && tc1 <= 90.0 && tc2 >= -40.0 && tc2 <= 90.0) {
                    bms_temp = (tc1 + tc2) * 0.5;
                } else if (tc1 >= -40.0 && tc1 <= 90.0) {
                    bms_temp = tc1;
                }
                double soh = ((uint16_t)((p[24] << 8) | p[25])) * 0.01;
                if (soh >= 50.0 && soh <= 105.0) bms_soh = soh > 100.0 ? 100.0 : soh;
            }
        }
    }

    char tmp[256];
    snprintf(tmp, sizeof(tmp), "%s.tmp", out_path);
    FILE *f = fopen(tmp, "w");
    if (!f) return -1;

    time_t t = time(NULL);
    struct tm tmv;
    localtime_r(&t, &tmv);
    char ts[32];
    strftime(ts, sizeof(ts), "%H:%M:%S", &tmv);

    fprintf(f, "{\"ok\":%d,\"iface\":", (ecm_ok || bms_ok) ? 1 : 0);
    json_str(f, ifname);
    fprintf(f, ",\"time\":");
    json_str(f, ts);
    fprintf(f, ",\"ecm_ok\":%d", ecm_ok);
    if (has_dpf_dp) fprintf(f, ",\"dpf_dp_hpa\":%.1f", dpf_dp_hpa);
    for (int k = 0; k < 4; k++) if (has_egt[k]) fprintf(f, ",\"egt%d\":%.1f", k + 1, egt[k]);
    if (has_regen) {
        fprintf(f, ",\"regen_act\":%d", regen_act);
        if (regen_trig >= 0) fprintf(f, ",\"regen_trig\":%.1f", regen_trig);
        if (regen_avg_km >= 0) fprintf(f, ",\"regen_avg_km\":%.0f", regen_avg_km);
    }
    if (has_exh) fprintf(f, ",\"exh_kgh\":%.1f", exh_kgh);
    if (has_egr) fprintf(f, ",\"egr_pct\":%.1f", egr_pct);
    if (has_maf) fprintf(f, ",\"maf_gs\":%.2f", maf_gs);
    if (has_rail) fprintf(f, ",\"rail_bar\":%.0f", rail_bar);
    if (has_fuelrate) fprintf(f, ",\"fuel_lh\":%.2f", fuel_lh);
    if (has_ecuv) fprintf(f, ",\"ecu_v\":%.2f", ecu_v);
    if (has_boost) fprintf(f, ",\"boost_act\":%.2f,\"boost_cmd\":%.2f", boost_act_bar, boost_cmd_bar);
    fprintf(f, ",\"dct_ok\":%d", dct_ok);
    if (dct_ok) {
        fprintf(f, ",\"dct_k1\":%d,\"dct_k2\":%d", dct_k1_c, dct_k2_c);
        if (dct_tcu_c > -500) fprintf(f, ",\"dct_tcu\":%d", dct_tcu_c);
    }
    fprintf(f, ",\"bms_ok\":%d", bms_ok);
    if (bms_ok) {
        fprintf(f, ",\"bms_tx\":\"0x%03X\"", bms_tx);
        if (bms_soc >= 0) fprintf(f, ",\"bms_soc\":%.1f", bms_soc);
        if (bms_v >= 0) fprintf(f, ",\"bms_v\":%.2f", bms_v);
        if (bms_cmin >= 0) fprintf(f, ",\"bms_cmin\":%.3f,\"bms_cmax\":%.3f,\"bms_cdelta_mv\":%d",
                                   bms_cmin, bms_cmax, bms_cdelta_mv);
        if (bms_temp > -500) fprintf(f, ",\"bms_temp\":%.1f", bms_temp);
        if (bms_curr_a > -9000) {
            fprintf(f, ",\"bms_curr_a\":%.1f", bms_curr_a);
            if (bms_v >= 0) fprintf(f, ",\"bms_kw\":%.2f", (bms_v * bms_curr_a) * 0.001);
        }
        if (bms_soh >= 0) fprintf(f, ",\"bms_soh\":%.1f", bms_soh);
    }
    fprintf(f, "}\n");
    fclose(f);
    int rrc = rename(tmp, out_path);
    if (bms_ok && bms_v >= 0 && bms_curr_a > -9000) {
        FILE *mf = fopen("/tmp/.ndg_mhev48.json.tmp", "w");
        if (mf) {
            fprintf(mf, "{\"ok\":1,\"t\":%lld,\"v\":%.2f,\"a\":%.1f,\"kw\":%.2f",
                    (long long)now_ms(), bms_v, bms_curr_a, (bms_v * bms_curr_a) * 0.001);
            if (bms_soc >= 0) fprintf(mf, ",\"soc\":%.1f", bms_soc);
            if (bms_temp > -500) fprintf(mf, ",\"temp\":%.1f", bms_temp);
            if (bms_soh >= 0) fprintf(mf, ",\"soh\":%.1f", bms_soh);
            fprintf(mf, "}\n");
            fclose(mf);
            (void)rename("/tmp/.ndg_mhev48.json.tmp", "/tmp/.ndg_mhev48.json");
        }
    }
    return rrc;
}

/*
 * Fast (~3 Hz) 48V MHEV Starter-Generator (MHSG) / BMS600PD live power poller for NdgEngine.qml.
 * Auto-exits cleanly within 5 s after NdgEngine.qml stops touching /tmp/.ndg_mhev48.keep, and
 * yields automatically whenever /tmp/.ndg_diag_busy exists (DTC scan/clear/live/probe).
 */
static int do_mhev48_loop(const char *out_path) {
    const char *keep_path = "/tmp/.ndg_mhev48.keep";
    const char *pid_path  = "/tmp/.ndg_mhev48.pid";
    FILE *pf = fopen(pid_path, "w");
    if (pf) { fprintf(pf, "%d\n", (int)getpid()); fclose(pf); }

    double last_v = -1.0, last_soc = -1.0, last_soh = -1.0, last_temp = -999.0;
    int tick = 0, fail_streak = 0;

    while (1) {
        struct stat st;
        if (stat(keep_path, &st) != 0 || (time(NULL) - st.st_mtime) > 5) break;
        if (access("/tmp/.ndg_diag_busy", F_OK) == 0) {
            usleep(400000);
            tick = 0;
            continue;
        }
        int64_t t0 = now_ms();
        uint8_t bresp[128];
        if (tick % 6 == 0) {
            const uint8_t ext[2] = { 0x10, 0x03 };
            int en = isotp_txrx(0, 0x7E4, 0x7EC, ext, 2, bresp, sizeof(bresp), 220);
            if (en < 2 || bresp[0] != 0x50) {
                fail_streak++;
                if (fail_streak >= 6) {
                    char tmp[256];
                    snprintf(tmp, sizeof(tmp), "%s.tmp", out_path);
                    FILE *f = fopen(tmp, "w");
                    if (f) { fprintf(f, "{\"ok\":0,\"t\":%lld}\n", (long long)now_ms()); fclose(f); (void)rename(tmp, out_path); }
                }
                usleep(600000);
                continue;
            }
        }
        /* Poll 22 02 00 every 2nd tick (or until voltage is known) for Pack V & SOC %, and 22 02 04 every tick for fast current A */
        if (last_v < 0 || (tick % 2 == 0)) {
            const uint8_t r200[3] = { 0x22, 0x02, 0x00 };
            int bn = isotp_txrx(0, 0x7E4, 0x7EC, r200, 3, bresp, sizeof(bresp), 220);
            if (bn >= 30 && bresp[0] == 0x62 && bresp[1] == 0x02 && bresp[2] == 0x00) {
                const uint8_t *p = bresp + 3;
                double v = ((uint16_t)((p[8] << 8) | p[9])) * 0.01;
                double soc = ((uint16_t)((p[24] << 8) | p[25])) * 0.01;
                if (v >= 25.0 && v <= 60.0) last_v = v;
                if (soc >= 0.0 && soc <= 100.0) last_soc = soc;
            }
        }
        const uint8_t r204[3] = { 0x22, 0x02, 0x04 };
        int bn = isotp_txrx(0, 0x7E4, 0x7EC, r204, 3, bresp, sizeof(bresp), 220);
        if (bn >= 29 && bresp[0] == 0x62 && bresp[1] == 0x02 && bresp[2] == 0x04) {
            const uint8_t *p = bresp + 3;
            double asum = 0; int acnt = 0;
            for (int k = 0; k < 4; k++) {
                int16_t ar = (int16_t)((p[4 + k * 2] << 8) | p[5 + k * 2]);
                double ca = ar * 0.1;
                if (ca >= -350.0 && ca <= 350.0) { asum += ca; acnt++; }
            }
            int16_t t1 = (int16_t)((p[12] << 8) | p[13]);
            int16_t t2 = (int16_t)((p[14] << 8) | p[15]);
            double tc1 = t1 * 0.1, tc2 = t2 * 0.1;
            if (tc1 >= -40.0 && tc1 <= 90.0 && tc2 >= -40.0 && tc2 <= 90.0) last_temp = (tc1 + tc2) * 0.5;
            else if (tc1 >= -40.0 && tc1 <= 90.0) last_temp = tc1;
            double soh = ((uint16_t)((p[24] << 8) | p[25])) * 0.01;
            if (soh >= 50.0 && soh <= 105.0) last_soh = soh > 100.0 ? 100.0 : soh;

            if (acnt > 0 && last_v >= 25.0) {
                double curr_a = asum / acnt;
                double kw = (last_v * curr_a) * 0.001;
                fail_streak = 0;
                char tmp[256];
                snprintf(tmp, sizeof(tmp), "%s.tmp", out_path);
                FILE *f = fopen(tmp, "w");
                if (f) {
                    fprintf(f, "{\"ok\":1,\"t\":%lld,\"v\":%.2f,\"a\":%.1f,\"kw\":%.2f",
                            (long long)now_ms(), last_v, curr_a, kw);
                    if (last_soc >= 0) fprintf(f, ",\"soc\":%.1f", last_soc);
                    if (last_temp > -500) fprintf(f, ",\"temp\":%.1f", last_temp);
                    if (last_soh >= 0) fprintf(f, ",\"soh\":%.1f", last_soh);
                    fprintf(f, "}\n");
                    fclose(f);
                    (void)rename(tmp, out_path);
                }
            }
        } else {
            tick = -1; /* force 10 03 re-entry on next iteration */
        }
        tick++;
        int64_t elapsed = now_ms() - t0;
        if (elapsed < 320) usleep((useconds_t)((320 - elapsed) * 1000));
    }
    unlink(pid_path);
    return 0;
}

static int do_probe_txt(const char *ifname, const char *out_path) {
    (void)ifname;
    FILE *f = fopen(out_path, "w");
    if (!f) return -1;
    int db_ok = (dbus_init() == 0);
    fprintf(f, "# ndg_diag MICOM VCRM UDS probe v2 (with 7F xx 78 ResponsePending wait)\n");
    fprintf(f, "# dbus=%s\n", g_dbus_err[0] ? g_dbus_err : "uninit");
    if (!db_ok) { fclose(f); return -1; }

    uint8_t raw[512];
    int n;

    /* 0. UDS 0x19 0x02 0xFF DTC read on 0x7E0, 0x7E1, 0x7E4 */
    static const uint32_t dtc_ecus[][2] = { {0x7E0,0x7E8}, {0x7E1,0x7E9}, {0x7E4,0x7EC} };
    for (int i = 0; i < 3; i++) {
        const uint8_t req[3] = { 0x19, 0x02, 0xFF };
        n = vcrm_txrx_raw(dtc_ecus[i][0], dtc_ecus[i][1], req, 3, raw, sizeof(raw), 600);
        fprintf(f, "%03X VCRM 1902FF -> (%dB)", dtc_ecus[i][0], n);
        for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
        fputc('\n', f);
    }
    /* 1. OBD-II supported PID bitmaps on 0x7E0 */
    static const uint8_t bmps[] = { 0x00, 0x20, 0x40, 0x60, 0x80, 0xA0 };
    for (int i = 0; i < (int)sizeof(bmps); i++) {
        uint8_t req[2] = { 0x01, bmps[i] };
        n = vcrm_txrx_raw(0x7E0, 0x7E8, req, 2, raw, sizeof(raw), 350);
        if (n > 0) {
            fprintf(f, "7E0 OBD 01%02X -> (%dB)", bmps[i], n);
            for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
            fputc('\n', f);
        }
    }
    /* 2. Key OBD-II diesel PIDs */
    static const uint8_t dpids[] = { 0x10, 0x23, 0x2F, 0x42, 0x78, 0x79, 0x7A, 0x7B, 0x7C, 0x85, 0x8B, 0x8F, 0x9E };
    for (int i = 0; i < (int)sizeof(dpids); i++) {
        uint8_t req[2] = { 0x01, dpids[i] };
        n = vcrm_txrx_raw(0x7E0, 0x7E8, req, 2, raw, sizeof(raw), 350);
        if (n > 0 && !(n >= 3 && raw[2] == 0x7F)) {
            fprintf(f, "7E0 OBD 01%02X -> (%dB)", dpids[i], n);
            for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
            fputc('\n', f);
        }
    }
    /* 3. Focused 7-DCT TCU (0x7E1 / 954A22D000) UDS 0x22 DID discovery (incl. 10 03 Extended Session) */
    {
        const uint8_t ext[2] = { 0x10, 0x03 };
        n = vcrm_txrx_raw(0x7E1, 0x7E9, ext, 2, raw, sizeof(raw), 300);
        fprintf(f, "7E1 UDS 1003 -> (%dB)", n);
        for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
        fputc('\n', f);

        /* Also check OBD-II Mode 01 on 0x7E1 */
        static const uint8_t tcu_obd[] = { 0x00, 0x20, 0x40 };
        for (int i = 0; i < 3; i++) {
            uint8_t req[2] = { 0x01, tcu_obd[i] };
            n = vcrm_txrx_raw(0x7E1, 0x7E9, req, 2, raw, sizeof(raw), 200);
            if (n > 3 && raw[2] == 0x41) {
                fprintf(f, "7E1 OBD 01%02X -> (%dB)", tcu_obd[i], n);
                for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
                fputc('\n', f);
            }
        }

        static const uint16_t tcu_bases[] = {
            0x01A0, 0x0200, 0x0300, 0x1000, 0x1100, 0x2100, 0x2200,
            0x3000, 0xB000, 0xC000, 0xD000, 0xD100, 0xE000, 0xF400
        };
        for (int b = 0; b < (int)(sizeof(tcu_bases) / sizeof(tcu_bases[0])); b++) {
            int span = (tcu_bases[b] == 0x01A0 || tcu_bases[b] == 0x0200) ? 16 : 10;
            for (int off = 0; off < span; off++) {
                uint16_t did = (uint16_t)(tcu_bases[b] + off);
                uint8_t req[3] = { 0x22, (uint8_t)(did >> 8), (uint8_t)(did & 0xFF) };
                n = vcrm_txrx_raw(0x7E1, 0x7E9, req, 3, raw, sizeof(raw), 160);
                if (n > 3 && raw[2] == 0x62) {
                    fprintf(f, "7E1 UDS 22%04X -> (%dB)", did, n);
                    for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
                    fputc('\n', f);
                }
            }
        }
    }
    /* 4. Focused 1.6 CRDi ECM (0x7E0) UDS 0x22 DID discovery (oil level, DPF soot g, injectors, etc.) */
    {
        static const uint8_t extra_obd[] = { 0x33, 0x43, 0x59, 0x5C, 0x5E, 0x62, 0x63, 0x69, 0x70, 0x8E, 0xA4, 0xA6 };
        for (int i = 0; i < (int)sizeof(extra_obd); i++) {
            uint8_t req[2] = { 0x01, extra_obd[i] };
            n = vcrm_txrx_raw(0x7E0, 0x7E8, req, 2, raw, sizeof(raw), 200);
            if (n > 3 && raw[2] == 0x41) {
                fprintf(f, "7E0 OBD 01%02X -> (%dB)", extra_obd[i], n);
                for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
                fputc('\n', f);
            }
        }

        const uint8_t ext[2] = { 0x10, 0x03 };
        n = vcrm_txrx_raw(0x7E0, 0x7E8, ext, 2, raw, sizeof(raw), 300);
        fprintf(f, "7E0 UDS 1003 -> (%dB)", n);
        for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
        fputc('\n', f);

        static const uint16_t ecm_bases[] = {
            0x0200, 0x0300, 0x0400, 0x1000, 0x2000, 0x2100, 0x2200,
            0xD000, 0xD100, 0xE000, 0xF400
        };
        for (int b = 0; b < (int)(sizeof(ecm_bases) / sizeof(ecm_bases[0])); b++) {
            int span = (ecm_bases[b] == 0x0200) ? 16 : 10;
            for (int off = 0; off < span; off++) {
                uint16_t did = (uint16_t)(ecm_bases[b] + off);
                uint8_t req[3] = { 0x22, (uint8_t)(did >> 8), (uint8_t)(did & 0xFF) };
                n = vcrm_txrx_raw(0x7E0, 0x7E8, req, 3, raw, sizeof(raw), 160);
                if (n > 3 && raw[2] == 0x62) {
                    fprintf(f, "7E0 UDS 22%04X -> (%dB)", did, n);
                    for (int j = 0; j < n; j++) fprintf(f, " %02X", raw[j]);
                    fputc('\n', f);
                }
            }
        }
    }
    fclose(f);
    return 0;
}


int main(int argc, char **argv) {
    if (argc >= 2 && strcmp(argv[1], "--self-test") == 0) {
        return self_test();
    }
    if (argc >= 5 && strcmp(argv[1], "raw") == 0) {
        uint32_t tx = (uint32_t)strtoul(argv[2], NULL, 16);
        uint32_t rx = (uint32_t)strtoul(argv[3], NULL, 16);
        const char *hs = argv[4];
        uint8_t req[32]; int rlen = 0;
        while (hs[0] && hs[1] && rlen < (int)sizeof(req)) {
            char b[3] = { hs[0], hs[1], 0 };
            req[rlen++] = (uint8_t)strtoul(b, NULL, 16);
            hs += 2;
        }
        if (dbus_init() < 0) { fprintf(stderr, "dbus err: %s\n", g_dbus_err); return 1; }
        if (argc >= 6 && strcmp(argv[5], "ext") == 0) {
            uint8_t er[32]; const uint8_t e[2] = { 0x10, 0x03 };
            isotp_txrx(0, tx, rx, e, 2, er, sizeof(er), 250);
        }
        uint8_t resp[256];
        int n = isotp_txrx(0, tx, rx, req, rlen, resp, sizeof(resp), 350);
        printf("%03X %s -> (%dB)", tx, argv[4], n > 0 ? n : 0);
        for (int i = 0; i < n; i++) printf(" %02X", resp[i]);
        printf("\n");
        if (g_dfd >= 0) close(g_dfd);
        return n > 0 ? 0 : 1;
    }
    if (argc < 2 || (strcmp(argv[1], "scan") != 0 && strcmp(argv[1], "clear") != 0
                     && strcmp(argv[1], "live") != 0 && strcmp(argv[1], "probe") != 0
                     && strcmp(argv[1], "mhev48") != 0)) {
        fprintf(stderr, "usage: %s scan|clear|live|mhev48|probe|raw [can1] [out.json] [all|0x7E0]\n", argv[0]);
        return 2;
    }
    const char *mode = argv[1];
    const char *ifname = (argc >= 3 && argv[2][0]) ? argv[2] : "can1";
    const char *out_path = (argc >= 4 && argv[3][0]) ? argv[3] : "/tmp/.ndg_diag.json";
    uint32_t target_tx = 0;
    if (argc >= 5 && strcmp(argv[4], "all") != 0) {
        target_tx = (uint32_t)strtoul(argv[4], NULL, 0);
    }

    if (strcmp(mode, "probe") == 0) {
        const char *pout = (argc >= 4 && argv[3][0]) ? argv[3] : "/tmp/.ndg_uds_probe.txt";
        int rc = do_probe_txt(ifname, pout);
        printf("ndg_diag probe saved to %s\n", pout);
        return rc == 0 ? 0 : 1;
    }

    int ecu_ok[NUM_ECUS];
    int ecu_cnt[NUM_ECUS];
    memset(ecu_ok, 0, sizeof(ecu_ok));
    memset(ecu_cnt, 0, sizeof(ecu_cnt));
    DtcItem dtcs[MAX_DTCS];

    int s = dbus_init();
    if (s < 0) {
        char msg[128];
        snprintf(msg, sizeof(msg), "MICOM D-Bus nicht verfuegbar (%.80s)", g_dbus_err);
        write_result_json(out_path, "micom", mode, msg, ecu_ok, ecu_cnt, dtcs, 0);
        fprintf(stderr, "ndg_diag: %s\n", msg);
        return 1;
    }

    if (strcmp(mode, "mhev48") == 0) {
        const char *mout = (argc >= 4 && argv[3][0]) ? argv[3]
                           : ((argc >= 3 && argv[2][0] && argv[2][0] == '/') ? argv[2] : "/tmp/.ndg_mhev48.json");
        int rc = do_mhev48_loop(mout);
        if (g_dfd >= 0) close(g_dfd);
        return rc;
    }
    if (strcmp(mode, "live") == 0) {
        const char *lout = (argc >= 4 && argv[3][0]) ? argv[3] : "/tmp/.ndg_diag_live.json";
        int rc = do_live_json(0, "micom", lout);
        if (g_dfd >= 0) close(g_dfd);
        return rc == 0 ? 0 : 1;
    }
    if (strcmp(mode, "clear") == 0) {
        do_clear(0, target_tx);
    }
    int ndtcs = do_scan(0, ecu_ok, ecu_cnt, dtcs, MAX_DTCS);
    if (g_dfd >= 0) close(g_dfd);

    write_result_json(out_path, "micom", mode, NULL, ecu_ok, ecu_cnt, dtcs, ndtcs);
    printf("ndg_diag %s via MICOM VCRM: %d DTC(s)\n", mode, ndtcs);
    return 0;
}
