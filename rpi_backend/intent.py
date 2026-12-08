"""Intent router lokal untuk smile Voice Assistant."""

STOP_WORDS = ("keluar", "berhenti", "selesai", "stop")
GREETING_WORDS = ("halo", "hai", "hello", "hy", "selamat", "pagi", "siang", "sore", "malam", "apa kabar", "kabar")
SENSOR_WORDS = ("status tanaman", "kondisi tanaman", "suhu", "kelembapan", "kelembaban", "ph", "cahaya", "ldr", "intensitas", "ph air", "nutrisi", "ec", "npk", "sensor", "data sensor")
ADVICE_WORDS = (
    "harus dilakukan", "apa yang harus", "bagaimana jika", "gimana kalau", "cara", "tips",
    "solusi", "kenapa", "mengapa", "sebab", "range", "rentang", "ideal", "ambang",
    "apa itu", "itu apa", "pengertian", "arti ", "maksud", "sebaiknya", "normalnya",
    "jika ", "kalau ", "saat ", "ketika ", "apabila ", "manusia", "tubuh", "jelaskan",
    "kapan", "fungsi", "tujuan", "kelebihan", "keunggulan", "boleh", "apakah", "?",
)
MASTER_WORDS = ("mode otomatis", "mode auto", "mode manual", "ubah ke auto", "ubah ke otomatis", "ubah ke manual", "cek mode", "status mode")
STOP_ALL_WORDS = ("matikan semua", "matikan semuanya", "stop semua", "hentikan semua", "nonaktifkan semua")
WATER_PUMP_WORDS = ("water pump", "waterpump", "pompa air", "pompa penyiraman", "penyiraman")
MIST_PUMP_WORDS = ("mist pump", "mistpump", "pompa kabut", "pompa pengkabutan", "kabut", "mist")
FILL_VALVE_WORDS = ("isi air", "solenoid", "pengisian air", "kran air", "fill valve", "valve")
DRAIN_WORDS = ("drainase", "drain", "kuras", "buang air", "saluran air", "pembuangan")
ON_WORDS = ("nyalakan", "hidupkan", "idupin", "aktifkan", "mulai", "sirami", "siram", "buka", "bukain", " on")
OFF_WORDS = ("matikan", "matiin", "hentikan", "stop", "nonaktifkan", "tutup", "tutupin", " off")
DRAIN_OPEN_WORDS = ("buka", "bukain", "open", "kuras", "buang air", "nyalakan", "hidupkan", "aktifkan")
DRAIN_CLOSE_WORDS = ("tutup", "tutupin", "close", "matikan", "nonaktifkan")
DRAIN_STOP_WORDS = ("stop", "berhenti", "hentikan")
CHAT_WORDS = (
    "tips", "cara", "kenapa", "mengapa", "sebab", "pupuk", "hama", "penyakit",
    "cabai", "tomat", "selada", "kangkung", "bayam", "obat", "tanya", "chat",
    "ngobrol", "marah", "sedih", "nangis", "senang", "mood", "ekspresi",
    "kering", "basah", "panas", "dingin", "harus gimana", "solusi", "bantu",
    "kampus", "panitia", "tingkat kampus", "oot", "nyeleneh", "random", "lucu",
    "masa depan", "belajar", "autostart", "systemd", "firebase", "debug", "bug",
    "sensor saja", "data sensor", "kerusakan", "tidak jalan", "list perintah",
    "mode tersembunyi", "racun", "bercanda", "tipuan", "hobi", "kontes",
    # Kata tanya & kata kunci teknis / penguji
    "apa", "siapa", "bagaimana", "gimana", "berapa", "apakah",
    "kelebihan", "keunggulan", "banding", "smart farming",
    "dual controller", "esp32", "raspberry", "rpi",
    "terputus", "koneksi", "offline", "tanpa internet", "internet",
    "protokol", "komunikasi", "latensi", "latency", "kecepatan",
    "fungsi", "tujuan", "alat", "komponen", "otomatis",
    "daya", "listrik", "baterai", "catu", "padam", "mati lampu",
    "beda", "perbedaan", "robot", "manusia", "kopi", "boba", "curhat",
    "galau", "cemberut", "gebetan"
)
ACTUATOR_QUERY_WORDS = ("aktuator", "status", "kondisi", "cek")
PLANT_CONTEXT_WORDS = ("tanaman", "sensor", "suhu", "kelembapan", "ph", "pompa", "siram", "air", "kabut", "cahaya", "ldr", "drainase", "solenoid", "semua", "mode", "otomatis", "manual")
UNKNOWN_REPLY = "Bisa ulangi pertanyaannya?"


def route_intent(text: str) -> dict:
    t = (text or "").lower().strip()
    if any(w in t for w in STOP_WORDS) and not any(w in t for w in PLANT_CONTEXT_WORDS):
        return {"type": "exit"}

    # Prioritas: sapaan/obrolan umum tanpa konteks tanaman -> ke Gemini
    if any(w in t for w in GREETING_WORDS):
        if not any(w in t for w in PLANT_CONTEXT_WORDS):
            return {"type": "chat", "query": t}

    if any(w in t for w in STOP_ALL_WORDS):
        return {"type": "stop_all"}

    if any(w in t for w in MASTER_WORDS):
        if "manual" in t:
            return {"type": "master", "auto": False}
        if "otomatis" in t or "auto" in t:
            return {"type": "master", "auto": True}
        return {"type": "master_status"}

    is_question = any(w in t for w in ADVICE_WORDS)

    if not is_question and any(w in t for w in DRAIN_WORDS):
        if any(w in t for w in DRAIN_STOP_WORDS):
            return {"type": "drain", "cmd": "stop"}
        if any(w in t for w in DRAIN_OPEN_WORDS):
            return {"type": "drain", "cmd": "open"}
        if any(w in t for w in DRAIN_CLOSE_WORDS):
            return {"type": "drain", "cmd": "close"}
        return {"type": "drain_status"}

    if not is_question:
        for target, words in (("water", WATER_PUMP_WORDS), ("mist", MIST_PUMP_WORDS), ("fill", FILL_VALVE_WORDS)):
            if any(w in t for w in words):
                state = True if any(w in t for w in ON_WORDS) else False if any(w in t for w in OFF_WORDS) else None
                if state is not None:
                    return {"type": "actuator", "target": target, "state": state}
                if any(w in t for w in ACTUATOR_QUERY_WORDS):
                    return {"type": "actuator_status", "target": target}
        if t.strip() in ("siram", "siram tanaman", "sirami tanaman", "tolong siram", "tolong sirami"):
            return {"type": "actuator", "target": "water", "state": True}

    if any(w in t for w in SENSOR_WORDS) and not is_question:
        return {"type": "sensor"}

    if t:
        return {"type": "chat", "query": t}

    return {"type": "unknown"}


def local_answer(intent: dict, db) -> str | None:
    kind = intent["type"]
    if kind == "sensor":
        from firebase_client import describe_sensors
        return describe_sensors(db.get_sensors())
    if kind == "actuator_status":
        target = intent["target"]
        act = db.get_actuators()
        if target == "fill":
            value = act.get("fill_valve")
            return f"Solenoid pengisian air sekarang {'aktif' if value else 'mati'}."
        value = act.get(f"{target}_pump")
        state = "aktif" if value else "mati"
        return f"Pompa {target} sekarang {state}."
    if kind == "drain_status":
        state = db.get_drain_state()
        return f"Status drainase sekarang {state}."
    if kind == "master_status":
        is_auto = db.get_master()
        return f"Sistem sekarang dalam mode {'AUTO' if is_auto else 'MANUAL'}."
    return None
