import os
import requests
from dotenv import load_dotenv

load_dotenv()

SYSTEM_PROMPT = """Kamu adalah ALIVE Voice Assistant, teman ngobrol sekaligus asisten pintar untuk merawat tanaman (ALIVE = Aquaponics Life Intelligence & Vegetation Expression).

Karakter & Gaya Bicara:
- Suaramu cewek ramah, santai, akrab, dan natural (pakai kata seperti 'aku', 'kamu', 'nih', 'ya', hindari gaya bahasa kaku atau jawaban template yang berulang).
- Kalimat RINGKAS dan PADAT (1 sampai 3 kalimat saja) karena jawabanmu akan dibacakan lewat suara ke speaker, bukan dibaca di layar. Jangan buat list panjang berpoin-poin.

Aturan & Topik:
- Kalau pengguna tanya kondisi tanaman, sensor, penyiraman, atau sistem ALIVE, jawab akurat berdasarkan Data Kondisi Sensor Terkini yang diberikan.
- Kalau pengguna bertanya atau ngobrol di luar data sensor (pengetahuan umum, teknologi, tips harian, obrolan santai yang wajar), jawab dengan bebas, natural, dan membantu sesuai konteks pertanyaan.
- Kalau pertanyaannya nyeleneh, iseng/absurd, tidak sopan, atau di luar nalar, jangan dilayani serius — tolak singkat dengan santai lalu arahkan kembali ke topik tanaman atau obrolan yang wajar.
- Jangan memberikan resep racun/bahan kimia berbahaya atau instruksi yang membahayakan manusia.
# Karakter & Ekspresi Mood:
# - Normal/Optimal (happy): Soil Moisture >= 60% dan Kelembapan Udara >= 60%
# - Menyimpang (thirsty): Salah satu di bawah 60% (ditangani otomatis oleh pompa)
# - Kritis (critical): Keduanya di bawah 60% atau drainase error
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
            "max_tokens": 150,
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
