# Changelog

All notable changes to the ALIVE Plant System project will be documented in this file.

## [2026-12-08] - [rpi] Perbaiki routing pertanyaan juri/OOD, akurasi prompt sistem ALIVE, dan streaming TTS
- `rpi_backend/intent.py`: pisahkan pertanyaan (`is_question`) agar kalimat seperti *"kapan pompa air menyala?"*, *"apa fungsi solenoid & drainase?"*, dan *"boleh siram pakai kopi?"* selalu masuk ke AI (tidak memicu `actuator`/`drain_status`/`sensor`), serta hapus `"pompa"` dari `ACTUATOR_QUERY_WORDS`.
- `rpi_backend/llm_client.py`: perbarui `SYSTEM_PROMPT` dengan fakta arsitektur ALIVE yang akurat (dual ESP32 + RPi, AUTO 60/80% & 60/70%, Solenoid Manual Only, Drainase manual motor DC + limit switch, mode offline lokal) dan naikkan `max_tokens` ke `220` agar kalimat tidak terpotong.
- `rpi_backend/assistant_ai.py`: ubah `speak()` ke streaming pipe `edge_tts` -> `ffmpeg` -> `aplay` via `os.pipe()` tanpa file temp disk untuk memangkas delay suara.
- Verifikasi: `python3 setup.py --role rpi --verify`, tes 7 pertanyaan juri/OOD + streaming `speak()` di RPi (`100.66.206.83`) lulus bersih.

## [2026-12-08] - [rpi] Longgarkan intent sensor & tambah keyword water/mist pump
- `rpi_backend/intent.py`: tambah `water pump`/`waterpump`, `mist pump`/`mistpump`/`kabut`, dan `fill valve` ke keyword aktuator serta prioritaskan routing aktuator sebelum sensor; tambahkan `ADVICE_WORDS` agar pertanyaan saran/cara tentang kelembapan/suhu/pH diteruskan ke AI (bukan dijawab template pembacaan sensor).
- Verifikasi: `python3 setup.py --role rpi --verify`, assert test `route_intent`, dan deploy ke RPi (`100.66.206.83`) lulus.

## [2026-12-08] - [rpi] Hold-to-Talk tombol mic lingkaran, fix sentuh hamburger, log ticker 1 baris & wrap modal log
- `rpi_backend/assistant_ai.py`: ubah ke mode Hold-to-Talk (`HOLD_FLAG = /tmp/smile_talk_hold`), hapus deteksi suara/hening VAD & ucapan `"Siap mendengarkan."`, rekam hanya selama tombol mic ditahan.
- `rpi_backend/display_ekspresi_pygame.py`: ganti tombol `Bicara` dengan tombol mic lingkaran di kanan bawah (tahan untuk bicara, lepas untuk proses), perbaiki bug double-event sentuh layar (`ev.touch`) & perbesar hit-box hamburger (`inflate(28, 28)`), tambah 1 baris log terbaru di bawah layar, serta wrap baris panjang di modal Log AI (`textwrap.wrap`).
- Verifikasi: `python3 setup.py --role rpi --verify` lulus.

## [2026-12-08] - [flutter] Rapikan kartu aktuator Schedule (hapus GPIO, Solenoid Manual Only, Drainase ON=CLOSE)
- `lib/schedule_page.dart`: hapus semua label `GPIO` di Water Pump, Mist Pump, Solenoid Isi Air, dan Drainase Motor DC; pertahankan hanya `Manual Only` pada Solenoid Isi Air; ubah switch Drainase Motor DC agar `ON = close` dan `OFF = open`, hapus teks `MATI (TUTUP / OFF)`, dan tampilkan pill `OPEN` / `CLOSE` (atau `ERROR`).
- Verifikasi: `python3 setup.py --role flutter --verify` (`flutter analyze --no-fatal-infos` & `flutter test`) lulus 0 error.

