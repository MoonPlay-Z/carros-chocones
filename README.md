# CHOCONES — Carritos chocones

Juego de combate y carreras de autos en 3D, creado con Godot 4.6 y Terrain3D. Elige un vehículo, piloto, base y build; combate contra rivales controlados por IA en una arena con armas, habilidades, mejoras y terreno dinámico.

> Proyecto en desarrollo. La exportación Android y algunas mecánicas de entorno, colisiones y efectos todavía requieren validación en el juego.

## Requisitos

- Godot 4.6 (renderer Mobile).
- GDExtension de Terrain3D compatible con la plataforma. Se incluyen binarios para Linux x86_64 (debug) y Android arm64 (debug/release).
- Para compilar la extensión: SCons, toolchain de plataforma y los requisitos indicados por [Terrain3D](https://github.com/TokisanGames/Terrain3D).

## Ejecutar

1. Clona el repositorio y abre `project.godot` con Godot 4.6.
2. Espera a que Godot importe los recursos.
3. Ejecuta el proyecto con **F6/F5** o desde el editor.

También se puede iniciar desde terminal:

```sh
godot --path . --editor
```

Para una comprobación headless de carga del editor:

```sh
godot --headless --path . --editor --quit-after 10
```

La escena principal es `scenes/ChoconesArena.tscn`. No hay todavía un flujo configurado de exportación Android ni presets de exportación; se requiere configurarlos en Godot antes de generar un APK/AAB.

## Controles

| Acción | Teclado / mouse |
|---|---|
| Acelerar / frenar | `W` / `S` o flechas arriba/abajo |
| Girar | `A` / `D` o flechas izquierda/derecha |
| Freno de mano | `Espacio` |
| Turbo | `Shift` |
| Disparar arma equipada | Clic izquierdo |
| Habilidades, slots 1–3 | `1`, `2` o `E`, `3` o `Q` |
| Orbe arcano / curación | `4` / `5` o `F` |
| Recargar / cambiar arma | `R` / `Tab` o `Z` |
| Pausar | `P` o `Esc` |
| Cambiar cámara / clima | `C` o `V` / `T` |
| Silenciar audio / depuración | `M` / `F3` |

En dispositivos táctiles se utilizan los controles en pantalla del HUD.

## Contenido

- Combate vehicular con cuatro armas de fuego, habilidades equipables y builds.
- Selección de vehículos, pilotos, bases y dificultad.
- Rivales con IA, daño, regeneración, clima y puntuación.
- Terreno generado con Terrain3D, recursos visuales y efectos.
- Controles táctiles para jugar en dispositivos móviles.

Las armas y habilidades se configuran en `scripts/config.gd`; el flujo de combate está en `scripts/combat_system.gd` y `scripts/ability_system.gd`.

## Estructura

```text
project.godot                 Configuración y escena principal
scenes/                       Escenas del juego
scripts/                      Juego, vehículos, IA, combate, HUD y entorno
materials/ shaders/           Materiales y shaders del terreno
addons/terrain_3d/            GDExtension Terrain3D incluida en el proyecto
assets/                       Modelos y texturas usados por el juego
CONTINUACION_REFAC_ENTORNO.md Estado y tareas pendientes de la refactorización
```

## Compilar Terrain3D

Los binarios incluidos cubren las plataformas indicadas arriba. Para recompilar desde el código fuente del proyecto Terrain3D, consulta su documentación y ejecuta SCons desde ese checkout. La salida debe copiarse a `addons/terrain_3d/bin/`.

## Créditos y licencias

- Los modelos de vehículos en `assets/models/kenney/` provienen de Kenney y se distribuyen bajo **CC0 1.0**. Más información: [Kenney — Car Kit](https://kenney.nl/assets/car-kit) y [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).
- Las texturas de terreno de ambientCG se distribuyen bajo **CC0 1.0**; consulta las referencias en [`assets/textures/ASSET_LICENSES.txt`](assets/textures/ASSET_LICENSES.txt).
- Terrain3D conserva su licencia y avisos en `addons/terrain_3d/`.
- No se ha asignado una licencia global al código y contenido originales de este juego. No asumas que los recursos no mencionados aquí tienen licencia para reutilización.

## Estado y pruebas

El proyecto no tiene una suite de pruebas automatizadas ni integración continua configuradas. La documentación de la refactorización parcialmente pendiente está en [CONTINUACION_REFAC_ENTORNO.md](CONTINUACION_REFAC_ENTORNO.md). Antes de publicar una versión, valida la carga del editor y una partida completa en las plataformas objetivo.
