# Checkpoint: refactor de entorno, colisiones y VFX

Fecha: 2026-12-11

## Estado general

La solicitud está **parcialmente implementada y todavía no validada**. El proyecto es 3D en Godot 4.6 (Terrain3D, `RigidBody3D`, `Area3D`), así que los cambios usan APIs 3D; no hay escenas 2D en la ruta jugable que justifiquen añadir `Area2D` o `Line2D`.

No ejecutar el juego como entrega final hasta completar los puntos de “Pendiente” y corregir el problema de integración indicado abajo.

## Arquitectura existente revisada

- Escena jugable: `scenes/ChoconesArena.tscn`, raíz `GameManager`.
- Terreno: `scripts/terrain_setup.gd` genera la imagen de altura de Terrain3D y un `HeightMapShape3D` con los mismos datos.
- Props: `scripts/world_props.gd` genera césped y arbustos con `MultiMesh`; antes también agrupaba árboles y rocas por instancia.
- Armas: `scripts/combat_system.gd` mueve proyectiles con barridos de `PhysicsShapeQueryParameters3D`.
- Habilidades: `scripts/ability_system.gd`; el orbe arcano se crea desde `CombatSystem`.
- VFX y audio: `scripts/effects_manager.gd` y `scripts/audio_engine.gd`.
- No se modificó el catálogo de builds ni se eliminó ninguna habilidad o arma. La habilidad “rampa” sigue en el código; se quitó únicamente la rampa estática del escenario.

## Cambios ya escritos

### Terreno plano y capas

- `scripts/terrain_setup.gd`: alturas generadas y datos de `HeightMapShape3D` se establecieron en `0.0`; el pintado de biomas/rutas se conserva.
- `scripts/game_manager.gd`: se retiró la rampa física estática de la plaza.
- `project.godot`: nombres de capas:
  - Capa 1: `World`
  - Capa 2: `Environment`
  - Capa 3: `Projectiles`
- `scripts/config.gd`: constantes de capas y máscaras compartidas; el Plasma tiene configuración opcional de explosión de impacto.
- `scripts/vehicle_body.gd`: vehículos quedan en la capa World, con máscara World + Environment, y se añaden al grupo `vehicles`.

### Árboles y rocas modulares

- Nuevo `scripts/modular_environment_part_3d.gd`: cada módulo es un `RigidBody3D` con `CollisionShape3D`, HP, daño independiente, caída al perder soporte y regeneración.
- `scripts/world_props.gd`: comenzó a generar árboles de tres partes y rocas de tres fragmentos. Césped y arbustos siguen en `MultiMesh` para limitar el coste móvil.
- La configuración de árbol/roca usa una pieza de soporte de nivel 0; al destruirla, las piezas de niveles superiores se liberan y caen.

### Explosiones, proyectiles y feedback

- Nuevo `scripts/explosion_3d.gd`: consulta de área 3D, daño/impulso, VFX/audio y solicitud de vibración de cámara proporcional a la distancia.
- `scripts/combat_system.gd`: los proyectiles pasan a usar `Area3D`, detección por señales y barrido relativo entre proyectiles; se definió prioridad 1 para armas y 2 para el orbe arcano. Igual prioridad neutraliza ambos; prioridad mayor elimina el inferior y reduce el daño del vencedor.
- Se añadió trail `GPUParticles3D` a cada proyectil y animación de pulso/rotación.
- `scripts/effects_manager.gd`: se añadieron destello de salida y partículas de impacto; los flashes usan duración y escala configurables.
- `scripts/game_manager.gd`: se añadió vibración breve de cámara y se conectaron las explosiones de destrucción/cometa.

## Problema de integración conocido

`scripts/game_manager.gd` llama a `combat.spawn_explosion(...)`, pero `scripts/combat_system.gd` todavía declara únicamente `_spawn_explosion(...)`. Antes de ejecutar la escena, añadir un método público `spawn_explosion(...)` que delegue al helper privado o actualizar las llamadas de GameManager.

Los cambios se dejaron antes de completar la pasada de sintaxis/tipos; puede haber otros errores de compilación o integración. No asumir que compilan.

## Pendiente para continuar

1. Resolver el nombre de método de explosión anterior.
2. Ejecutar el editor headless y corregir todos los errores GDScript antes de seguir:
   ```sh
   godot-bin/Godot_v4.6-stable_linux.x86_64 --headless --path . --editor --quit-after 10
   ```
3. Limpiar el código legado de árboles/rocas de `world_props.gd`: por ahora los contadores antiguos de MultiMesh están en cero y el nuevo generador modular está añadido al lado. Eliminar bloques muertos y el `collider_root` vacío cuando el código modular compile.
4. Revisar interacciones y evitar doble daño:
   - colisión de proyectil contra `VehicleBody`, Terrain3D, muro y `ModularEnvironmentPart3D`;
   - explosión: no volver a dañar módulos dos veces (la consulta física y `damage_at_point`);
   - explosiones de módulos en cadena con radio/daño limitado;
   - neutralización por señales y por barrido sin procesar dos veces el mismo par;
   - ignorar siempre al emisor.
5. Verificar que todas las piezas se regeneren al reiniciar partida y que las piezas que caen vuelvan a su transform original.
6. Confirmar altura física y visual plana (`0.0`) en el centro y en las cuatro esquinas de la zona jugable; revisar decals/props que pudieran parecer desniveles.
7. Añadir/ejecutar pruebas temporales de:
   - HP individual de cada módulo;
   - caída en cadena de copa/tronco superior o fragmentos;
   - proyectil normal contra proyectil normal;
   - orbe arcano contra bala y orbe contra orbe;
   - daño, knockback, audio/VFX y vibración con caída de intensidad por distancia;
   - iniciar y reiniciar partida con IA.
8. Ejecutar:
   ```sh
   godot-bin/Godot_v4.6-stable_linux.x86_64 --headless --path . --quit-after 600
   ```
   y documentar warnings de cierre separados de errores de juego.
9. No eliminar ninguna entrada de `ChoconesConfig.WEAPONS`, `ChoconesConfig.ABILITIES` o `ChoconesConfig.BUILDS`.

## Configuración de nodos/capas

Los nodos se construyen por código; no hace falta crear escenas manualmente en el editor. La configuración que debe mantenerse es:

| Nodo | `collision_layer` | `collision_mask` | Propósito |
|---|---:|---:|---|
| Terreno `StaticBody3D` | World (`1`) | `0` | Superficie plana consultada por vehículos/proyectiles |
| Vehículo `RigidBody3D` | World (`1`) | World + Environment (`3`) | Colisión actual entre autos, terreno y props |
| Parte modular `RigidBody3D` | Environment (`2`) | World + Environment (`3`) | Colisión individual por tronco/copa/fragmento |
| Proyectil `Area3D` | Projectiles (`4`) | Projectiles (`4`) | Señal `area_entered` entre proyectiles |
| Barrido de proyectil | — | World + Environment (`3`) | Colisiones continuas con mundo y partes |
| Consulta de explosión | — | World + Environment (`3`) | Daño/impulso de área sin incluir otras áreas |

Cada `ModularEnvironmentPart3D` debe conservar su propio `CollisionShape3D` hijo. El script configura capas, máscaras, HP y regeneración al crear la parte.