## [2026-12-08] - [flutter] Cegah overflow UI lintas ukuran layar HP & font sistem
- `lib/main.dart`: clamp `MediaQuery.textScaler` (`0.85..1.1`) di `MaterialApp.builder` agar label `NavigationBar` (`Dashboard`, dll.) dan card tidak terpotong/overflow di HP berlayar kecil atau font sistem besar.
- `lib/schedule_page.dart`: bungkus judul `Jadwal Penyiraman Otomatis` & `Drainase Motor DC` dengan `Expanded`, serta ubah baris waktu+durasi kartu jadwal ke `Wrap`.
- Verifikasi: `python3 setup.py --role flutter --verify` (`flutter analyze --no-fatal-infos` & `flutter test`) lulus 0 error.

## [2026-12-08] - [rpi] Migrasi 9router, Push-to-Talk LCD, mapping AUTO ALIVE, dan preview HTML
- `rpi_backend/llm_client.py`, `rpi_backend/assistant_ai.py`, `rpi_backend/intent.py`, `rpi_backend/.env.example`: migrasi LLM dari Gemini ke OpenAI-compatible 9router (`LLM_BASE_URL`, `LLM_MODEL`, `LLM_API_KEY`), longgarkan prompt/hapus jawaban template `local_answer()` dengan tetap menolak pertanyaan nyeleneh, ubah voice assistant ke Push-to-Talk via `/tmp/smile_talk_trigger` (jeda hening 2 detik), serta tambah jeda 10 detik antar perintah buka/tutup solenoid isi air & drainase.
- `rpi_backend/display_ekspresi_pygame.py`: sesuaikan mapping ekspresi Mode AUTO ALIVE (`sm < 60%`, `h < 60%`) dengan highlight merah pada sensor pemicu, geser posisi tombol hamburger ke `(40, 32)`, tambah tombol Push-to-Talk di kanan bawah, serta delay 10 detik buka/tutup `fill_valve` & `drain_cmd`.
- `rpi_backend/run_all.sh`: jalankan `9router --no-browser --skip-update -p 20128` otomatis saat boot bersama display & assistant.
- `rpi_backend/preview_ekspresi.html`: tambah preview HTML interaktif lengkap (4 mood, input sensor custom, menu hamburger, tombol Push-to-Talk).
- Verifikasi: `python3 setup.py --role rpi --verify`, tes live `9router` + Push-to-Talk + mapping di RPi (`smile-display.service` active) lulus.

## [2026-12-05] - [esp32] ESP1: LCD I2C 16x2, auto-detect baud Modbus, dan pembacaan 4 register soil sensor
- `firmware_esp32_alive/firmware_esp32_alive.ino` (ESP1): tambah LCD I2C 16x2 (SDA GPIO 21, SCL GPIO 22, alamat 0x27) dengan 2 halaman berputar tiap 2 detik (halaman 1 moisture + suhu tanah, halaman 2 pH tanah) dan layar `SOIL ERROR!` bila Modbus gagal; baca register Modbus dipangkas ke 4 word (0x0000 moisture, 0x0001 suhu, 0x0002 EC, 0x0003 pH) karena modul RS485 yang dipakai hanya menyediakan 4 register; tambah auto-detect baudrate Serial2 4800/9600 saat error Modbus sampai berhasil (lalu dikunci), `SOIL_PH_OFFSET = 1.8` untuk kalibrasi pH tanah (rentang 6.8-7.0), interval baca soil 5s -> 2s, dan jeda pre/postTransmission RS485 100us -> 150us.
- `firmware_esp32_alive/platformio.ini`: tambah `marcoschwartz/LiquidCrystal_I2C @ ^1.1.4` agar build ESP1 tetap reproducible dari repo.
- Kontrak RTDB berubah (perlu tindak lanjut Flutter/RPi): PATCH `/sips/sensors` kini hanya memuat `soil/{moisture,temperature,ph}`; `soil/ec`, `soil/nitrogen`, `soil/phosphorus`, `soil/potassium` tidak lagi dikirim sehingga nilai lama berpotensi tertinggal di RTDB. Catatan sudah ditambahkan di `HERMES.md` bagian 3. Key lain (`/master`, `/sips/actuators`, `/sips/schedules`, `air/*`, `water/ph`, `light/intensity`) tidak berubah.
- Verifikasi: `python3 setup.py --role esp32 --verify` OK, 5 contract tests lulus, `pio run` [SUCCESS] ESP1 (Flash 88.9%, RAM 15.6%) dan ESP2 (Flash 85.6%, RAM 15.0%). Uji LCD/pH di board fisik belum dilakukan.

