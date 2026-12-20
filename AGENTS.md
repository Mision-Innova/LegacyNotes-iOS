# Proyecto: iPad mini 1 & iPhone 6 — Jailbreak, Optimización y Libreta/Grabadora con IA

## 1. Contexto y Objetivo
Darle una segunda vida a dispositivos Apple antiguos convirtiéndolos en libretas y grabadoras inteligentes conectadas por Wi-Fi a un servidor local de IA en **Python 3.11** (Windows):
1. **Fase 1 (Sistema):** Jailbreak, utilidades base y optimización de RAM/almacenamiento.
2. **Fase 2 (Software):** App nativa ultraligera en **Objective-C** (`LegacyNotes`) con grabación de voz, cola offline y lienzo manuscrito, conectada a un servidor **FastAPI + `faster-whisper`** en Windows.

## 2. Especificaciones del Hardware y Entorno
- **iPhone 6 (`iPhone7,2`, A1549):** Chip **Apple A8 (64-bit ARM64)**, **1 GB RAM**, **iOS 12.5.8 (16H88)**. *(Dispositivo principal en producción con `LegacyNotes`).*
- **iPad mini 1ª gen (2012):** Chip **Apple A5 (32-bit ARMv7)**, **512 MB RAM**, pantalla 1024×768, **iOS 9.3.5 (13G36)**. *(Lápiz capacitivo pasivo).*
- **PC de desarrollo (Windows):** **Python 3.11.9**, `ffmpeg 8.1`, carpeta `D:\Desarrollos IA\IpadMini`, IP local `192.168.1.8` (perfil `Private`, regla de firewall TCP `8000`).
- **Repositorio GitHub:** `https://github.com/Mision-Innova/LegacyNotes-iOS` (compilación macOS vía GitHub Actions).

## 3. Arquitectura Implementada
- **Servidor (`D:\Desarrollos IA\IpadMini\server\`):**
  - [main.py](file:///D:/Desarrollos%20IA/IpadMini/server/main.py): API **FastAPI** con `faster-whisper` (`small`, `cpu`, `int8`, descarga automática de RAM tras `120s` de inactividad).
    - `GET /health`: Estado del servidor y modelo.
    - `POST /transcribe`: Convierte audio con `ffmpeg` a WAV 16 kHz mono, transcribe y guarda una sola vez en `notes/` (`.json` + `.txt`) y `uploads/`.
    - `POST /notes`: Guarda notas de texto y/o lienzo PNG.
    - `POST /notes/{note_id}/rename`: Renombra conservando la marca de tiempo (`YYYYMMDD_HHMMSS_id_Nombre.txt`).
    - `POST /notes/{note_id}/delete`: Elimina la entrada del listado (`notes/`), conservando `uploads/`.
    - `POST /shutdown`: Apaga el servidor de forma limpia.
    - `GET /`: Panel web con listado colapsable (`▼`/`▲`), `Nombre`, `Copiar`, `Borrar` y botón `Apagar servidor` (`#FF7F76`).
  - [start_server.ps1](file:///D:/Desarrollos%20IA/IpadMini/server/start_server.ps1): Cierra instancias previas en el puerto `8000`, inicia `uvicorn` y abre `http://localhost:8000` en el navegador.
  - Acceso directo en Menú Inicio: **`Servidor Notas y Voz`** (ícono `C:\Iconos e Imágenes\microfono.ico`).
- **App iOS (`D:\Desarrollos IA\IpadMini\ios_app\`):**
  - [ViewController.m](file:///D:/Desarrollos%20IA/IpadMini/ios_app/LegacyNotes/ViewController.m), [CanvasView.m](file:///D:/Desarrollos%20IA/IpadMini/ios_app/LegacyNotes/CanvasView.m), [AppDelegate.m](file:///D:/Desarrollos%20IA/IpadMini/ios_app/LegacyNotes/AppDelegate.m), [Info.plist](file:///D:/Desarrollos%20IA/IpadMini/ios_app/LegacyNotes/Info.plist), [project.yml](file:///D:/Desarrollos%20IA/IpadMini/ios_app/project.yml).
  - Diseño en tarjetas con paleta personalizada (`Grabar` `#FF7F76`, `Guardar Transcrip` `#12B7A4`, selector `Texto | Lápiz` y borde `#BDB7DB`), botón `IP` en barra superior, cola offline (`Documents/queue/`), soporte "Abrir en LegacyNotes" desde *Notas de voz* nativa e ícono personalizado (`Assets.xcassets/AppIcon.appiconset`).

## 4. Plan de Trabajo y Estado Actual
- **Estado actual:** **Fase 1 y Fase 2 (iPhone 6 + Servidor Python 3.11) COMPLETADAS y verificadas.**
- **Resumen ejecutado:**
  - **iPad mini 1 (iOS 9.3.5):** Jailbreak **untethered** (Carbon + `iocaste untether`), `AppSync Unified`, `iCleaner`, `OpenSSH` (`root@192.168.1.12`), 14 apps nativas movidas a `/var/mobile/DisabledApps/`.
  - **iPhone 6 (iOS 12.5.8):** Jailbreak con **Chimera** (`ChimeraPatch.ipa`) + **Sileo**, `AppSync Unified`, `OpenSSH` (`root@192.168.1.13`), app **`LegacyNotes`** (`arm64`) compilada en GitHub Actions e instalada y probada de extremo a extremo.
- **Siguientes pasos opcionales (futuro):**
  - Compilar variante 32-bit (`armv7`) de `LegacyNotes` para instalarla también en el **iPad mini 1 (iOS 9.3.5)** vía Theos + SDK 9.3.

## 5. Reglas de Trabajo del Usuario
1. Instrucciones paso a paso detalladas (especificar PowerShell, rutas y herramientas).
2. Esperar confirmación (`OK` / `Listo`) después de cada paso antes de avanzar al siguiente.
3. Proveer siempre códigos completos en modificaciones y aplicar edición quirúrgica.
4. Análisis profundo sobre rapidez (3 escenarios y anticipación de errores).
5. Preferencia por **Python 3.11**.
