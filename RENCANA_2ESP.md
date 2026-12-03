# Rencana Arsitektur 2 ESP32 - ALIVE System

Status: IMPLEMENTASI DUA SKETCH SELESAI & COMPILE TERVERIFIKASI; uji hardware dua board masih pending.

---

## 1. Pembagian Tugas Hardware

### ESP1 — Sensor Node
Tugas: baca semua sensor, kirim 1x PATCH ke `/sips/sensors.json` tiap 5 detik.

| # | Sensor | Pin | Catatan |
|---|--------|-----|---------|
| 1 | DHT22 (suhu & kelembapan udara) | GPIO 4 | OUT DATA DHT22, library DHT |
| 2 | 7-in-1 Soil (RS485->TTL) | RO=16, DI=17, DE/RE=5 | ModbusMaster, 4800 baud |
| 3 | pH Air (kolam, pin PO modul pH) | GPIO 34 (ADC1) | Analog input-only, aman saat Wi-Fi aktif -> `/sips/sensors/water/ph` |
| 4 | LDR (cahaya) | GPIO 32 (ADC1) | Analog, kirim nilai intensitas (0-4095) |

ESP1 TIDAK mengontrol aktuator apapun. Hanya kirim data.

### ESP2 — Actuator Node
Tugas: baca Firebase (`/master`, `/sips/sensors`, `/sips/actuators`), kontrol aktuator.
Semua relay Active LOW (sama seperti sebelumnya).

| # | Aktuator / Input | Tipe | Pin | Catatan |
|---|------------------|------|-----|---------|
| 1 | Water Pump (penyiraman) | Relay ON/OFF | GPIO 18 | AUTO: ikut soil moisture histeresis |
| 2 | Mist Maker / Pump | Relay ON/OFF | GPIO 19 | AUTO: ikut air humidity histeresis |
| 3 | Solenoid Pengisian Air | Relay ON/OFF | GPIO 17 | MANUAL ONLY (dari App/RPi) |
| 4 | Drainase Buka | Relay A (OPEN) | GPIO 5 | MANUAL ONLY, interlock dengan GPIO 21 |
| 5 | Drainase Tutup | Relay B (CLOSE) | GPIO 21 | MANUAL ONLY, interlock dengan GPIO 5 |
| 6 | Limit Switch A (tertutup penuh) | Input `INPUT_PULLUP` | GPIO 13 | Wired NO ke GND, aktif = LOW |
| 7 | Limit Switch B (terbuka penuh) | Input `INPUT_PULLUP` | GPIO 12 | Wired NO ke GND, aktif = LOW (catatan: GPIO 12 strapping pin, jangan pasang pull-up eksternal ke 3.3V) |

---

## 2. Logika Drainase (Motor DC 12V)

### Hardware
- Relay A: putar motor arah BUKA
- Relay B: putar motor arah TUTUP
- Limit Switch A: posisi TERTUTUP penuh (wired NO, INPUT_PULLUP, aktif = LOW saat ditekan)
- Limit Switch B: posisi TERBUKA penuh (wired NO, INPUT_PULLUP, aktif = LOW saat ditekan)

### State Machine

```
                  cmd=OPEN              LS_B tertekan
  [CLOSED] ───────────────> [OPENING] ──────────────> [OPEN]
     ^                                                   |
     |           LS_A tertekan              cmd=CLOSE    |
     +──────── [CLOSING] <───────────────────────────────+

  [UNKNOWN] = boot awal / tidak ada LS tertekan -> diam, tunggu perintah
```

State: UNKNOWN, CLOSED, OPENING, OPEN, CLOSING, ERROR

### Alur
1. **BUKA**: cmd "open" diterima -> cek bukan sedang OPENING/CLOSING -> Relay A ON, mulai timer.
   Motor jalan sampai Limit Switch B tertekan -> Relay A OFF -> state = OPEN.
2. **TUTUP**: cmd "close" diterima -> cek bukan sedang OPENING/CLOSING -> Relay B ON, mulai timer.
   Motor jalan sampai Limit Switch A tertekan -> Relay B OFF -> state = CLOSED.
3. **TIMEOUT**: jika motor jalan > 10 detik tanpa limit switch -> KEDUA relay OFF -> state = ERROR.
4. **INTERLOCK**: Relay A & B tidak boleh ON bersamaan. Jeda dead-time 150ms saat balik arah.
5. **BOOT**: state = UNKNOWN. Cek limit switch:
   - LS_A tertekan -> state = CLOSED
   - LS_B tertekan -> state = OPEN
   - Tidak ada -> state = UNKNOWN, diam tunggu perintah dari App/RPi.

### Firebase Path Drainase
- `/sips/actuators/drain_cmd` : "open" / "close" / "stop" (perintah dari App/RPi, ESP2 baca & eksekusi)
- `/sips/actuators/drain_state` : "unknown" / "closed" / "opening" / "open" / "closing" / "error" (ESP2 tulis, App baca)

---

## 3. Mode Master (/master)

### master = true (AUTO)
- Water Pump: ikut histeresis soil moisture (ON < 60%, OFF >= 80%)
- Mist Pump: ikut histeresis air humidity (ON < 70%, OFF >= 80%)
- Isi Air: TIDAK ADA AUTO, tombol di App/RPi saja
- Drainase: TIDAK ADA AUTO, tombol di App/RPi saja