## [2026-12-04] - [esp32] Tambah project PlatformIO per sketch, ignore artefak build, dan simulator aktuator ESP2
- `firmware_esp32_alive/platformio.ini` + `firmware_esp32_alive/.gitignore`: jadikan ESP1 sensor node project PlatformIO mandiri (`src_dir = .`, `esp32dev`, `adafruit/DHT sensor library`, `4-20ma/ModbusMaster`) sehingga build bisa direproduksi langsung dari repo tanpa project scratch di luar repo.
- `esp_linoplantsystem/firmware_esp32_sips/platformio.ini` + `.gitignore`: sama untuk ESP2 actuator node (framework Arduino, tanpa lib eksternal).
- `.gitignore` root: ignore `**/.pio/` dan `**/compile_commands.json` agar artefak build/IntelliSense PlatformIO tidak masuk repo.
- `esp_linoplantsystem/tools/actuator_dummy_sim.py`: tambahkan simulator RTDB ESP2 (poller `/master`, `/sips/sensors`, `/sips/actuators`, hysteresis AUTO 60/80% kelembapan tanah dan 70/80% RH, edge-trigger `drain_cmd`, PATCH `water_pump`/`mist_pump`/`drain_state`) untuk uji APK/Firebase sebelum board di-flash.
- Verifikasi: `python3 setup.py --role esp32 --verify` OK, 5 contract tests lulus, dan `pio run` [SUCCESS] untuk ESP1 (Flash 85.8%, RAM 15.1%) serta ESP2 (Flash 85.6%, RAM 15.0%). Kontrak Firebase RTDB (`/master`, `/sips/sensors`, `/sips/actuators`, `/sips/schedules`) tidak berubah. Uji hardware relay/limit switch tetap perlu di board.

## [2026-12-04] - [rpi] Optimasi render teks Pygame dan fallback status sensor kosong
- `rpi_backend/display_ekspresi_pygame.py`: cegah alarm palsu `Kritis` saat `/sips/sensors` masih kosong (tampil `Menunggu Data Sensor ESP32...`), serta cache surface font untuk pill `ONLINE`/`OFFLINE`, teks status, dan panel 6 sensor agar CPU RPi tidak render font ulang tiap frame.
- Verifikasi: `python3 setup.py --role rpi --verify`, `py_compile`, dan `bash -n run_all.sh` lulus.

## [2026-12-04] - [rpi] Status koneksi Firebase display, log error throttled, dan hapus file legacy
- `rpi_backend/display_ekspresi_pygame.py`: tambah status koneksi Firebase (pill `ONLINE`/`OFFLINE` di kanan atas, peringatan jika koneksi terputus >10 detik atau gagal sejak awal), log error dicetak per 30 detik saja, dan helper `_bg_call` agar penulisan aktuator tidak melempar exception diam-diam.
- Hapus file legacy `rpi_backend/assistant_ai_final.py` yang tidak dipakai `run_all.sh` dan referensi kode sudah tidak ada.
- Verifikasi: `python3 setup.py --role rpi --verify`, `py_compile`, dan `bash -n run_all.sh` lulus.

## [2026-12-04] - [esp32] ESP2: Semua relay Active LOW, debounce limit switch, pemulihan state drain, monitor actuator, dan perbaikan pump manual

