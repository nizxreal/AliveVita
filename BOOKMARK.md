# SIPS — Super Intelligent Plant System (lino_plantsystem)

## Project identity
Multi-component IoT project: Smart plant monitoring system dengan voice control.
- **Canonical root:** `D:\Arfalindo\lino_plantsystem` (Flutter mobile app)
- **Components:**
  - Flutter app + UI + Firebase integration
  - ESP32 firmware (dual versions: test + production)
  - Python backend / RPi voice assistant

## Component breakdown

### 1. Flutter App (canonical root)
- **Path:** `D:\Arfalindo\lino_plantsystem`
- **Purpose:** Mobile UI untuk monitor sensor + kontrol pompa via touch
- **Key files:**
  - `lib/` — Flutter source
  - `pubspec.yaml` — dependencies
  - `firebase_variables.txt` — Firebase credentials/config
  - `esp_linoplantsystem/` — embedded firmware subfolder (reference only)
- **Status:** Oct 23 last commit

### 2. Firmware (ESP32)
- **Path:** `D:\Arfalindo\esp_linoplantsys`
- **Versions:**
  - `firmware_esp32_smile/` — production firmware
  - `esp32_test_version/` — test/debug build
- **Purpose:** Sensor reading + actuator control (pump, misting), Firebase RTDB sync
- **Key files:** `README.md` di root

### 3. Backend / Voice Assistant (RPi)
- **Path:** `D:\Arfalindo\plantsystem_backend`
- **Purpose:** Python service on Raspberry Pi Model B + Waveshare 7" LCD
- **Features:**
  - Speech-to-Text → Intent router → Response
  - Gemini 2.5 Flash LLM (rotated API keys)
  - Edge-TTS voice output (id-ID-GadisNeural)
  - Firebase RTDB listener for sensor data
  - Local knowledge base (plant care tips, offline)
- **Key files:**
  - `assistant_ai.py` — main loop
  - `firebase_client.py` — RTDB integration
  - `llm_client.py` — Gemini + API key rotation
  - `intent.py` — intent router + knowledge base
  - `demo_conversations.py` — test without mic
  - `RASPBERRY_PI_SETUP.txt`, `RASPBERRY_PI_CLEAN_SETUP.txt` — deployment guides
- **Status:** active repo `https://github.com/nizxreal/plantsystem_backend.git` (source of truth). RPi runs from `/home/pi/Desktop/plantsystem_backend`, PC dev clone at `D:\Arfalindo\plantsystem_backend`.

## Firebase structure
- **URL:** `https://linoplantsys-default-rtdb.asia-southeast1.firebasedatabase.app`
- **Root path:** `/sips` (keep unchanged — existing Firebase structure)
- **Sensor topics:** temp, humidity, soil_moisture, ph
- **Actuators:** pump_water, pump_mist (on/off control)
- **Mood calculation:** Happy/Crying/Angry based on sensor scores

## Setup summary

### PC (Flutter + firmware dev)
```bash
cd D:\Arfalindo\lino_plantsystem
flutter pub get
flutter run  # Android emulator or connected device
```

### Firmware upload
```bash
cd D:\Arfalindo\esp_linoplantsys\firmware_esp32_smile
# Use Arduino IDE or platformio:
pio run -t upload
```

### Raspberry Pi
```bash
cd D:\Arfalindo\sips-voice-assistant
python setup.py
python assistant_ai.py
```
First-run: pairing code (Gemini API key, Firebase URL in `.env`)

## Development notes
- Flutter app reaches Firebase RTDB directly.
- ESP32 also syncs to Firebase.
- RPi backend reads/writes RTDB + listens for sensor updates.
- Voice assistant runs headless on RPi Lite, outputs to Waveshare 7" LCD touchscreen.
- `.env` files NOT in git (listed in `.gitignore`).

