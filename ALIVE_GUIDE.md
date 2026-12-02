# ALIVE — Panduan Cara Kerja Proyek (Project Bookmark)

**ALIVE** (*Aquaponics Life Intelligence & Vegetation Expression*) adalah sistem monitoring dan otomasi tanaman berbasis IoT dengan 3 komponen utama yang saling terhubung melalui **Firebase Realtime Database (RTDB)**.

> **Catatan penamaan historis:** Proyek ini awalnya bernama **SIPS / SMILE**. Karena itu beberapa path lama masih dipertahankan agar kompatibel: root database `/sips`, nama repo Flutter `lino_plantsystem`, dan nama service Raspberry Pi `smile-display.service`.

---

## 1. Arsitektur Besar Sistem

```text
+-----------------------+        Wi-Fi / HTTPS         +----------------------------------+
|   ESP32 Controller    | <--------------------------> |   Firebase Realtime Database     |
|  (Sensor & Relay)     |   PATCH sensors / GET/PATCH  |  linoplantsys-default-rtdb       |
+-----------------------+   actuators & /master        |  .asia-southeast1                |
                                                       +----------------------------------+
                                                          ^                            ^
                                  Stream Realtime (SDK)   |                            | REST API (requests)
                                                          v                            v
                                             +-----------------------+    +-------------------------+
                                             |   Flutter Mobile App  |    |   Raspberry Pi Backend  |
                                             |   (Android / HP)      |    |   (LCD 7" + Voice AI)   |
                                             +-----------------------+    +-------------------------+
```

Semua komponen berkomunikasi secara **asinkron melalui Firebase RTDB** — tidak ada koneksi langsung antar perangkat (ESP32 ↔ RPi ↔ HP).

---

## 2. Struktur Data Firebase RTDB

**URL:** `https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app`

```json
{
  "master": true,
  "sips": {
    "sensors": {
      "air": {
        "temperature": 27.5,
        "humidity": 72.0
      },
      "soil": {
        "moisture": 68.5,
        "temperature": 26.2,
        "ec": 420,
        "ph": 6.5,
        "nitrogen": 35,
        "phosphorus": 40,
        "potassium": 45
      },
      "water": {
        "ph": 7.0
      }
    },
    "actuators": {
      "mist_pump": false,
      "water_pump": false
    },
    "schedules": {
      "sch_1": {
        "id": "sch_1",
        "name": "Siram Pagi",
        "time": "07:00",
        "target": "Water Pump",
        "durationSeconds": 15,
        "frequency": "Setiap Hari",
        "isEnabled": true
      }
    }
  }
}
```

### Arti `/master`:
- `true` (**AUTO**): ESP32 menjalankan penyiraman otomatis berdasarkan threshold sensor, dan Raspberry Pi menjalankan jadwal dari `/sips/schedules`.
- `false` (**MANUAL**): ESP32 berhenti mengontrol pompa secara otomatis, lalu membaca `/sips/actuators` setiap 3 detik untuk mengikuti tombol dari Flutter App atau layar Raspberry Pi.

---

## 3. Detail Tiap Komponen

### A. ESP32 Firmware (Hardware & Sensor)
- **Lokasi file:** `D:\Arfalindo\lino_plantsystem\firmware_esp32_alive\firmware_esp32_alive.ino`
- **Konfigurasi rahasia:** Salin `secrets.h.example` menjadi `secrets.h` (berisi `WIFI_SSID`, `WIFI_PASSWORD`, `DATABASE_URL`). File `secrets.h` masuk `.gitignore`.
- **Hardware & Pin:**
  - **DHT22 (Pin 4):** Baca suhu & kelembapan udara setiap **2.5 detik**.
  - **RS485 Soil Sensor 7-in-1 (`RX=16, TX=17, DE/RE=5`, Baud `4800`, Slave ID `1`):** Baca moisture, suhu tanah, EC, pH tanah, N, P, K via Modbus setiap **10 detik**.
  - **Analog Water pH Sensor (Pin 35 / ADC1):** Baca pH air setiap **5 detik**.
  - **Relay Active-LOW (`LOW = ON`, `HIGH = OFF`):**
    - `MIST_PUMP_PIN = 18`
    - `WATER_PUMP_PIN = 19`
- **Logika Otomatis (saat `/master == true`):**
  - **Mist Pump:** ON jika `airHumidity < 70.0%`, OFF jika `>= 80.0%` (hysteresis).
  - **Water Pump:** ON jika `soilMoisture < 60.0%`, OFF jika `>= 80.0%` (hysteresis).
- **Optimasi & Ketahanan:**
  - Data `air`, `soil`, dan `water` digabung dalam **1x `PATCH /sips/sensors.json`** tiap 5 detik.
  - Status pompa hanya di-upload ke Firebase saat nilainya berubah (anti-spam).
  - Reconnect Wi-Fi non-blocking (tiap 15 detik, timeout 8 detik) sehingga auto-watering tetap jalan meskipun Wi-Fi mati.

---