- `esp_linoplantsystem/firmware_esp32_sips/firmware_esp32_sips.ino` (ESP2): samakan polaritas relay Fill Valve ke **Active LOW** (`FILL_RELAY_ON`/`FILL_RELAY_OFF`) sehingga semua relay (pompa, solenoid isi, drain) konsisten Active LOW; inisialisasi pin memakai konstanta yang sama agar tidak ada state salah saat boot.
- `applyManualControls()` membaca `water_pump` dan `mist_pump` sebelum menerapkan, sehingga satu pembaruan JSON tidak menimpa state pompa yang lain. Tambah log `Firebase Raw` (JSON actuator terakhir) di monitor, dan hapus guard `drainCommandInitialized` agar command drain dari payload dipakai apa adanya (termasuk setelah boot).
- Tambah debounce baca limit switch (`isLimitActive`): 5 sampel, ambil bila >=4 LOW, agar noise pembacaan tidak memicu perpindahan arah drain.
- Perbaiki pemulihan drain dari `DRAIN_ERROR`: `requestDrainDirection()` dan state machine tetap bisa dipanggil ulang setelah error (dua limit aktif tetap hardware error), termasuk saat limit target sudah aktif untuk memastikan posisi benar.
- Tambah `printActuatorMonitor()` (dipanggil tiap siklus Firebase 3 detik) yang menampilkan mode, status pompa, fill valve, status/drain relay + command terakhir, dan kedua limit switch.
- Verifikasi: `pio run -e esp32dev` lulus untuk ESP1 (`firmware_esp32_alive/`) dan ESP2 (`firmware_esp32_sips/`); 5 contract tests lulus. Kontrak Firebase RTDB (`/master`, `/sips/sensors`, `/sips/actuators`, `/sips/schedules`) tidak berubah. Uji hardware relay/limit switch masih perlu dilakukan di board.


## [2026-12-04] - [rpi] Upgrade thread-safety, intent suara (master/stop_all/LDR), dan display Pygame
- `rpi_backend/firebase_client.py`: pakai `threading.local()` untuk `requests.Session` agar aman multi-thread, serta tambah `stop_all_actuators()`.
- `rpi_backend/intent.py` & `rpi_backend/assistant_ai.py`: tambah intent suara `master` (`AUTO`/`MANUAL`/`cek mode`), `stop_all`, keyword sensor `cahaya`/`ldr`/`ph air`/`ec`/`npk`, update jawaban daftar sensor, serta cek mode `master` tiap 5 detik di `_run_pump_timed()`.
- `rpi_backend/display_ekspresi_pygame.py`: gabung GET `sensors`+`actuators` ke `/sips`, masukkan seluruh update state ke `self.lock`, sertakan `wph` & `drain_state == 'error'` ke kalkulasi mood, rapikan tombol modal Masking, dan pakai `SRCALPHA` `dim_overlay`.
- Verifikasi: `python3 setup.py --role rpi --verify`, `py_compile`, `bash -n run_all.sh`, dan assert test `intent.py`/`firebase_client.py` lulus.

## [2026-12-04] - [flutter/rpi] Optimasi RTDB REST fallback Flutter, UI loading/schedule, dan latency Voice Assistant RPi
- `lib/firebase_service.dart`, `lib/firebase_config.dart`, `lib/main.dart`: tambah `keepSynced(true)` dan `fetchSnapshotRest()` sebagai fallback cepat sebelum WebSocket RTDB terhubung, serta sinkronisasi `drainCmd`.
- `lib/loadingscreen.dart`, `lib/loginscreen.dart`, `lib/schedule_page.dart`: perhalus animasi loading, transisi login, dan tampilan halaman jadwal.
- `rpi_backend/assistant_ai.py`, `rpi_backend/llm_client.py`, `rpi_backend/display_ekspresi_pygame.py`: turunkan latency voice assistant (`SAMPLE_RATE=16000`, `SILENCE_TIMEOUT_SEC=0.55`, `edge_tts` in-process, `max_output_tokens=120`, `thinking_budget=0`) dan perbarui display Pygame.
- Verifikasi: `flutter analyze --no-fatal-infos && flutter test` lulus (0 error); `python3 -m py_compile rpi_backend/*.py && bash -n rpi_backend/run_all.sh` lulus.