## Related repos
- Backend repo: `https://github.com/nizxreal/plantsystem_backend.git`
- Flutter repo: (check if separate)
- Firmware repo: (check if separate)

## Recent edit context
- Project involves 3 separate PC folders but conceptually one system.
- Canonical BOOKMARK here in Flutter root.
- ESP32 folder and RPi folder each have their own `BOOKMARK.md` (reference to this canonical).

## Next Steps Roadmap (Nov 3, 2026)

### Phase 1: Verify Foundation (must do first)
1. **Test Firebase RTDB connectivity from RPi**
   - Check: `firebase_client.py` reads sensor data (temp, humidity, soil_moisture, pH)
   - Command: `python3 test_firebase.py` (create if needed)
   - Why: Everything depends on real sensor data flowing through Firebase
   - Status: ⏳ TODO

2. **Verify Waveshare 7" LCD is recognized**
   - Check: `ls /dev/fb*` and `ls /dev/input/event*`
   - Test display: `python3 display_ekspresi.py` on Pi console
   - Why: If LCD not detected, display_ekspresi.py fails silently
   - Status: ⏳ TODO

### Phase 2: Core UI / Display (what user sees)
3. **Run display_ekspresi.py on RPi + test mood faces**
   - Deploy: Copy `display_ekspresi.py` + `firebase_client.py` to `/home/pi/Desktop/plantsystem_backend`
   - Start: `python3 display_ekspresi.py`
   - Check: Faces update (😊→😐→😢→😡) as sensor values shift
   - Button test: Tap "Siram Air" and "Semprot Mist", watch color change + Firebase writes
   - Why: Core visual feedback for user, main UX of LCD display
   - Status: ⏳ TODO

### Phase 3: Polish / Animations
4. **Add smooth mood transitions (fade/slide)**
   - Edit `display_ekspresi.py`: Replace instant face emoji swap with 300-500ms fade
   - Reason: Smoother UX, less jarring mood swings on screen
   - Status: ⏳ TODO

5. **Add button press animations**
   - Visual feedback: Button scale/highlight on tap, color pulse while pump active
   - Reason: User knows action was registered (low-latency tactile feel)
   - Status: ⏳ TODO

### Phase 4: Voice Assistant
6. **Test assistant_ai.py on RPi (headless)**
   - Start: `python3 assistant_ai.py`
   - Check: Listens to mic input, replies with TTS + text on LCD
   - Test commands: "Bagaimana kondisi tanamannya?" → LLM response + mood face update
   - Why: Voice is secondary interaction (touch is primary), ensure it works
   - Status: ⏳ TODO

7. **Integrate voice→action pipeline**
   - Recognize: "siram" / "mist" / "pompa" commands → trigger actuators via Firebase
   - Reason: Full voice control loop, not just voice monitoring
   - Status: ⏳ TODO

### Phase 5: Full System Integration
8. **End-to-end test: sensor→Firebase→RPi display→actuator→sensor loop**
   - Manually adjust soil moisture → display updates mood → tap button / voice command → pump toggles → sensor refreshes
   - Reason: Catch async/timing bugs before deployment
   - Status: ⏳ TODO

### Recommended Execution Order
**REVISED (Nov 3, 2026 18:07 WIB) — User wants: LCD animations first, then foundation tests later.**

**Execution sequence:**
1. Phase 3 step 4-5 (animations) — focus on visual polish first
2. Phase 2 step 3 (display test on RPi) — verify basic display works
3. Phase 1 step 1-2 (foundation) — Firebase + LCD device checks after animations done
4. Phase 4-5 (voice + integration) — last priority

Rationale: User prioritizes visual demo/polish for presentation/showcase. Foundation validation deferred.

---

## CHECKPOINT: Animated Ekspresi (Nov 3, 2026 21:05 WIB)

**Status:** ✅ **COMPLETED**

