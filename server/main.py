"""Servidor local FastAPI para recibir notas y audios desde iPhone 6 / iPad mini 1
y transcribirlos localmente con faster-whisper, liberando RAM tras inactividad.
"""

from __future__ import annotations

import gc
import json
import os
import subprocess
import tempfile
import threading
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.responses import HTMLResponse
from faster_whisper import WhisperModel

BASE_DIR = Path(__file__).resolve().parent
NOTES_DIR = BASE_DIR / "notes"
UPLOADS_DIR = BASE_DIR / "uploads"
NOTES_DIR.mkdir(parents=True, exist_ok=True)
UPLOADS_DIR.mkdir(parents=True, exist_ok=True)

WHISPER_MODEL_NAME = os.getenv("WHISPER_MODEL", "small")
WHISPER_DEVICE = os.getenv("WHISPER_DEVICE", "cpu")
WHISPER_COMPUTE = os.getenv("WHISPER_COMPUTE", "int8")
IDLE_UNLOAD_SECONDS = int(os.getenv("IDLE_UNLOAD_SECONDS", "120"))

app = FastAPI(title="iOS Legacy Notes & Voice Server", version="1.1.0")

_model: WhisperModel | None = None
_model_lock = threading.Lock()
_unload_timer: threading.Timer | None = None


def _unload_model() -> None:
    """Libera el modelo Whisper de la RAM tras inactividad."""
    global _model
    with _model_lock:
        if _model is not None:
            _model = None
            gc.collect()


def _schedule_unload() -> None:
    """Reinicia el temporizador de liberacion de RAM."""
    global _unload_timer
    if _unload_timer is not None:
        _unload_timer.cancel()
    if IDLE_UNLOAD_SECONDS > 0:
        _unload_timer = threading.Timer(IDLE_UNLOAD_SECONDS, _unload_model)
        _unload_timer.daemon = True
        _unload_timer.start()


def get_model() -> WhisperModel:
    """Carga el modelo Whisper bajo demanda y programa su liberacion."""
    global _model
    with _model_lock:
        if _model is None:
            _model = WhisperModel(
                WHISPER_MODEL_NAME,
                device=WHISPER_DEVICE,
                compute_type=WHISPER_COMPUTE,
            )
        _schedule_unload()
        return _model