## [2026-12-03] - [esp32] Rapikan Serial Monitor ESP1 dan verifikasi integrasi RTDB dengan APK
- `firmware_esp32_alive/firmware_esp32_alive.ino` (ESP1): tambah log IP Wi-Fi saat terhubung, log pembacaan per sensor, serta fungsi `printSensorSummary(bool patchOk)` agar output Serial Monitor tiap 5 detik rapi dan mudah dibaca.
- Verifikasi: `python3 setup.py --role esp32 --verify` lulus; 5 contract tests lulus; kedua sketch lolos compile `arduino-cli` (`esp32:esp32:esp32`); kontrak RTDB `/master` & `/sips/*` teruji live dengan APK (skrip dummy sementara sudah dibersihkan). Kontrak RTDB tidak berubah.

## [2026-12-03] - [esp32] Pulihkan FAIL_RESET_LIMIT zombie-connection recovery di ESP1 & ESP2
- `firmware_esp32_alive/firmware_esp32_alive.ino` (ESP1) & `esp_linoplantsystem/firmware_esp32_sips/firmware_esp32_sips.ino` (ESP2): tambahkan `FAIL_RESET_LIMIT = 5` dan `resetZombieConnectionIfNeeded()` untuk reset `WiFiClientSecure` + `WiFi.disconnect(false)` saat gagal HTTP/TLS berturut-turut, serta lewati PATCH kosong pada ESP1 jika belum ada pembacaan sensor valid.
- `firmware_esp32_alive/tests/test_two_node_contract.py`: tambah pengecekan `FAIL_RESET_LIMIT` untuk kedua node.
- Verifikasi: `python3 setup.py --role esp32 --verify` lulus; 5 contract tests lulus; kedua sketch lolos compile `arduino-cli` (`esp32:esp32:esp32`). Kontrak RTDB tidak berubah.

## [2026-12-03] - [rpi] Tambah intent suara Solenoid & Drainase, tampilan LDR, dan rebranding ALIVE
- `rpi_backend/intent.py` & `rpi_backend/assistant_ai.py`: tambah perintah suara untuk Solenoid Pengisian Air (`fill_valve`) dan Drainase (`drain_cmd`: `open`/`close`/`stop` + `drain_state`).
- `rpi_backend/display_ekspresi_pygame.py`: baca & tampilkan nilai sensor cahaya `LDR` (`/sips/sensors/light/intensity`) di panel indikator.
- `rpi_backend/llm_client.py` & `rpi_backend/intent.py`: rebrand nama asisten dari `smile` ke `ALIVE`.

## [2026-12-03] - [esp32] Implement firmware terpisah ESP1 Sensor dan ESP2 Actuator
- `firmware_esp32_alive/firmware_esp32_alive.ino`: ESP1 sensor-only (DHT22 GPIO 4, RS485 GPIO 5/16/17, pH Air GPIO 34 -> `/sips/sensors/water/ph`, LDR GPIO 32 -> `/sips/sensors/light/intensity`); satu PATCH `/sips/sensors.json` per interval 5 detik.
- `esp_linoplantsystem/firmware_esp32_sips/firmware_esp32_sips.ino`: ESP2 actuator-only (relay active LOW, AUTO pump dari sensor RTDB, MANUAL fill valve/drainase, state machine drain 150ms interlock/dead-time dan timeout 10 detik, fail-safe pompa setelah Wi-Fi putus >30 detik).
- Kedua sketch memakai ulang satu `WiFiClientSecure` + `HTTPClient` dan koneksi Wi-Fi non-blocking. `setup.py` menyiapkan template `secrets.h` lokal untuk kedua node dan verifikasi memeriksa kedua sketch.
- Verifikasi: 5 contract tests lulus; `python3 setup.py --role esp32 --verify` lulus; kedua sketch compile dengan Arduino CLI untuk `esp32:esp32:esp32` (ESP32 core 3.3.12; DHT 1.4.7; ModbusMaster 2.0.1). Peringatan compile yang muncul hanya dari kode library ModbusMaster.
- Kontrak Firebase tidak berubah. Fungsi PO GPIO 34 dikonfirmasi pH air; `/sips/sensors/water/ph` selaras dengan update Flutter/RPi terbaru.