### What was done:
- **File:** `display_ekspresi_pygame.py` (Canonical Display, 3 Mood Ekspresi: Normal/Menyimpang/Kritis, Menu Hamburger: Siram Manual, Masking Ekspresi, Master Control, Mic AI On/Off, Log AI, Logout anti-restart)
- **Deployed:** `/home/pi/Desktop/plantsystem_backend/` on RPi `pi@192.168.111.156` (Stable Production Release)
- **Features:**
  - Procedural animated face (eyes, eyebrows, mouth, blush)
  - 4 moods: **Happy** (green), **Neutral** (blue), **Thirsty/Sad** (orange), **Critical** (red)
  - Idle breathing/bobbing, natural blinking, gaze shifts
  - Smooth expression morphing (300ms transitions)
  - Touch-reactive: tap head = happy, tap face = surprise
  - Firebase `/sips` integration (reads sensor data, syncs mood)
  - 2 action buttons: Water pump (blue), Mist pump (teal)

### UI Design:
- **Background:** White (clean, professional)
- **Header:** "🌱 smile · Smart Plant Companion" (dark green)
- **Face:** Centered, procedural (not emoji), anime-style glints on pupils
- **Status:** Dynamic text (Happy/Normal/Thirsty/Critical) + color-coded
- **Sensors:** Info box (gray) showing temp, humidity, soil, pH
- **Animation:** Shake effect minimal (±1 px on critical mood only)

### Firebase Integration:
- **Root path:** `/sips` (corrected from `/smile`)
- **Sensor read:** `/sips/sensors` (temp, humidity, soil_moisture, soil_ph)
- **Actuator control:** `/sips/actuators` (water_pump, mist_pump)
- **Mood calculation:** Score-based on sensor ranges

### Deploy & Run (RPi):
```bash
export DISPLAY=:0
python3 display_ekspresi_pygame.py
```

### Known Limitations:
- RPi 1 Model B (BCM2835) runs ~30 FPS (acceptable)
- No X server on headless boot → must use `DISPLAY=:0` if X running
- Pygame SDL2 backend required (installed via `apt install python3-pygame`)

### Files Modified:
- `display_ekspresi_pygame.py` — main animation engine
- `firebase_client.py` — path updated to `/sips`

---

## CHECKPOINT: Animated Ekspresi (Nov 3, 2026 21:05 WIB)
...
### Next Checkpoint:
- Phase 1 (Foundation): ✅ COMPLETED (Firebase /sips verified, /dev/fb0 & input verified)
- Phase 4: Voice Assistant Integration: ✅ COMPLETED (Nov 4, 2026)
  - Hardware: Hollyland Lark M2 via USB (Card 2: USB Audio Device)
  - Input: `sounddevice` @ 44.1kHz Mono
  - STT: Google Speech Recognition
  - TTS: `edge-tts` (id-ID-GadisNeural, executed via `/home/pi/.local/bin/edge-tts`)
  - LLM: Gemini via new `google-genai` SDK (`gemini-2.5-flash` / API key rotation)
  - Audio pipeline: PipeWire enabled (`systemctl --user`), dual-process concurrent execution verified
  - Coexistence: `display_ekspresi_pygame.py` + `assistant_ai.py` run simultaneously without audio lock
- Phase 5: Full System Integration (autostart systemd service, auto-run at boot)

---

## CHECKPOINT: Dual Process Voice + Display Verified (Nov 4, 2026 14:15 WIB)

**Status:** ✅ **COMPLETED & OPERATIONAL**

### Configuration & Fixes:
1. **Microphone (Hollyland Lark M2):**
   - Connected as USB Audio Device (`hw:2,0` via ALSA / PipeWire).
   - Configured in `assistant_ai.py` via `sounddevice` default stream.
2. **LLM Library:**
   - Migrated to modern `google-genai` (`pip3 install google-genai`).
   - Fixed `ModuleNotFoundError: No module named 'google.genai'` in `llm_client.py`.