def convert_to_wav_16k(src_path: Path, dst_path: Path) -> None:
    """Convierte cualquier audio (.m4a, .caf, .mp3, etc.) a WAV mono 16 kHz con ffmpeg."""
    cmd = [
        "ffmpeg",
        "-y",
        "-i",
        str(src_path),
        "-ac",
        "1",
        "-ar",
        "16000",
        "-c:a",
        "pcm_s16le",
        str(dst_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        raise RuntimeError(f"ffmpeg error: {proc.stderr[-400:]}")


def save_note_record(
    note_id: str,
    text: str,
    device_name: str,
    audio_filename: str | None = None,
    image_filename: str | None = None,
    duration_sec: float | None = None,
) -> dict[str, Any]:
    """Guarda metadatos y texto de la nota una sola vez en JSON y TXT."""
    created_at = datetime.now().isoformat(timespec="seconds")
    record: dict[str, Any] = {
        "id": note_id,
        "created_at": created_at,
        "device": device_name,
        "text": text,
        "audio_file": audio_filename,
        "image_file": image_filename,
        "duration_sec": duration_sec,
    }
    (NOTES_DIR / f"{note_id}.json").write_text(
        json.dumps(record, ensure_ascii=False, indent=2),
        encoding="utf-8",
    )
    (NOTES_DIR / f"{note_id}.txt").write_text(text, encoding="utf-8")
    return record


@app.get("/health")
def health() -> dict[str, Any]:
    """Endpoint ligero para comprobar conectividad Wi-Fi desde iOS."""
    return {
        "status": "ok",
        "model": WHISPER_MODEL_NAME,
        "model_loaded": _model is not None,
        "device": WHISPER_DEVICE,
        "compute_type": WHISPER_COMPUTE,
    }


@app.post("/transcribe")
async def transcribe_audio(
    audio: UploadFile = File(...),
    language: str = Form("es"),
    device_name: str = Form("iOS"),
    note_text: str = Form(""),
    save_note: bool = Form(True),
) -> dict[str, Any]:
    """Recibe un audio, lo transcribe con faster-whisper y guarda la nota una sola vez."""
    note_id = f"{datetime.now().strftime('%Y%m%d_%H%M%S')}_{uuid.uuid4().hex[:6]}"
    suffix = Path(audio.filename or "recording.m4a").suffix or ".m4a"
    raw_audio_path = UPLOADS_DIR / f"{note_id}{suffix}"

    content = await audio.read()
    if not content:
        raise HTTPException(status_code=400, detail="El archivo de audio esta vacio.")
    raw_audio_path.write_bytes(content)

    with tempfile.TemporaryDirectory() as tmpdir:
        wav_path = Path(tmpdir) / f"{note_id}.wav"
        try:
            convert_to_wav_16k(raw_audio_path, wav_path)
        except Exception as exc:
            raise HTTPException(status_code=422, detail=str(exc)) from exc

        model = get_model()
        segments, info = model.transcribe(
            str(wav_path),
            language=language or None,
            vad_filter=True,
            beam_size=5,
        )
        transcript = " ".join(seg.text.strip() for seg in segments if seg.text.strip()).strip()
        _schedule_unload()

    duration_sec = round(float(info.duration), 2) if info.duration else None
    if save_note:
        combined_text = transcript
        if note_text.strip():
            combined_text = f"{note_text.strip()}\n\n[Transcripcion]\n{transcript}".strip()
        save_note_record(
            note_id=note_id,
            text=combined_text,
            device_name=device_name,
            audio_filename=raw_audio_path.name,
            duration_sec=duration_sec,
        )

    return {
        "ok": True,
        "note_id": note_id,
        "text": transcript,
        "language": info.language,
        "duration_sec": duration_sec,
    }


@app.post("/notes")
async def save_note(
    note_text: str = Form(""),
    device_name: str = Form("iOS"),
    image: UploadFile | None = File(None),
) -> dict[str, Any]:
    """Guarda una nota de texto y/o imagen de lienzo manuscrito enviada desde iOS."""
    note_id = f"{datetime.now().strftime('%Y%m%d_%H%M%S')}_{uuid.uuid4().hex[:6]}"
    image_name: str | None = None

    if image is not None:
        img_bytes = await image.read()
        if img_bytes:
            suffix = Path(image.filename or "canvas.png").suffix or ".png"
            img_path = UPLOADS_DIR / f"{note_id}{suffix}"
            img_path.write_bytes(img_bytes)
            image_name = img_path.name

    if not note_text.strip() and not image_name:
        raise HTTPException(status_code=400, detail="Debes enviar texto o imagen.")

    record = save_note_record(
        note_id=note_id,
        text=note_text.strip(),
        device_name=device_name,
        image_filename=image_name,
    )
    return {"ok": True, "note": record}


@app.get("/notes")
def list_notes() -> dict[str, Any]:
    """Lista todas las notas y transcripciones guardadas (mas recientes primero)."""
    items: list[dict[str, Any]] = []
    for json_file in sorted(NOTES_DIR.glob("*.json"), reverse=True):
        try:
            items.append(json.loads(json_file.read_text(encoding="utf-8")))
        except Exception:
            continue
    return {"ok": True, "count": len(items), "notes": items}


@app.get("/", response_class=HTMLResponse)
def dashboard() -> str:
    """Interfaz web simple para probar subida/transcripcion y revisar notas desde el PC o iOS."""
    return """<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Notas y Transcripcion Local</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; max-width: 780px; margin: 24px auto; padding: 0 16px; background: #f5f7fa; color: #111; }
    .card { background: #fff; border: 1px solid #e5e7eb; border-radius: 12px; padding: 16px; margin-bottom: 16px; box-shadow: 0 1px 3px rgba(0,0,0,0.05); }
    button { background: #2563eb; color: #fff; border: 0; padding: 10px 16px; border-radius: 8px; font-size: 15px; cursor: pointer; }
    pre { white-space: pre-wrap; background: #f8fafc; padding: 12px; border-radius: 8px; border: 1px solid #e2e8f0; }
    .meta { color: #64748b; font-size: 13px; margin-bottom: 6px; }
  </style>
</head>
<body>
  <h2>Servidor Local de Notas y Transcripcion</h2>
  <div class="card">
    <form id="uploadForm">
      <input type="file" name="audio" accept="audio/*" required>
      <button type="submit">Transcribir audio</button>
    </form>
    <p id="status"></p>
  </div>
  <div id="notes"></div>
  <script>
    async function loadNotes() {
      const res = await fetch('/notes');
      const data = await res.json();
      const box = document.getElementById('notes');
      box.innerHTML = data.notes.map(n => `
        <div class="card">
          <div class="meta">${n.created_at} · ${n.device}${n.duration_sec ? ' · ' + n.duration_sec + 's' : ''}</div>
          <pre>${(n.text || '(Solo imagen)').replace(/</g, '&lt;')}</pre>
        </div>
      `).join('');
    }
    document.getElementById('uploadForm').onsubmit = async (e) => {
      e.preventDefault();
      document.getElementById('status').textContent = 'Transcribiendo...';
      const fd = new FormData(e.target);
      const res = await fetch('/transcribe', { method: 'POST', body: fd });
      const data = await res.json();
      document.getElementById('status').textContent = data.ok ? 'Listo!' : (data.detail || 'Error');
      loadNotes();
    };
    loadNotes();
  </script>
</body>
</html>"""
