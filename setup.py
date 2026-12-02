#!/usr/bin/env python3
"""Auto-setup monorepo ALIVE (Flutter, ESP32, RPi Backend)."""

from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent


def copy_if_missing(src: Path, dst: Path) -> None:
    if src.exists() and not dst.exists():
        shutil.copyfile(src, dst)
        print(f"[OK] Salin template -> {dst.relative_to(ROOT)} (isi kredensialnya)")
    elif dst.exists():
        print(f"[OK] Sudah ada: {dst.relative_to(ROOT)}")


def run(cmd: list[str], cwd: Path = ROOT) -> bool:
    print(f"[RUN] {' '.join(cmd)}")
    return subprocess.run(cmd, cwd=cwd).returncode == 0


def main() -> None:
    check_only = "--check" in sys.argv
    print("=== ALIVE Monorepo Setup ===")

    # 1. Template file rahasia
    copy_if_missing(ROOT / "rpi_backend/.env.example", ROOT / "rpi_backend/.env")
    copy_if_missing(
        ROOT / "firmware_esp32_alive/secrets.h.example",
        ROOT / "firmware_esp32_alive/secrets.h",
    )

    # 2. Flutter dependencies
    if shutil.which("flutter"):
        if not check_only:
            run(["flutter", "pub", "get"])
        else:
            print("[OK] Flutter SDK terdeteksi")
    else:
        print("[SKIP] Flutter SDK belum terpasang (wajib untuk tim mobile)")

    # 3. RPi / Python backend (.venv + requirements.txt)
    rpi_dir = ROOT / "rpi_backend"
    venv_dir = rpi_dir / ".venv"
    venv_py = venv_dir / ("Scripts/python.exe" if sys.platform == "win32" else "bin/python")
    if not check_only:
        if not venv_py.exists():
            run([sys.executable, "-m", "venv", str(venv_dir)])
        run([str(venv_py), "-m", "pip", "install", "-r", "requirements.txt"], cwd=rpi_dir)
    else:
        print(f"[OK] Python {sys.version.split()[0]} terdeteksi")

    # 4. Pengingat file rahasia
    gservices = ROOT / "android/app/google-services.json"
    if not gservices.exists():
        print("[INFO] Minta android/app/google-services.json dari ketua tim untuk build Android")

    print("\nSelesai. Isi kredensial di rpi_backend/.env dan firmware_esp32_alive/secrets.h sebelum run.")


if __name__ == "__main__":
    main()
