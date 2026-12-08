#!/bin/bash
# Script untuk menjalankan 9router, display, dan assistant secara bersamaan
# Tekan Ctrl+C untuk mematikan semuanya sekaligus.

cd "$(dirname "$0")" || exit 1

# Pastikan PATH mencakup npm global / .local / nvm jika dijalankan via systemd
export PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin:$HOME/.npm-global/bin:$PATH"

# Tunggu display server :0 siap (maksimal 30 detik)
echo "Menunggu display server :0..."
for i in {1..30}; do
    if [ -S /tmp/.X11-unix/X0 ]; then
        echo "Display server ditemukan."
        break
    fi
    sleep 1
done

export DISPLAY=:0
export XDG_RUNTIME_DIR=/run/user/$(id -u)

# Kill semua proses lama & bersihkan flag sisa sebelum start ulang
echo "Membersihkan proses lama..."
pkill -9 -f 'python3 display_ekspresi_pygame' 2>/dev/null
pkill -9 -f 'python3 assistant_ai' 2>/dev/null
pkill -9 -f '9router' 2>/dev/null
rm -f /tmp/assistant_mic_muted /tmp/smile_talk_hold /tmp/smile_listening /tmp/smile_talking
sleep 2

# Cari binary 9router
ROUTER_BIN=$(command -v 9router 2>/dev/null)
if [ -z "$ROUTER_BIN" ]; then
    for cand in "$HOME/.local/bin/9router" /usr/local/bin/9router /usr/bin/9router "$HOME/.npm-global/bin/9router" "$HOME"/.nvm/versions/node/*/bin/9router; do
        if [ -x "$cand" ]; then
            ROUTER_BIN="$cand"
            break
        fi
    done
fi

ROUTER_PID=""
start_router() {
    if [ -n "$ROUTER_BIN" ]; then
        echo "Menjalankan 9router di background ($ROUTER_BIN)..."
        "$ROUTER_BIN" --no-browser --skip-update -p 20128 > /tmp/9router.log 2>&1 &
        ROUTER_PID=$!
    else
        echo "PERINGATAN: 9router tidak ditemukan di PATH, lewati start 9router."
    fi
}

start_router

echo "Menjalankan Display Ekspresi Pygame..."
/usr/bin/python3 display_ekspresi_pygame.py > /tmp/display.log 2>&1 &
DISPLAY_PID=$!

# Beri jeda agar window display & 9router siap duluan
sleep 5

# Verifikasi display masih hidup
if kill -0 $DISPLAY_PID 2>/dev/null; then
    echo "Display berjalan (PID $DISPLAY_PID)"
else
    echo "Display gagal start, cek /tmp/display.log"
fi

start_assistant() {
    if [ -f .venv/bin/python3 ]; then
        .venv/bin/python3 assistant_ai.py > /tmp/assistant.log 2>&1 &
    else
        /usr/bin/python3 assistant_ai.py > /tmp/assistant.log 2>&1 &
    fi
    ASSISTANT_PID=$!
}

echo "Menjalankan Voice Assistant..."
start_assistant

# Trap Ctrl+C (SIGINT) dan matikan semua
trap "echo 'Mematikan sistem...'; kill $DISPLAY_PID $ASSISTANT_PID $ROUTER_PID 2>/dev/null; exit 0" SIGINT SIGTERM

# Pantau proses display, assistant, & 9router
while true; do
    if ! kill -0 $DISPLAY_PID 2>/dev/null; then
        echo "Logout terdeteksi. Menghentikan assistant & 9router, menahan sistem..."
        kill -9 $ASSISTANT_PID $ROUTER_PID 2>/dev/null
        pkill -9 -f 'assistant_ai' 2>/dev/null
        pkill -9 -f '9router' 2>/dev/null
        # Kunci script di sini agar systemd tetap menganggap running (tidak trigger Restart=always)
        while true; do sleep 3600; done
    fi
    if [ -n "$ROUTER_PID" ] && ! kill -0 $ROUTER_PID 2>/dev/null; then
        echo "9router berhenti, memulai ulang..."
        start_router
    fi
    if ! kill -0 $ASSISTANT_PID 2>/dev/null; then
        echo "Assistant berhenti, memulai ulang..."
        start_assistant
    fi
    sleep 2
done
