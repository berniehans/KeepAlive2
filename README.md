<p align="center">
  <img src="assets/keepalive2-header.svg" width="100%" alt="KeepAlive2 — PAC-GHOST KEEPALIVE · Retro Arcade Edition" />
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Plataforma-Windows-2563eb?style=flat-square" alt="Plataforma Windows" />
  <img src="https://img.shields.io/badge/Formato-CMD_%2B_PowerShell_5.1-0f766e?style=flat-square" alt="Formato CMD + PowerShell 5.1" />
  <img src="https://img.shields.io/badge/Win32-P%2FInvoke_C%23-4f46e5?style=flat-square" alt="Win32 P/Invoke C#" />
  <img src="https://img.shields.io/badge/Dependencias-Ninguna_(1_archivo)-16a34a?style=flat-square" alt="Sin dependencias externas" />
</p>

<p align="center">
  <a href="#vista-previa">Vista previa</a> ·
  <a href="#capacidades">Capacidades</a> ·
  <a href="#uso-rápido">Uso rápido</a> ·
  <a href="#atajos-en-vivo">Atajos y temas</a> ·
  <a href="#cómo-funciona">Cómo funciona</a> ·
  <a href="#qué-no-hace">Límites</a>
</p>

**KeepAlive2** (`keepalive2.cmd`) es una utilidad portable anti-inactividad para Windows empacada en un único archivo políglota (Batch + Windows PowerShell 5.1 + helpers Win32 en C#). Su interfaz de consola (*PAC-GHOST KEEPALIVE — Retro Arcade Edition*) combina animaciones pixel-art en TrueColor con controles en vivo de energía, ritmo y temporizador de cierre.

## Vista previa

<p align="center">
  <img src="assets/keepalive2-preview.svg" width="840" alt="Vista previa de PAC-GHOST KEEPALIVE en Windows Terminal" />
</p>

<p align="center">
  <sub>Representación vectorial con datos de ejemplo de la interfaz real de 62×25 (con borde inferior en fila 25). Si la ventana baja de <code>62×26</code> cambia a una línea compacta; si no hay soporte VT100 degrada a texto plano.</sub>
</p>

## Capacidades

| Componente | Comportamiento en `keepalive2.cmd` |
| --- | --- |
| **Arranque políglota** | Un único `.cmd` cambia la página de códigos a UTF-8, invoca PowerShell 5.1 y ejecuta el bloque del mismo archivo sin instaladores ni archivos auxiliares. |
| **Anti-suspensión Win32** | Usa `SetThreadExecutionState` (`ES_SYSTEM_REQUIRED` y `ES_DISPLAY_REQUIRED`) para solicitar que Windows y la pantalla sigan activos mientras no esté pausado. |
| **Modo Smart** | Consulta la inactividad real de la sesión con `GetLastInputInfo` y espera a que falte actividad tanto del usuario como del propio script; pospone el pulso si hay una tecla modificadora presionada (`Shift`/`Ctrl`/`Alt`/`Win`). |
| **Ritmo Humano (`±25%`)** | Alterna intervalos con variación aleatoria acotada (entre `5s` y `3600s`, respetando el margen de seguridad frente al límite de Windows) o permite modo fijo. |
| **Modo Auto-PC** | Lee el plan de energía activo (AC o batería), protector de pantalla (`HKCU`) y política de inactividad (`HKLM`), y calcula un intervalo base conservador (refrescado cada 60 s). |
| **TUI Retro Arcade** | Renderiza a ~10 FPS un fantasma pixel-art `14×14` en medio-bloques TrueColor con estrellas, estela, sombra dinámica, barra de progreso y tabla de telemetría en dos columnas. |
| **Cierre limpio** | Al salir (manualmente o por `Auto-Off`), libera la solicitud de energía, restaura cursor, codificación, título de ventana y libera el objeto COM `WScript.Shell`. |

## Uso rápido

Puedes hacer **doble clic** sobre `keepalive2.cmd`: se abre un menú con cuenta regresiva de **5 segundos** que inicia por defecto en `2m + Smart + Humano`, y ajusta automáticamente la ventana a `66×28` (Windows Terminal o CMD clásico).

También admite ejecución directa por línea de comandos:

```bat
:: Menú interactivo con inicio automático en 5 s (2m + Humano)
keepalive2.cmd

:: Modo Auto-PC adaptado al límite de energía/bloqueo de Windows
keepalive2.cmd auto
keepalive2.cmd auto 18:00

:: Intervalo directo (y opcionalmente temporizador Auto-Off)
keepalive2.cmd 45s
keepalive2.cmd 2m 2h30m
keepalive2.cmd 90 18:00

:: Ejecutar en la ventana actual sin redimensionar
keepalive2.cmd --inline auto

:: Mostrar ayuda completa
keepalive2.cmd --help
```

**Rangos aceptados:**

- **Intervalo:** de `5s` a `3600s` (`1h`) en segundos, `m`, `h` o formato combinado (por ejemplo `45`, `45s`, `2m`, `1m30s`).
- **Auto-Off:** duración (`2h`, `1.5h`, `90m`, `2h30m`, hasta `72h`), hora de reloj `HH:mm` (por ejemplo `18:00`) o `0` para desactivar.

## Atajos en vivo

| Tecla | Acción |
| --- | --- |
| `+` / `-` / `↑` / `↓` | Ajusta el intervalo base en `±10s` (desactiva Auto-PC). |
| `P` / `Espacio` | Pausa o reanuda el ciclo (al pausar libera `SetThreadExecutionState`). |
| `F` | Dispara un pulso manual inmediato si no está pausado. |
| `S` | Alterna el modo **Smart** (detección real de inactividad del sistema). |
| `H` | Alterna el modo **Humano** (`±25%` de jitter) frente a intervalo fijo. |
| `A` | Alterna el modo **Auto-PC** calculado a partir de los tiempos de Windows. |
| `C` | Cambia el tema visual del fantasma. |
| `K` | Alterna la tecla sintética enviada (`F16` ↔ `F15`). |
| `T` | Configura o elimina el temporizador **Auto-Off** sin reiniciar. |
| `Q` / `Esc` / `Ctrl+C` | Sale limpiamente y restaura el estado de la consola. |

## Temas de fantasma

| Tema | Color cuerpo | Brillo | Comportamiento |
| --- | --- | --- | --- |
| `INKY` | `#00E6FF` | `#A0FFFF` | Fijo (cian) |
| `BLINKY` | `#FF2D2D` | `#FF9696` | Fijo (rojo) |
| `PINKY` | `#FF8CFF` | `#FFD7FF` | Fijo (magenta) |
| `CLYDE` | `#FFAF37` | `#FFE69B` | Fijo (naranja) |
| `ARCADE` | Rotativo | Rotativo | Cambia de fantasma en cada pulso |

## Cómo funciona

```mermaid
flowchart LR
    A["keepalive2.cmd (lanzador CMD)"] --> B["PowerShell 5.1 (UTF-8)"]
    B --> C["GhostNative (Win32 P/Invoke C#)"]
    C --> D["Bucle ~10 FPS"]
    D --> E["Render TUI 62×25"]
    D --> F["SendKeys F16 / F15"]
    D --> G["Cierre limpio (finally)"]
```

## Qué no hace

- **Políticas de Windows.** Solo lee valores relacionados con el plan de energía, el bloqueo por inactividad y el protector de pantalla; no modifica el Registro ni altera el plan de energía.
- **Apagado de la PC.** La opción **Auto-Off** finaliza el script de forma ordenada; Windows permanece encendido.
- **Red o persistencia.** No abre conexiones de red ni instala tareas programadas, servicios o entradas de inicio.

## Límites

- El contador registra las pulsaciones **enviadas** por el script; no verifica si la aplicación en primer plano las procesó ni si el equipo llegó a bloquearse.
- Las teclas sintéticas (`F16` / `F15`) se envían mediante `WScript.Shell.SendKeys` y pueden ser recibidas por la ventana en primer plano.
- Si `Add-Type` falla y no es posible cargar los helpers nativos (`GhostNative`), se desactivan la consulta de inactividad real, los tiempos de energía, la solicitud `SetThreadExecutionState` y el modo VT100; el envío por temporizador fijo y la vista en texto plano pueden seguir funcionando.
- Pensado para Windows Terminal o CMD clásico en Windows con PowerShell 5.1 disponible.
