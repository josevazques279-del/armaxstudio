# ArmaxStudio

**ArmaxStudio** es tu propio estudio de creación de mundos 3D nativo para **iPhone y iPad (`.ipa`)**, escrito 100% desde cero en **Swift, SwiftUI y SceneKit (Metal)** — sin copiar código de terceros, sin telemetría y sin servidores externos.

## Características
- **Viewport 3D nativo (SceneKit / Metal):** cámara orbital táctil, selección de objetos con un toque, iluminación dinámica día/noche (`ClockTime`), niebla y materiales PBR (`Plastic`, `SmoothPlastic`, `Metal`, `Neon`, `Wood`, `Glass`).
- **Explorer y Properties:** jerarquía estilo Studio (`Workspace`, `Lighting`, `ServerScriptService`, `Part`, `SpawnLocation`, `PointLight`, `Script`), inserción rápida de bloques/esferas/cilindros/cuñas, edición en vivo de posición, tamaño, rotación, color, transparencia, `Anchored` y `CanCollide`, más Deshacer/Rehacer.
- **Modo Play con física real y personaje jugable:** activa la gravedad y colisiones, aparece tu personaje en `SpawnLocation` con **joystick virtual táctil y botón de salto**, y al pulsar **Stop** restaura la escena exactamente como estaba.
- **Editor de Scripts + motor ArmaxScript integrado:** ejecuta comandos estilo Luau al pulsar **Play** (`print`, `spin`, `bob`, `setColor`, `setPosition`, `setSize`, `setTransparency`, `setClockTime`) y muestra la salida en la consola **Output**.
- **Plantillas y soporte `.rbxlx`:** incluye plantillas (**Baseplate**, **Obby Starter**, **Neon Arena**), guardado local automático, e importación/exportación de archivos `.rbxlx` (XML).
- **100% privado:** cero telemetría, cero trackers, cero cuentas obligatorias.

## Compilación automática del `.ipa`
Cada push a `main` o ejecución manual en **Actions → Build ArmaxStudio IPA** compila automáticamente `ArmaxStudio-1.0.0-ios.ipa` en `macos-latest` (firmado ad-hoc para **SideStore**, **AltStore**, **Sideloadly**, **Feather**, **KSign** o **TrollStore**).

## Cambiar el ícono después
Coloca tu propio PNG de `1024x1024` en:
`Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`
y vuelve a ejecutar el workflow de GitHub Actions.