## [2026-12-03] - [esp32/flutter/rpi] Tetapkan GPIO 34 sebagai pH Air (/sips/sensors/water/ph)
- Konfirmasi pin `PO` GPIO 34 di ESP1 sebagai **pH Air** (`/sips/sensors/water/ph`) di `RENCANA_2ESP.md`, `HERMES.md`, `lib/firebase_config.dart`, `lib/firebase_service.dart`, `lib/main.dart`, dan `rpi_backend/firebase_client.py`.
- Menghapus placeholder `water_level` dari kontrak global agar tidak membingungkan; sensor baru ESP1 adalah LDR (GPIO 32 -> `/sips/sensors/light/intensity`) dan pH Air (GPIO 34 -> `/sips/sensors/water/ph`).

## [2026-12-03] - [rpi/flutter] Selaraskan path Firebase RTDB global di RPi, Flutter, dan ESP32
- `rpi_backend/firebase_client.py`: tambah `set_fill_valve()`, `set_drain_cmd()`, `get_drain_state()`, serta parsing `water.level` & `light.intensity` di `describe_sensors()`.
- `lib/firebase_config.dart`: dokumentasikan struktur JSON RTDB global (`/master`, `/sips/sensors/*`, `/sips/actuators/*`).
- Kontrak path global kini seragam di Flutter App (`lib/firebase_service.dart`), RPi Backend (`rpi_backend/firebase_client.py`), dan rencana 2-ESP32 (`HERMES.md`, `RENCANA_2ESP.md`).

## [2026-12-03] - [esp32/docs] Sinkronkan checklist bagian 6 RENCANA_2ESP.md dengan pinout final
- Memperbaiki konflik pin lama di checklist ESP1/ESP2 `RENCANA_2ESP.md` agar konsisten: LDR GPIO 32 (`/sips/sensors/light/intensity`), PO Water Level GPIO 34 (`/sips/sensors/water/level`), Solenoid GPIO 17, Drainase GPIO 5/21 & LS GPIO 13/12.

## [2026-12-03] - [flutter] Tambah UI sensor LDR & Water Level + kontrol manual Solenoid & Drainase
- `lib/firebase_service.dart`:
  - Tambah parsing `/sips/sensors/light/intensity` (LDR GPIO 32) dan `/sips/sensors/water/level` (Water Level PO GPIO 34) dengan nilai random simulasi sementara jika key belum dikirim ESP1 (`TODO(firebase-path)`).
  - Tambah model & method kontrol aktuator ESP2: `/sips/actuators/fill_valve` (`setFillValve`), `/sips/actuators/drain_cmd` (`setDrainCmd`: `open`/`close`/`stop`), dan `/sips/actuators/drain_state`.
- `lib/main.dart`: tampilkan kartu **Cahaya LDR (Sim)** dan **Water Level (Sim)** di Dashboard serta status Fill & Drain di banner aktuator.
- `lib/schedule_page.dart`: tambah tombol manual **Solenoid Isi Air (GPIO 17)** dan kontrol **Drainase Motor DC (GPIO 5/21)** dengan tombol BUKA / STOP / TUTUP + badge `drain_state`.
- `HERMES.md`: kunci kontrak path Firebase RTDB untuk sensor & aktuator 2-ESP32.

