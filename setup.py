#!/usr/bin/env python3
"""Auto-setup monorepo ALIVE (Flutter, ESP32, RPi Backend) per role."""

from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
VALID_ROLES = ("all", "esp32", "flutter", "rpi")
ROLE_SPARSE = {
    "esp32": ["/*", "!/*/", "/firmware_esp32_alive/", "/esp_linoplantsystem/"],
    "rpi": ["/*", "!/*/", "/rpi_backend/"],
    "flutter": ["/*", "!/*/", "/lib/", "/assets/", "/test/", "/android/"],
}
ROLE_FILE = ROOT / ".alive_role"


def copy_if_missing(src: Path, dst: Path) -> None:
    if src.exists() and not dst.exists():
        shutil.copyfile(src, dst)
        print(f"[OK] Salin template -> {dst.relative_to(ROOT)}")


def run(cmd: list[str], cwd: Path = ROOT) -> bool:
    exe = shutil.which(cmd[0]) or cmd[0]
    print(f"[RUN] {' '.join(cmd)}")
    return subprocess.run([exe, *cmd[1:]], cwd=cwd).returncode == 0


def verify_role(role: str) -> int:
    print(f"=== Verifikasi Role: {role} ===")
    ok = True
    if role in ("all", "flutter"):
        if shutil.which("flutter"):
            ok = run(["flutter", "analyze", "--no-fatal-infos"]) and run(["flutter", "test"]) and ok
        else:
            print("[ERROR] Flutter SDK tidak ditemukan.")
            ok = False
    if role in ("all", "rpi"):
        py_files = [str(p) for p in (ROOT / "rpi_backend").glob("*.py")]
        if py_files:
            ok = run([sys.executable, "-m", "py_compile", *py_files]) and ok
        sh_file = ROOT / "rpi_backend/run_all.sh"
        if sh_file.exists() and shutil.which("bash"):
            ok = run(["bash", "-n", str(sh_file)]) and ok
    if role in ("all", "esp32"):
        sketches = (
            ROOT / "firmware_esp32_alive/firmware_esp32_alive.ino",
            ROOT / "esp_linoplantsystem/firmware_esp32_sips/firmware_esp32_sips.ino",
        )
        missing = [sketch for sketch in sketches if not sketch.exists()]
        for sketch in missing:
            print(f"[ERROR] Tidak ditemukan: {sketch}")
        if missing:
            ok = False
        else:
            print("[OK] ESP1 sensor node + ESP2 actuator node ditemukan")

        secret_files = (
            ROOT / "firmware_esp32_alive/secrets.h",
            ROOT / "esp_linoplantsystem/firmware_esp32_sips/secrets.h",
        )
        missing_secrets = [secret for secret in secret_files if not secret.exists()]
        if missing_secrets:
            print("[WARN] secrets.h lokal belum tersedia untuk semua node; jalankan setup.py atau salin template")
        else:
            print("[OK] secrets.h lokal tersedia untuk ESP1 dan ESP2")
    return 0 if ok else 1


def main() -> None:
    check_only = "--check" in sys.argv
    role = None
    if "--role" in sys.argv:
        idx = sys.argv.index("--role")
        if idx + 1 >= len(sys.argv) or sys.argv[idx + 1] not in VALID_ROLES:
            print("[ERROR] Role valid: all, esp32, flutter, rpi")
            sys.exit(1)
        role = sys.argv[idx + 1]
    elif ROLE_FILE.exists():
        saved = ROLE_FILE.read_text(encoding="utf-8").strip()
        if saved in VALID_ROLES:
            role = saved

    if "--verify" in sys.argv:
        sys.exit(verify_role(role or "all"))

    if role is None:
        if check_only:
            role = "all"
        else:
            choice = input("Pilih role (esp32 / flutter / rpi / all) [all]: ").strip().lower()
            role = choice if choice in VALID_ROLES else "all"

    if not check_only:
        ROLE_FILE.write_text(role + "\n", encoding="utf-8")
        if role in ROLE_SPARSE and (ROOT / ".git").exists():
            run(["git", "sparse-checkout", "init", "--no-cone"])
            run(["git", "sparse-checkout", "set", *ROLE_SPARSE[role]])

    print(f"=== ALIVE Monorepo Setup (role={role}) ===")

    if role in ("all", "rpi"):
        copy_if_missing(ROOT / "rpi_backend/.env.example", ROOT / "rpi_backend/.env")
        rpi_dir = ROOT / "rpi_backend"
        venv_dir = rpi_dir / ".venv"
        venv_py = venv_dir / ("Scripts/python.exe" if sys.platform == "win32" else "bin/python")
        if not check_only:
            if not venv_py.exists():
                run([sys.executable, "-m", "venv", str(venv_dir)])
            run([str(venv_py), "-m", "pip", "install", "-r", "requirements.txt"], cwd=rpi_dir)
        else:
            print(f"[OK] Python {sys.version.split()[0]} terdeteksi")

    if role in ("all", "esp32"):
        copy_if_missing(
            ROOT / "firmware_esp32_alive/secrets.h.example",
            ROOT / "firmware_esp32_alive/secrets.h",
        )
        copy_if_missing(
            ROOT / "esp_linoplantsystem/firmware_esp32_sips/secrets.h.example",
            ROOT / "esp_linoplantsystem/firmware_esp32_sips/secrets.h",
        )

    if role in ("all", "flutter"):
        if shutil.which("flutter"):
            if not check_only:
                run(["flutter", "pub", "get"])
            else:
                print("[OK] Flutter SDK terdeteksi")
        else:
            print("[SKIP] Flutter SDK belum terpasang (wajib untuk tim mobile)")

    print("\nSetup selesai.")


if __name__ == "__main__":
    main()
