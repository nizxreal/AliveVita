# HERMES.md - Panduan Agent & Status Proyek AliveVita

Baca file ini di awal setiap sesi. Setiap agent/anggota tim yang melakukan perubahan kode dan `git push` WAJIB memperbarui persentase progres di file ini dan menambahkan catatan ke `CHANGELOG.md`.

## 1. Peta Monorepo & Pembagian Role

Repo: `https://github.com/nizxreal/AliveVita.git` (branch `main`)

| Role | Folder Fokus | Kebutuhan Secret | Verifikasi Sebelum Push |
|------|--------------|------------------|-------------------------|
| `flutter` | `lib/`, `assets/`, `test/`, `android/`, `pubspec.yaml` | `android/app/google-services.json` | `flutter analyze --no-fatal-infos && flutter test` |
| `esp32` | `firmware_esp32_alive/`, `esp_linoplantsystem/` | `secrets.h` lokal per sketch ESP1/ESP2 | `python3 setup.py --role esp32 --verify`, contract tests, compile kedua sketch Arduino |
| `rpi` | `rpi_backend/` | `rpi_backend/.env` | `python3 -m py_compile rpi_backend/*.py && bash -n rpi_backend/run_all.sh` |
| `root` (semua) | `HERMES.md`, `CHANGELOG.md`, `setup.py`, `RENCANA_2ESP.md`, `BOOKMARK.md` | — | — |

Aturan anti-konflik:
- Root file (`HERMES.md`, `CHANGELOG.md`, `setup.py`, `RENCANA_2ESP.md`, `.gitignore`) selalu di-clone oleh semua role.
- Tim hanya mengedit folder sesuai role-nya (kecuali `HERMES.md` & `CHANGELOG.md` saat push).
- Jalankan `python3 setup.py --role <esp32|flutter|rpi|all>` (atau `python3 setup.py` lalu pilih role) setelah clone untuk menyimpan `.alive_role`, menyaring folder via sparse-checkout, dan menyiapkan environment khusus role tersebut.
- Cek kelolosan komponen kapan saja dengan `python3 setup.py --verify`.

## 2. Kondisi & Persentase Progres Kode (Update Terakhir: 2026-12-08)

| Komponen | Progres | Status Saat Ini | Target Berikutnya |
|----------|---------|-----------------|-------------------|
| Flutter App (`lib/`) | 94% | Rebranding ALIVE selesai, UI sensor LDR + pH Air + kontrol Solenoid (`Manual Only`) & Drainase (`ON=CLOSE`, pill `OPEN`/`CLOSE`) tanpa label GPIO, clamp `textScaler` + fix overflow lintas ukuran HP (`schedule_page.dart`, `main.dart`), `flutter analyze` & `flutter test` 0 error | Uji integrasi live dengan ESP1 & ESP2 setelah firmware 2-node aktif |
| ESP32 Firmware (`firmware_esp32_alive/`, `esp_linoplantsystem/`) | 81% | Firmware terpisah ESP1 sensor-only + ESP2 actuator-only; kedua sketch compile ESP32, Wi-Fi non-blocking, reusable WiFiClientSecure + HTTPClient, `FAIL_RESET_LIMIT` recovery, ringkasan Serial Monitor ESP1 rapi. ESP2: semua relay Active LOW (termasuk Fill Valve), debounce limit switch, pemulihan state drain dari error, monitor actuator + JSON actuator terakhir, dan perbaikan penerapan pump manual. Setiap sketch kini punya `platformio.ini` + `.gitignore` sendiri sehingga build ESP1/ESP2 bisa direproduksi langsung dari repo (`pio run --project-dir <sketch>`), plus simulator dummy aktuator ESP2 di `esp_linoplantsystem/tools/`. ESP1: LCD I2C 16x2 (SDA 21/SCL 22) 2 halaman (moisture+suhu, pH tanah) + pesan error RS485, auto-detect baudrate Modbus 4800/9600, baca 4 register (moisture/temp/EC/pH), offset kalibrasi pH tanah `SOIL_PH_OFFSET = 1.8`. Kontrak RTDB & integrasi APK teruji | Flash dan uji hardware dua board, kalibrasi pH, verifikasi relay/limit switch serta AUTO/MANUAL dan fail-safe live; integrasi akhir Flutter/RPi |
| RPi Backend (`rpi_backend/`) | 99% | Migrasi LLM ke 9router (`LLMClient`, autostart di `run_all.sh`), Hold-to-Talk tombol mic lingkaran kanan bawah LCD, fix double-event sentuh hamburger + hit-box diperbesar, ticker 1 baris log terbaru + wrap modal log, mapping ekspresi Mode AUTO ALIVE (`sm<60%`, `h<60%`) + highlight merah sensor pemicu, delay 10 detik buka/tutup solenoid & drainase, `preview_ekspresi.html` | Deploy update Hold-to-Talk ke RPi saat menyala & uji audio live |
| Integrasi & Tooling Repo | 91% | Monorepo clean, `setup.py` + brankas `secrets.enc` + panduan `HERMES.md`, artefak build PlatformIO (`.pio/`, `compile_commands.json`) di-ignore global | Push `secrets.enc` & uji sparse-checkout oleh tim |

**Total Progres Keseluruhan ALIVE: ~91%**

Aturan hitung persentase saat update:
- Naikkan persentase komponen hanya jika kode sudah terverifikasi lolos test/compile.
- Catat persentase baru di tabel ini + tulis ringkasan perubahan di `CHANGELOG.md` sebelum `git push`.

## 3. Kontrak Firebase RTDB (Jangan Ubah Sepihak)

URL: `https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app`
Root path: `/sips`

- `/master` (`bool`): `true` = AUTO, `false` = MANUAL
- `/sips/sensors`: `air/{temperature,humidity}`, `soil/{moisture,temperature,ec,ph,nitrogen,phosphorus,potassium}`, `water/{ph}`, `light/{intensity}`
  - Catatan kontrak ESP1 (sejak 2026-12-05): firmware hanya mengirim `soil/{moisture,temperature,ph}` karena modul RS485 saat ini hanya menyediakan 4 register (0x0000-0x0003). `soil/ec`, `soil/nitrogen`, `soil/phosphorus`, `soil/potassium` tidak lagi di-PATCH; nilai lama bisa tertinggal di RTDB. Flutter/RPi wajib menangani key tersebut sebagai opsional/kosong sampai sensor NPK/EC tersedia.
- `/sips/actuators`: `water_pump` (bool), `mist_pump` (bool), `fill_valve` (bool), `drain_cmd` (`open`/`close`/`stop`), `drain_state` (`unknown`/`closed`/`opening`/`open`/`closing`/`error`)
- `/sips/schedules`: jadwal penyiraman

## 4. Protokol Wajib Sebelum `git push` (Untuk Semua Hermes / Tim)

1. `git pull --rebase origin main` dulu sebelum push agar `CHANGELOG.md` dan `HERMES.md` tidak bentrok.
2. Jalankan verifikasi komponen sesuai tabel di bagian 1.
3. Update persentase & baris status komponen di `HERMES.md`.
4. Tambahkan entri baru di bagian atas `CHANGELOG.md` dengan format:
   `## [YYYY-MM-DD] - [<role>] <ringkasan perubahan>`
5. Commit dan push perubahan (`git add ... && git commit -m "..." && git push origin main`).