## [2026-12-03] - [esp32/docs] Update pinout arsitektur 2 ESP32 di RENCANA_2ESP.md
- Menetapkan pinout final **ESP1 (Sensor Node)**: DHT22 (GPIO 4), RS485 Soil 7-in-1 (RO=16, DI=17, DE/RE=5), LDR (GPIO 32), dan PO pH/Water Level (GPIO 34, menunggu konfirmasi akhir).
- Menetapkan pinout final **ESP2 (Actuator Node)**: Water Pump (GPIO 18), Mist Maker (GPIO 19), Solenoid Pengisian Air (GPIO 17), Relay Drainase OPEN/CLOSE (GPIO 5 / GPIO 21), Limit Switch A/B (GPIO 13 / GPIO 12).
- Menambahkan catatan teknis GPIO 12 (boot strapping pin ESP32) dan konfirmasi fungsi pin PO (GPIO 34).

## [1.2.0] - 2026-11-06 (CRITICAL: Full SMILE & SIPS to ALIVE Rebranding)

### Added
- **Complete Rebranding from SIPS & SMILE to ALIVE:**
  - Full migration of all user-facing names, headers, titles, and application branding from **SIPS** / **SMILE** to **ALIVE**.
  - New expanded full name: **ALIVE** (*Aquaponics Life Intelligence & Vegetation Expression*).
- **New Logo Assets:**
  - Replaced legacy logo assets and references (`logo_smile.png`) with `logo_alive.png` across loading, login screens, and UI wrappers.
- **Changelog Documentation:**
  - Created `CHANGELOG.md` to track project evolution, version milestones, and critical rebranding steps.

### Changed
- **UI & App Identity:**
  - `loadingscreen.dart`: Updated header title to **ALIVE** and full description to *Aquaponics Life Intelligence & Vegetation Expression*.
  - `loginscreen.dart`: Updated login screen title, branding, and subtitle.
  - `main.dart`: Updated `MaterialApp` title (`ALIVE Plant System`) and dashboard AppBar header.
  - `ai_chat_page.dart`: Updated chat header (`ALIVE Plant AI Chat`), initial greeting (`Halo! Saya tanaman pintarmu di ALIVE...`), and message sender (`Tanaman ALIVE`).
  - `profile_page.dart`: Updated user role title to `ALIVE Plant Owner`.
- **AI Persona & Local Storage:**
  - `gemini_service.dart`: Updated Gemini AI system prompt persona to `ALIVE Plant AI`.
  - `notes_page.dart` & `schedule_page.dart`: Migrated local storage SharedPreferences keys from `smile_plant_notes`/`schedules` to `alive_plant_notes`/`alive_plant_schedules`, and updated default titles to `Catatan Pertama ALIVE`.
- **Backend Architecture Preservation (Crucial):**
  - Maintained Firebase Realtime Database compatibility by preserving the existing database root path (`/sips`) and project IDs (`linoplantsys`) to prevent breaking active synchronization with ESP32 firmware and Raspberry Pi voice assistant hardware.

### Fixed
- Flutter static analyzer checks: Verified 0 errors / 0 linter issues (`No issues found!`).

---

## [1.1.0] - 2026-11-06 (Flutter UI Theme & Master Mode Update)
- Added Master Control toggle (`/master`) for Auto/Manual switching in Firebase.
- Applied Expecto Maroon & Gold presentation theme across all pages.
- Integrated `logo_lino.png` and `logo_smile.png` side-by-side header layouts.

---

## [1.0.0] - 2026-11-03 (Initial Release)
- Initial release of SIPS (Smart Intelligent Plant System).
- Flutter mobile UI dashboard with real-time sensor telemetry (Soil Moisture, Temperature, Air Humidity, pH).
- Google Gemini AI integration, Edge-TTS, and STT voice assistant pipeline.
- Automated pump control and manual toggle overrides via Firebase RTDB.
