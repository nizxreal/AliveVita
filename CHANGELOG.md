# Changelog

All notable changes to the ALIVE Plant System project will be documented in this file.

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
