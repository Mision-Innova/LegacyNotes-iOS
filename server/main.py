"""Servidor local FastAPI para recibir notas y audios desde iPhone 6 / iPad mini 1
y transcribirlos localmente con faster-whisper, liberando RAM tras inactividad.
"""

from __future__ import annotations

import gc
import json
import os
import re
import subprocess
import tempfile
import threading
import uuid
from datetime import datetime
from pathlib import Path
from typing import Any

from fastapi import Body, FastAPI, File, Form, HTTPException, UploadFile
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

SAFE_ID_RE = re.compile(r"^[A-Za-z0-9_-]+$")

app = FastAPI(title="iOS Legacy Notes & Voice Server", version="1.2.0")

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


def slugify_title(title: str) -> str:
    """Convierte un titulo en un sufijo seguro para el nombre de archivo."""
    clean = re.sub(r"[^A-Za-z0-9_-]+", "_", title.strip(), flags=re.ASCII)
    clean = re.sub(r"_+", "_", clean).strip("_")
    return clean[:48]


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
    title: str = "",
) -> dict[str, Any]:
    """Guarda metadatos y texto de la nota una sola vez en JSON y TXT."""
    created_at = datetime.now().isoformat(timespec="seconds")
    record: dict[str, Any] = {
        "id": note_id,
        "title": title,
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


@app.post("/notes/{note_id}/rename")
def rename_note(note_id: str, payload: dict[str, Any] = Body(...)) -> dict[str, Any]:
    """Actualiza el titulo de una conversacion manteniendo su marca de tiempo en el archivo."""
    if not SAFE_ID_RE.match(note_id):
        raise HTTPException(status_code=400, detail="ID invalido.")

    old_json = NOTES_DIR / f"{note_id}.json"
    if not old_json.exists():
        raise HTTPException(status_code=404, detail="Nota no encontrada.")

    new_title = str(payload.get("title", "")).strip()
    record = json.loads(old_json.read_text(encoding="utf-8"))

    # Conserva el prefijo YYYYMMDD_HHMMSS_hex6 y anade o actualiza el slug del nombre
    parts = note_id.split("_")
    base_prefix = "_".join(parts[:3]) if len(parts) >= 3 else note_id
    slug = slugify_title(new_title)
    new_id = f"{base_prefix}_{slug}" if slug else base_prefix

    record["id"] = new_id
    record["title"] = new_title

    old_txt = NOTES_DIR / f"{note_id}.txt"
    new_json = NOTES_DIR / f"{new_id}.json"
    new_txt = NOTES_DIR / f"{new_id}.txt"

    new_json.write_text(json.dumps(record, ensure_ascii=False, indent=2), encoding="utf-8")
    if old_json != new_json and old_json.exists():
        old_json.unlink()

    if old_txt.exists():
        if old_txt != new_txt:
            old_txt.replace(new_txt)
    else:
        new_txt.write_text(record.get("text", ""), encoding="utf-8")

    return {"ok": True, "note": record}


@app.post("/notes/{note_id}/delete")
def delete_note(note_id: str) -> dict[str, Any]:
    """Elimina solo la entrada del listado (JSON y TXT), conservando los archivos subidos."""
    if not SAFE_ID_RE.match(note_id):
        raise HTTPException(status_code=400, detail="ID invalido.")

    json_path = NOTES_DIR / f"{note_id}.json"
    txt_path = NOTES_DIR / f"{note_id}.txt"
    if not json_path.exists() and not txt_path.exists():
        raise HTTPException(status_code=404, detail="Nota no encontrada.")

    if json_path.exists():
        json_path.unlink()
    if txt_path.exists():
        txt_path.unlink()
    return {"ok": True, "deleted": note_id}


@app.post("/shutdown")
def shutdown_server() -> dict[str, Any]:
    """Apaga el servidor local de forma limpia tras responder al navegador."""
    timer = threading.Timer(0.4, lambda: os._exit(0))
    timer.daemon = True
    timer.start()
    return {"ok": True, "message": "Apagando servidor..."}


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
    """Interfaz web con listado colapsable, renombrado con marca de tiempo y boton de copiar."""
    return """<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Notas y Transcripcion Local</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; max-width: 820px; margin: 24px auto; padding: 0 16px; background: #f5f7fa; color: #1e293b; }
    .card { background: #fff; border: 1px solid #e2e8f0; border-radius: 12px; padding: 14px 16px; margin-bottom: 12px; box-shadow: 0 1px 3px rgba(0,0,0,0.05); }
    .btn { background: #12B7A4; color: #fff; border: 0; padding: 7px 12px; border-radius: 8px; font-size: 13px; font-weight: 600; cursor: pointer; }
    .btn-sec { background: #475569; }
    .topbar { display: flex; align-items: center; justify-content: space-between; margin-bottom: 14px; }
    .topbar h2 { margin: 0; }
    .btn-ren { background: #BDB7DB; color: #1e1b4b; }
    .btn-del { background: #FF7F76; color: #fff; }
    .btn-tog { background: #f1f5f9; color: #334155; font-size: 14px; padding: 6px 10px; }
    .row { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
    .title-wrap { flex: 1; min-width: 0; }
    .title { font-size: 15px; font-weight: 600; color: #0f172a; word-break: break-word; }
    .meta { color: #64748b; font-size: 12px; margin-top: 2px; }
    .actions { display: flex; align-items: center; gap: 6px; flex-shrink: 0; }
    .body { display: none; margin-top: 12px; padding-top: 10px; border-top: 1px solid #e2e8f0; }
    .body.open { display: block; }
    pre { white-space: pre-wrap; background: #f8fafc; padding: 12px; border-radius: 8px; border: 1px solid #BDB7DB; margin: 0; font-family: inherit; font-size: 14px; line-height: 1.5; }
  </style>
</head>
<body>
  <div class="topbar">
    <h2>Notas y Transcripciones</h2>
    <button class="btn btn-del" onclick="shutdownServer()">Apagar servidor</button>
  </div>
  <div class="card">
    <form id="uploadForm" style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;">
      <input type="file" name="audio" accept="audio/*" required>
      <button class="btn" type="submit">Transcribir audio</button>
      <span id="status" style="font-size:13px;color:#64748b;"></span>
    </form>
  </div>
  <div id="notes"></div>
  <script>
    const openIds = new Set();
    let notesCache = [];

    function esc(s) {
      return (s || '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
    }

    function renderNotes() {
      const box = document.getElementById('notes');
      box.innerHTML = notesCache.map((n, idx) => {
        const isOpen = openIds.has(n.id);
        const label = n.title ? `${n.created_at.replace('T', ' ')} · ${n.title}` : `${n.created_at.replace('T', ' ')} · Sin titulo`;
        const meta = `${n.device || 'iOS'}${n.duration_sec ? ' · ' + n.duration_sec + 's' : ''} · ${n.id}.txt`;
        return `
          <div class="card">
            <div class="row">
              <div class="title-wrap">
                <div class="title">${esc(label)}</div>
                <div class="meta">${esc(meta)}</div>
              </div>
              <div class="actions">
                <button class="btn btn-ren" onclick="renameNote(${idx})">Nombre</button>
                <button class="btn btn-sec" id="cp-${idx}" onclick="copyNote(${idx})">Copiar</button>
                <button class="btn btn-del" onclick="deleteNote(${idx})">Borrar</button>
                <button class="btn btn-tog" onclick="toggleNote('${n.id}')">${isOpen ? '▲' : '▼'}</button>
              </div>
            </div>
            <div class="body ${isOpen ? 'open' : ''}">
              <pre>${esc(n.text || '(Solo imagen)')}</pre>
            </div>
          </div>
        `;
      }).join('');
    }

    async function loadNotes() {
      const res = await fetch('/notes');
      const data = await res.json();
      notesCache = data.notes || [];
      renderNotes();
    }

    function toggleNote(id) {
      if (openIds.has(id)) openIds.delete(id);
      else openIds.add(id);
      renderNotes();
    }

    async function copyNote(idx) {
      const text = notesCache[idx]?.text || '';
      try {
        await navigator.clipboard.writeText(text);
      } catch {
        const ta = document.createElement('textarea');
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        document.execCommand('copy');
        document.body.removeChild(ta);
      }
      const btn = document.getElementById(`cp-${idx}`);
      if (btn) {
        btn.textContent = '¡Copiado!';
        setTimeout(() => { btn.textContent = 'Copiar'; }, 1200);
      }
    }

    async function renameNote(idx) {
      const n = notesCache[idx];
      if (!n) return;
      const newTitle = prompt('Nombre para complementar esta conversacion:', n.title || '');
      if (newTitle === null) return;
      const res = await fetch(`/notes/${encodeURIComponent(n.id)}/rename`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ title: newTitle })
      });
      const data = await res.json();
      if (data.ok) {
        if (openIds.has(n.id)) {
          openIds.delete(n.id);
          openIds.add(data.note.id);
        }
        await loadNotes();
      }
    }

    async function deleteNote(idx) {
      const n = notesCache[idx];
      if (!n) return;
      if (!confirm('¿Borrar esta entrada del listado?')) return;
      const res = await fetch(`/notes/${encodeURIComponent(n.id)}/delete`, { method: 'POST' });
      const data = await res.json();
      if (data.ok) {
        openIds.delete(n.id);
        await loadNotes();
      }
    }

    async function shutdownServer() {
      try {
        await fetch('/shutdown', { method: 'POST' });
      } catch {}
      window.open('', '_self');
      window.close();
      document.body.innerHTML = '<div class="card"><h3>Servidor apagado</h3><p>Ya puedes cerrar esta pestaña.</p></div>';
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
