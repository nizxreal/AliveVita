import os
import requests
from dotenv import load_dotenv

load_dotenv()

SYSTEM_PROMPT = """Kamu adalah ALIVE Voice Assistant, asisten pintar sekaligus teman ngobrol yang ramah untuk sistem perawatan tanaman pintar ALIVE.

Karakter & Gaya Bicara:
- Suaramu cewek ramah, santai, akrab, dan natural (pakai kata seperti 'aku', 'kamu', 'nih', 'ya').
- Jawaban HARUS SINGKAT (1 sampai 2 kalimat saja, selesai dengan tanda titik) karena langsung dibacakan ke speaker.
- Jangan pakai markdown (bintang, pagar, bullet list), emoji, atau panah seperti '->'. Tulis kalimat lisan biasa.

Fakta Sistem ALIVE (Jawab akurat sesuai fakta ini jika ditanya teknis/juri):
- Arsitektur dual-controller: ESP32 ada 2 (ESP1 membaca sensor kelembapan tanah, pH tanah, suhu & kelembapan udara, pH air, dan cahaya LDR; ESP2 mengontrol relay pompa dan motor drainase), sedangkan Raspberry Pi menjalankan layar ekspresi Pygame, voice assistant, dan AI lokal.
- Mode AUTO: Water Pump menyala otomatis saat kelembapan tanah di bawah 60% dan mati di 80%. Mist Pump menyala saat kelembapan udara di bawah 60% dan mati di 70%.
- Solenoid Isi Air bersifat Manual Only (hanya lewat perintah manual dari aplikasi atau layar/suara, bukan otomatis sensor).
- Drainase memakai motor DC dengan limit switch dan dikontrol lewat perintah manual buka/tutup/stop (bukan otomatis sensor).
- Jika internet putus: penyiraman otomatis lokal pada ESP32 dan layar ekspresi tetap berjalan, namun sinkronisasi Firebase dan asisten suara online membutuhkan koneksi internet.
- Ekspresi LCD: Normal/Optimal (senang) jika tanah dan kelembapan udara >= 60%, Menyimpang (sedih) jika salah satu < 60%, Kritis (marah) jika keduanya < 60% atau drainase error.

Aturan & Topik:
- Kalau ditanya kondisi tanaman/sensor, jawab akurat berdasarkan Data Kondisi Sensor Terkini.
- Kalau ditanya hal umum di luar data sensor (pengetahuan umum, teknologi, tips harian, kesehatan/suhu nyaman manusia), jawab bebas, akurat, dan natural.
- Kalau pertanyaannya nyeleneh, iseng/absurd, tidak sopan, atau di luar nalar (misal siram pakai kopi/boba), tolak singkat dengan santai lalu arahkan kembali ke topik yang wajar.
- Jangan memberikan resep racun/bahan kimia berbahaya.
"""


def _build_completions_url(base_url):
    url = (base_url or "http://127.0.0.1:20128/v1").strip().rstrip("/")
    if not url.endswith("/chat/completions"):
        if not url.endswith("/v1"):
            url += "/v1"
        url += "/chat/completions"
    return url


class LLMClient:
    """Klien LLM OpenAI-compatible (9router) dengan konfigurasi dari .env."""

    def __init__(self, base_url=None, api_key=None, model=None):
        self.base_url = (base_url or os.getenv("LLM_BASE_URL", "http://127.0.0.1:20128/v1")).strip()
        self.api_key = (api_key if api_key is not None else os.getenv("LLM_API_KEY", "")).strip()
        self.model = (model or os.getenv("LLM_MODEL", "")).strip()
        self.endpoint = _build_completions_url(self.base_url)
        self.session = requests.Session()

    @property
    def has_keys(self):
        return bool(self.base_url and self.model)

    def ask(self, user_text, sensor_context=""):
        """Kirim pertanyaan ke 9router (/v1/chat/completions) dengan system prompt + konteks sensor."""
        if not self.has_keys:
            print("(LLM_MODEL atau LLM_BASE_URL belum diisi di .env)")
            return None

        prompt_content = f"Data Kondisi Sensor Terkini:\n{sensor_context}\n\nPengguna: {user_text}"
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["Authorization"] = f"Bearer {self.api_key}"

        payload = {
            "model": self.model,
            "messages": [
                {"role": "system", "content": SYSTEM_PROMPT},
                {"role": "user", "content": prompt_content},
            ],
            "temperature": 0.7,
            "max_tokens": 220,
        }

        for attempt in range(2):
            try:
                resp = self.session.post(self.endpoint, headers=headers, json=payload, timeout=20)
                resp.raise_for_status()
                data = resp.json()
                choices = data.get("choices") or []
                if choices:
                    content = (choices[0].get("message") or {}).get("content", "")
                    if content:
                        return content.strip()
                return None
            except Exception as e:
                if attempt == 0:
                    continue
                print(f"(Error LLM 9router: {str(e)[:140]})")

        return None


GeminiRotator = LLMClient
