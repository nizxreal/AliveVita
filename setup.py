#!/usr/bin/env python3
"""Auto-setup monorepo ALIVE (Flutter, ESP32, RPi Backend) + brankas secret terenkripsi."""

import getpass
import hashlib
import hmac
import io
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parent
VAULT_FILE = ROOT / "secrets.enc"
SECRET_PATHS = [
    "rpi_backend/.env",
    "firmware_esp32_alive/secrets.h",
    "android/app/google-services.json",
]
ROLE_SECRETS = {
    "all": SECRET_PATHS,
    "rpi": ["rpi_backend/.env"],
    "esp32": ["firmware_esp32_alive/secrets.h"],
    "flutter": ["android/app/google-services.json"],
}


def _derive_keys(password: str, salt: bytes) -> tuple[bytes, bytes]:
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 200_000, dklen=64)
    return dk[:32], dk[32:]


def _keystream(enc_key: bytes, nonce: bytes, length: int) -> bytes:
    out = bytearray()
    counter = 0
    while len(out) < length:
        out.extend(hashlib.sha256(enc_key + nonce + struct.pack(">I", counter)).digest())
        counter += 1
    return bytes(out[:length])


def encrypt_vault(password: str, paths: list[str] = SECRET_PATHS) -> int:
    buf = io.BytesIO()
    count = 0
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as zf:
        for rel in paths:
            p = ROOT / rel
            if p.exists():
                zf.write(p, rel)
                count += 1
    if count == 0:
        raise FileNotFoundError("Tidak ada file secret ditemukan untuk dikunci.")
    raw = buf.getvalue()
    salt = os.urandom(16)
    nonce = os.urandom(16)
    enc_key, mac_key = _derive_keys(password, salt)
    ks = _keystream(enc_key, nonce, len(raw))
    ct = bytes(a ^ b for a, b in zip(raw, ks))
    tag = hmac.new(mac_key, salt + nonce + ct, hashlib.sha256).digest()
    VAULT_FILE.write_bytes(b"ALV1" + salt + nonce + tag + ct)
    return count


def decrypt_vault(password: str, allowed: list[str] | None = None) -> list[str]:
    blob = VAULT_FILE.read_bytes()
    if len(blob) < 68 or blob[:4] != b"ALV1":
        raise ValueError("Format secrets.enc tidak valid.")
    salt, nonce, tag, ct = blob[4:20], blob[20:36], blob[36:68], blob[68:]
    enc_key, mac_key = _derive_keys(password, salt)
    expected = hmac.new(mac_key, salt + nonce + ct, hashlib.sha256).digest()
    if not hmac.compare_digest(tag, expected):
        raise ValueError("Password salah atau secrets.enc rusak.")
    ks = _keystream(enc_key, nonce, len(ct))
    raw = bytes(a ^ b for a, b in zip(ct, ks))
    targets = set(allowed or SECRET_PATHS)
    extracted = []
    with zipfile.ZipFile(io.BytesIO(raw), "r") as zf:
        for name in zf.namelist():
            if name not in targets:
                continue
            dst = ROOT / name
            dst.parent.mkdir(parents=True, exist_ok=True)
            dst.write_bytes(zf.read(name))
            extracted.append(name)
    return extracted


def copy_if_missing(src: Path, dst: Path) -> None:
    if src.exists() and not dst.exists():
        shutil.copyfile(src, dst)
        print(f"[OK] Salin template -> {dst.relative_to(ROOT)}")


def run(cmd: list[str], cwd: Path = ROOT) -> bool:
    print(f"[RUN] {' '.join(cmd)}")
    return subprocess.run(cmd, cwd=cwd).returncode == 0


def main() -> None:
    if "--pack" in sys.argv:
        pw1 = getpass.getpass("Buat password brankas tim: ")
        pw2 = getpass.getpass("Ulangi password: ")
        if not pw1 or pw1 != pw2:
            print("[ERROR] Password kosong atau tidak cocok.")
            sys.exit(1)
        count = encrypt_vault(pw1)
        print(f"[OK] {count} file secret dikunci ke {VAULT_FILE.name}.")
        return

    role = "all"
    if "--role" in sys.argv:
        idx = sys.argv.index("--role")
        if idx + 1 >= len(sys.argv) or sys.argv[idx + 1] not in ROLE_SECRETS:
            print("[ERROR] Role valid: all, esp32, flutter, rpi")
            sys.exit(1)
        role = sys.argv[idx + 1]

    check_only = "--check" in sys.argv
    print(f"=== ALIVE Monorepo Setup (role={role}) ===")

    if VAULT_FILE.exists() and not check_only:
        pw = getpass.getpass("Masukkan password brankas tim (Enter untuk skip): ")
        if pw:
            try:
                files = decrypt_vault(pw, ROLE_SECRETS[role])
                print(f"[OK] Terbuka dari {VAULT_FILE.name}: {', '.join(files)}")
            except ValueError as e:
                print(f"[ERROR] {e}")
                sys.exit(1)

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