3. **TTS (Edge TTS):**
   - Binary located at `/home/pi/.local/bin/edge-tts`.
   - `assistant_ai.py` configured with absolute path to binary.
4. **PipeWire & Sound:**
   - PipeWire + PipeWire-Pulse user services active and unmasked.
   - Handles multi-process audio sharing cleanly between Pygame display and Voice Assistant.

### Execution:
```bash
# Display
python3 /home/pi/Desktop/plantsystem_backend/display_ekspresi_pygame.py &

# Voice Assistant
python3 /home/pi/Desktop/plantsystem_backend/assistant_ai.py
```

---

## CHECKPOINT: Voice Assistant Pump Integration & Auto-Watering (Nov 4, 2026 17:40 WIB)

**Status:** ✅ **COMPLETED & OPERATIONAL**

### What was done:
1. **Audio & TTS Refinement:**
   - Default ALSA dikunci ke Card 2 USB Audio via `~/.asoundrc`.
   - Audio boost `volume=3dB` via FFmpeg, log `aplay` disenyapkan ke `DEVNULL`.
   - Mixer USB speaker diset `30%` unmute (`amixer -c 2 sset Speaker 30% unmute`).
2. **Offline FAQ & Token Saving (`intent.py`):**
   - Ditambahkan 16+ kamus FAQ lokal seputar perawatan, penyakit, penyiraman, dan deskripsi alat.
   - Pertanyaan seperti *"apa itu pompa air"* diarahkan ke FAQ lokal tanpa error atau membebani kuota Gemini.
3. **Smart Pump & Dynamic Clarification:**
   - **Klarifikasi Intent:** Perintah umum *"nyalakan pompa"* / *"matikan pompa"* membuat AI menanyakan kembali: *"Mau nyalakan pompa yang mana? Pompa air atau pompa kabut?"*.
   - **Sensor Auto-Trigger:**
     - Tanah < 40% -> Pompa air menyala otomatis selama 5 detik, lalu mati dan memberi tahu lewat suara.
     - Udara < 50% -> Pompa kabut menyala otomatis selama 3 detik, lalu mati dan memberi tahu lewat suara.
   - **Firebase RTDB:** Sinkronisasi langsung ke `/sips/actuators/water_pump` dan `mist_pump`.

---

## CHECKPOINT: Display Animation & Talking Feedback (Nov 4, 2026 18:05 WIB)

**Status:** ✅ **COMPLETED**

### What was done:
1. **Idle Animations:**
   - Breathing/bobbing (sine wave)
   - Random gaze shifts
   - Natural blinking cycle
2. **Talking Animations:**
   - Mouth opens wider when AI speaks, driven by `/tmp/smile_talking` flag file.
3. **Reaction Animations:**
   - Tap face: surprise
   - Tap top head: happy pet reaction
3. **Critical Shake:**
   - ±1 px shake only on critical mood.

---

## CHECKPOINT: Masking Ekspresi & Menu Log (Nov 5, 2026 19:30 WIB)

**Status:** ✅ **COMPLETED**

### What was done:
1. **Menu Expansion:**
   - Menambahkan menu **🎭 Masking Ekspresi** dan **🎙️ Log Asisten AI** ke dropdown hamburger.
2. **Masking Ekspresi (Manual Control):**
   - Fitur untuk memaksa ekspresi (Senang/Netral/Sedih/Marah) tanpa mengikuti sensor.
   - Status ditampilkan sebagai `[MASKING]` di UI.
3. **Log Asisten AI (Live View):**
   - Modal transparan yang menampilkan log `[User]/[AI]/[Error]` secara real-time.
4. **Perbaikan Audio:**
   - Fixed `underrun!!!` error dengan menyamakan config ALSA/FFmpeg ke native (Stereo 48kHz).
   - Fixed `timeout` error saat AI berbicara panjang dengan timeout dinamis.

---