### B. Flutter Mobile App
- **Lokasi:** `D:\Arfalindo\lino_plantsystem\lib\`
- **Alur Aplikasi:** `main.dart` → `loadingscreen.dart` / `loginscreen.dart` → `MainPage` (5 tab navigasi bawah).
- **File Penting:**
  - `firebase_config.dart` & `firebase_service.dart`: Koneksi stream realtime ke `/sips/sensors`, `/sips/actuators`, `/sips/schedules`, dan `/master`. Parser `SensorData.fromMap()` mendukung struktur nested ESP32 maupun flat.
  - `main.dart` (Tab Dashboard): Menampilkan data sensor live, status pompa, dan ekspresi mood tanaman berdasarkan `soilMoisture`:
    - `> 70%` → **Happy**
    - `30% - 70%` → **Crying**
    - `< 30%` → **Angry**
  - `ai_chat_page.dart` + `gemini_service.dart` + `voice_service.dart` (Tab AI Chat): Asisten chat & suara berbasis Gemini (`gemini-2.5-flash`). Mendukung context sensor real-time serta aksi otomatis lewat tag:
    - `[ACTION_ADD_NOTE:{...}]` → tambah catatan otomatis ke tab Notes.
    - `[ACTION_ADD_SCHEDULE:{...}]` → tambah jadwal otomatis ke tab Schedule & Firebase.
  - `schedule_page.dart` (Tab Schedule): Membuat, mengaktifkan/mematikan, dan menghapus jadwal penyiraman di `/sips/schedules`.
  - `notes_page.dart` (Tab Notes): Catatan perawatan tanaman (penyiraman, pupuk/vitamin, observasi).
  - `profile_page.dart` (Tab Profile):
    - Toggle **Master Control** (`AUTO` / `MANUAL`).
    - Kontrol manual pompa (saat mode `MANUAL`).
    - Pengaturan **Gemini API Key** & pilihan model (disimpan lokal di `SharedPreferences`).

---

### C. Raspberry Pi Backend & LCD Display
- **Host:** `pi@192.168.111.156` (`lino-pi`, SSH key auth)
- **Direktori:** `/home/pi/Desktop/plantsystem_backend`
- **Autostart:** Dikelola oleh systemd service `smile-display.service` (`/etc/systemd/system/smile-display.service`), yang menjalankan `run_all.sh` saat boot di `DISPLAY=:0`.

`run_all.sh` menjalankan 2 proses Python secara bersamaan:

1. **Display Ekspresi (`display_ekspresi_pygame.py`)** — menggunakan `/usr/bin/python3`
   - Layar sentuh Waveshare 7" (`1024x600`, 30 FPS).
   - Menampilkan wajah animasi prosedural dengan 3 kondisi: **Normal** (hijau), **Menyimpang** (biru), **Kritis** (merah).
   - Mulut animasi bergerak otomatis saat AI berbicara (membaca file flag `/tmp/smile_talking`).
   - Menu hamburger: kontrol manual pompa, **Masking Ekspresi** (paksa ekspresi untuk demo), **Master Control**, toggle **Mic AI**, **Log Asisten AI**, dan Logout.

2. **Voice Assistant & Schedule Runner (`assistant_ai.py`)** — menggunakan `.venv/bin/python3`
   - **Alur Suara:** Mic USB (`sounddevice` VAD 44.1kHz) → Google Speech Recognition → `intent.py` → respons suara via `edge-tts` (`id-ID-GadisNeural`) → speaker USB.
   - **Intent Router (`intent.py`):** Menangani perintah lokal tanpa buang kuota LLM (cek status sensor, nyalakan/matikan pompa air/kabut, FAQ perawatan offline), dan meneruskan obrolan bebas ke Gemini (`llm_client.py` dengan rotasi multi API key dari `.env`).
   - **Schedule Runner (`schedule_loop`):** Setiap 20 detik memeriksa `/sips/schedules`. Jika `/master == true` dan waktu cocok (`HH:MM`), pompa target dinyalakan selama `durationSeconds` (batas aman 1–120 detik) lalu dimatikan otomatis.

---

## 4. Panduan Cepat Anggota Baru

### Menjalankan & Build Flutter App
```bash
cd D:\Arfalindo\lino_plantsystem
flutter pub get
flutter run
```
*Catatan:* Pastikan file `android/app/google-services.json` tersedia. Untuk fitur AI Chat, masukkan Gemini API Key di tab **Profile** di dalam aplikasi.

### Upload Firmware ESP32
1. Buka `D:\Arfalindo\lino_plantsystem\firmware_esp32_alive\firmware_esp32_alive.ino` di Arduino IDE.
2. Salin `secrets.h.example` menjadi `secrets.h`, lalu isi Wi-Fi dan URL Firebase.
3. Pastikan library `DHT sensor library` dan `ModbusMaster` terpasang, lalu pilih board ESP32 dan Upload.

### Akses & Debug Raspberry Pi
```bash
# Masuk ke Raspberry Pi
ssh pi@192.168.111.156

# Cek status service autostart
sudo systemctl status smile-display.service

# Restart display + voice assistant
sudo systemctl restart smile-display.service

# Lihat log realtime jika ada error
tail -f /tmp/display.log
tail -f /tmp/assistant.log
```
