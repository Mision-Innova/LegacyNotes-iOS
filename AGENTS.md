# Proyecto: iPad mini 1 (iOS 9.3.5) — Jailbreak, Optimización y Libreta/Grabadora con IA

## 1. Contexto y Objetivo
Darle una segunda vida a un **iPad mini 1ª generación (modelo 2012)** para convertirlo en una libreta inteligente con grabadora de voz y procesamiento con IA:
1. **Fase 1 (Sistema):** Realizar jailbreak, instalar utilidades base y desactivar servicios innecesarios para maximizar la fluidez y la RAM libre.
2. **Fase 2 (Software):** Construir una app ultraligera de notas manuscritas (lápiz capacitivo) + grabadora de audio nativa en iOS 9, conectada por Wi-Fi a un servidor local en **Python 3.11** (Windows) que procese audios y notas con IA.

## 2. Especificaciones del Hardware y Entorno
- **Dispositivo:** iPad mini 1ª generación (2012), chip **Apple A5 (32-bit ARMv7)**, **512 MB RAM**, pantalla 1024×768.
- **Versión de iOS:** **9.3.5 (13G36)** (modelo Wi-Fi).
- **Lápiz:** Capacitivo pasivo (el sistema lo detecta como entrada táctil estándar; sin sensibilidad a presión ni rechazo de palma por hardware).
- **PC de desarrollo:** Windows con **Python 3.11** en la carpeta `D:\Desarrollos IA\IpadMini`.

## 3. Arquitectura Acordada (Escenario 1)
- **Limitación técnica de iOS 9:** Safari de iOS 9 no soporta `getUserMedia` ni `MediaRecorder` para grabar micrófono desde la web. Además, 512 MB de RAM no permiten correr modelos de IA localmente.
- **Cliente (iPad mini 1):** App nativa minimalista en **Objective-C** (`UIKit` + `CoreGraphics` para lienzo + `AVAudioRecorder` para audio), compilada sin Mac local (vía GitHub Actions macOS runner o Theos) e instalada con **AppSync Unified**.
- **Servidor (Windows — Python 3.11):** API local (FastAPI/Flask) que recibe audio y capturas de notas por Wi-Fi, transcribe audio (`faster-whisper`), extrae texto manuscrito (OCR/Visión) y estructura apuntes con IA.

## 4. Plan de Trabajo y Estado Actual
- **Estado actual:** **Fase 1 COMPLETADA.** Listo para iniciar **Fase 2 — Paso 1 (Diseño y estructura del servidor local Python 3.11 + app nativa en Objective-C)**.
- **Resumen de Fase 1 ejecutada:**
  - Jailbreak **untethered** en iOS 9.3.5 mediante **Carbon** (`http://carbon.sep.lol`) + **`iocaste untether`** (Cydia permanente tras reinicios, sin dependencia de firma cada 7 días).
  - Instalados desde Cydia: **AppSync Unified** (`https://lukezgd.github.io/repo/`), **iCleaner** y **OpenSSH** (`root@192.168.1.12`, contraseña cambiada).
  - Optimización aplicada: limpieza con iCleaner, *Reducir movimiento*, *Reducir transparencia*, desactivada *Actualización en segundo plano* y Siri.
  - 14 apps nativas no usadas movidas de forma reversible a `/var/mobile/DisabledApps/` (conservando `Game Center.app`, `Preferences.app`, `Cydia.app`, `MobileSafari.app`, etc.).
- **Pasos de Fase 2 (Siguiente):**
  1. Crear el servidor local en Windows (**Python 3.11** + FastAPI) con endpoints de recepción de audio/imagen y procesamiento IA (`faster-whisper` + OCR/Visión).
  2. Crear el proyecto de la app nativa minimalista en **Objective-C** (`UIKit` + `CoreGraphics` + `AVAudioRecorder`, compatible con iOS 9.3.5 ARMv7 32-bit) y compilar el `.ipa` vía **GitHub Actions (macOS runner)**.
  3. Instalar el `.ipa` en el iPad (aprovechando **AppSync Unified** / SSH) y probar el flujo completo por Wi-Fi.

## 5. Reglas de Trabajo del Usuario
1. Instrucciones paso a paso detalladas (especificar PowerShell, rutas y herramientas).
2. Esperar confirmación (`OK` / `Listo`) después de cada paso antes de avanzar al siguiente.
3. Proveer siempre códigos completos en modificaciones y aplicar edición quirúrgica.
4. Análisis profundo sobre rapidez (3 escenarios y anticipación de errores).
5. Preferencia por **Python 3.11**.