### master = false (MANUAL)
- Semua aktuator 100% dikendalikan dari App/RPi via Firebase `/sips/actuators/*`
- ESP2 baca nilai boolean/string dari Firebase dan terapkan ke relay

---

## 4. Fail-Safe ESP2

| Kondisi | Aksi |
|---------|------|
| WiFi/Firebase putus > 30 detik (mode AUTO) | Matikan Water Pump & Mist Pump. Isi Air & Drainase tetap di posisi terakhir (solenoid tutup = aman, motor diam = aman). |
| WiFi pulih + data sensor valid + kondisi masih butuh air | Pompa jalan lagi otomatis sesuai histeresis |
| Drainase motor > 10 detik tanpa limit switch | Kedua relay OFF, state = ERROR, upload ke Firebase |

---

## 5. Firebase RTDB Struktur (Rencana Baru)

```
/master : true/false

/sips/sensors/air        : { temperature, humidity }
/sips/sensors/soil       : { moisture, temperature, ec, ph, nitrogen, phosphorus, potassium }
/sips/sensors/water      : { ph }
/sips/sensors/light      : { intensity }    <-- BARU (LDR)

/sips/actuators/water_pump  : true/false
/sips/actuators/mist_pump   : true/false
/sips/actuators/fill_valve  : true/false     <-- BARU (solenoid isi air)
/sips/actuators/drain_cmd   : "open"/"close"/"stop"  <-- BARU (perintah drainase)
/sips/actuators/drain_state : "unknown"/"closed"/"opening"/"open"/"closing"/"error"  <-- BARU (status drainase, ditulis ESP2)
```

---

## 6. Dampak ke Komponen Lain (Untuk Dikerjakan)

### ESP1 Firmware (baru)
- [x] Sketch baru: sensor-only, kirim 1x PATCH `/sips/sensors.json` tiap 5 detik (compile lulus; uji board pending)
- [x] LDR analog read (GPIO 32) + averaging -> `/sips/sensors/light/intensity`
- [x] DHT22 (GPIO 4) -> `/sips/sensors/air/{temperature,humidity}`
- [x] pH Air (pin PO, GPIO 34 ADC1) -> `/sips/sensors/water/ph` (compile lulus; kalibrasi pH hardware pending)
- [x] Soil 7-in-1 RS485 (RO=16, DI=17, DE/RE=5) -> `/sips/sensors/soil/*`
- [x] Non-blocking WiFi, TLS/HTTP client reuse, fail counter/reconnect handling

### ESP2 Firmware (baru)
- [x] Sketch actuator-only (compile lulus; uji board pending)
- [x] Baca /master, /sips/sensors, /sips/actuators tiap 3 detik
- [x] Mode AUTO: baca /sips/sensors, histeresis Water Pump (GPIO 18) & Mist Maker (GPIO 19)
- [x] Mode MANUAL: baca /sips/actuators, terapkan semua relay active LOW
- [x] Drainase state machine (Relay A=GPIO 5, Relay B=GPIO 21, LS A=GPIO 13, LS B=GPIO 12, timeout 10s, interlock/dead-time 150ms)
- [x] Isi Air solenoid relay (GPIO 17, manual only)
- [x] Fail-safe: matikan pompa jika WiFi putus > 30s
- [x] Upload drain_state ke Firebase saat berubah

### Flutter App
- [ ] Tampilkan sensor LDR (cahaya)
- [ ] Tombol kontrol Isi Air (solenoid)
- [ ] Tombol kontrol Drainase (BUKA/TUTUP) + tampilkan status (UNKNOWN/CLOSED/OPEN/OPENING/CLOSING/ERROR)
- [ ] Tampilkan fail-safe status jika ESP2 offline

### RPi Backend (saat RPi menyala)
- [ ] Update intent voice untuk Isi Air & Drainase
- [ ] Baca sensor LDR dari Firebase
- [ ] Baca drain_state untuk feedback suara

---

## 7. Pertanyaan Terbuka (Tersisa)

1. LDR perlu threshold tertentu untuk notifikasi (misal "terlalu gelap") atau cukup kirim raw value saja?
2. Isi Air (solenoid) ada safety timeout juga (auto tutup setelah X menit) atau murni manual sampai user matikan?
3. Sensor ketinggian air di kolam ada rencana ditambah terpisah nanti, atau cukup manual isi air?

---

## 8. Konfirmasi yang Sudah Dijawab

1. LDR -> Analog (GPIO 32), kirim nilai intensitas. DONE
2. Relay ESP2 -> Active LOW, sama seperti sebelumnya. DONE
3. Limit Switch -> NO + INPUT_PULLUP (LS A=GPIO 13, LS B=GPIO 12). Timeout drainase = 10 detik. DONE
4. Boot drainase -> UNKNOWN dulu, diam tunggu perintah. DONE
5. Isi Air (GPIO 17) & Drainase (GPIO 5 & 21) -> MANUAL ONLY. Water/Mist Pump (GPIO 18 & 19) -> AUTO ikut sensor jika master=true. DONE
6. Fail-safe -> Matikan pompa saat WiFi putus > 30s. Jalan lagi otomatis saat data valid & masih butuh. DONE
7. Pin assignment ESP1 & ESP2 -> sudah ditetapkan. DONE
8. GPIO 34 ESP1 (pin PO) -> dikonfirmasi sebagai **pH Air** (`/sips/sensors/water/ph`). DONE