## CHECKPOINT: Autostart System & Run_all.sh perbaikan (Nov 6, 2026 08:46 WIB)
**Status:** ✅ **COMPLETED**

### Apa yang dilakukan:
- **Script run_all.sh:** Disempurnakan: penambahan jeda untuk ready display, eliminasi proses duplikat, penggunaan sistem python yang benar, trap kill.
- **Systemd service smile-display.service:** Telah diaktifkan, restart.
- **Hasil:** display_ekspresi_pygame.py (tampil) + assistant_ai.py (jalan) berjalan bersamaan, tutup secara bersih setelah Ctrl+C.

---

## CHECKPOINT: Flutter App UI/Theme Update & Firebase Master Mode (Nov 6, 2026 16:15 WIB)
**Status:** ✅ **COMPLETED**

### What was done:
1. **Firebase Integration & Master Control:**
   - Menambahkan konfigurasi `masterPath = 'master'` di `firebase_config.dart`.
   - Menambahkan stream dan fungsi `masterStream`, `setMaster(bool)`, `getMasterOnce()` di `firebase_service.dart`.
   - Update parser `SensorData.fromMap()` agar mendukung format nested ESP32 (`/sips/sensors/air` & `/sips/sensors/soil`) maupun format flat fallback.
   - Menambahkan toggle Master Control (Auto/Manual mode) realtime di `profile_page.dart`.
2. **Visual Rebranding (Maroon & Gold Theme):**
   - Tema warna seluruh halaman diselaraskan dengan palet presentasi LINO/SMILE Expecto 2026:
     - Primary Maroon: `#7B1030`
     - Glow Crimson: `#9E1B40`
     - Dark Burgundy: `#4A0A1C`
     - Gold Accent: `#D4A855`
     - Surface / Background: `#FDF7F5`
   - Halaman yang diperbarui: `main.dart`, `loadingscreen.dart`, `loginscreen.dart`, `schedule_page.dart`, `notes_page.dart`, `ai_chat_page.dart`, `profile_page.dart`.
3. **Assets & Logos Integration:**
   - Memasukkan `assets/images/logo_lino.png` sebagai logo tim di bagian atas loading dan login screen.
   - Memasukkan `assets/images/logo_smile.png` sebagai logo utama projek di lingkaran tengah loading dan login screen.
4. **Verifikasi:**
   - `flutter analyze`: 0 issues / bersih.

---

## CHECKPOINT: Mobile UI Branding Polish & Expecto Theme (Nov 6, 2026 22:50 WIB)
**Status:** ✅ **COMPLETED**

### What was done:
1. **Header Logo Layout & Responsiveness:**
   - Menyandingkan `logo_lino.png` dan `logo_smile.png` secara horizontal dengan pembatas garis tipis warna emas (`_gold`).
   - `logo_smile.png` dibungkus dalam container bulat lingkaran putih bersih dengan border emas (`_gold`) dan efek shadow lembut.
   - Memperbaiki layout `Row` dengan `Flexible` dan ukuran proporsional (tinggi ~80-85px untuk Lino, diameter 110-115px untuk Smile) untuk mencegah issue `Right overflowed by 4.8 pixels`.
2. **Background Visuals Expecto 2026:**
   - Menerapkan `ExpectoBackgroundPainter` (`lib/expecto_decorations.dart`) pada background gradient maroon `loadingscreen.dart` dan `loginscreen.dart`.
   - Menampilkan elemen grafis teknis seperti di slide presentasi Expecto: concentric rings halus, curved arc bezier dengan node dot emas, segmen garis penghubung, micro dots, dan aksen diamond emas.
3. **Typography & Styling:**
   - Judul `SMILE` putih tegas dengan underline bar emas.
   - Subtitle "Smart Monitoring & Interactive Living Expression" bersih di bawah bar emas.
4. **Verifikasi:**
   - `flutter analyze`: No issues found! (ran in ~5s).



