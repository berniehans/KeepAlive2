<h1 align="center">KeepAlive2</h1>

<p align="center">Proyecto personal de automatización para Windows</p>

<p align="center">
  <img src="https://img.shields.io/badge/Plataforma-Windows-2563eb?style=flat-square" alt="Plataforma Windows" />
  <img src="https://img.shields.io/badge/Formato-CMD-0f766e?style=flat-square" alt="Formato CMD" />
</p>

**KeepAlive2** combina un archivo por lotes, Windows PowerShell 5.1 y funciones nativas de Windows en C#. El código identifica la interfaz como *PAC-GHOST KEEPALIVE — Retro Arcade Edition*.

[Qué hace](#qué-hace) · [Qué no hace](#qué-no-hace) · [Límites](#límites) · [Vista ilustrativa](#vista-ilustrativa)

## Qué hace

| Componente | Comportamiento observado en el código |
| --- | --- |
| **Arranque** | El lanzador CMD abre PowerShell y carga el bloque PowerShell del mismo archivo. |
| **Energía** | Consulta el plan activo, distingue entre batería y corriente y solicita temporalmente que el sistema y la pantalla sigan activos. |
| **Actividad** | Mide la inactividad de la sesión y genera pulsaciones sintéticas. La aplicación en primer plano puede recibirlas. |
| **Consola** | Anima un fantasma, ofrece temas de color y muestra el estado, el tiempo de sesión y un contador. En ventanas pequeñas muestra una línea compacta. |
| **Cierre** | Libera la solicitud de energía e intenta restaurar el estado de la consola durante la salida normal. |

## Qué no hace

- **Políticas de Windows.** Lee valores relacionados con el bloqueo y el protector de pantalla. La revisión no identificó cambios al Registro ni al plan de energía.
- **Apagado de la PC.** La opción «Auto-Off» finaliza el script. Windows sigue encendido.
- **Red o persistencia.** La revisión no identificó conexiones de red ni instalación de tareas programadas.

## Límites

- El contador registra los envíos del script. No verifica si la aplicación en primer plano los procesó ni si se produjo un bloqueo.
- Si fallan las funciones nativas, las operaciones que dependen de ellas dejan de estar disponibles. El envío de pulsaciones puede continuar.
- El análisis se hizo leyendo el código. El comportamiento en ejecución y la compatibilidad entre terminales quedan por verificar. El repositorio contiene esta documentación y el archivo original se conserva en Google Drive.

## Vista ilustrativa

Maqueta estática de la consola con datos de ejemplo.

```text
┌──────────────────────────────────────────┐
│       PAC-GHOST · RETRO ARCADE EDITION   │
├──────────────────────────────────────────┤
│         ▄████▄       Estado      PAUSA   │
│        █  ▪ ▪ █      Sesión   00:04:32   │
│        ████████      Pulsos          0   │
│        ▀ ▀▀ ▀▀                           │
└──────────────────────────────────────────┘
```
