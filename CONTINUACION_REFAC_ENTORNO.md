# Checkpoint: refactor de entorno, colisiones y VFX

Fecha: 2026-12-11

## Estado general

La refactorización principal está implementada y pasó validaciones headless con Godot 4.6. El proyecto es 3D (Terrain3D, `RigidBody3D`, `Area3D`), así que la ruta jugable usa APIs 3D; no hay escenas 2D que justifiquen añadir `Area2D` o `Line2D`.

Queda pendiente una pasada visual/manual de VFX, audio, vibración y colisiones en una partida interactiva. No se verificaron aquí con pantalla ni controles.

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

## Integración y limpieza completadas

- `CombatSystem.spawn_explosion(...)` ya existe como método público y delega a `_spawn_explosion(...)`; las llamadas de `GameManager` están integradas.
- Se retiraron de `scripts/world_props.gd` los generadores inactivos de árboles/rocas MultiMesh, sus contadores en cero, los colliders estáticos huérfanos y los helpers de malla que solo usaban esos generadores. Se conservaron árboles/rocas modulares, césped, arbustos y lámparas destructibles.
- La generación modular ya no crea el `collider_root` vacío.

## Cielo, horizonte y césped

- `scenes/ChoconesArena.tscn` conserva el cielo procedural existente con un azul más luminoso y niebla atmosférica reducida para que el horizonte no quede lavado.
- Nuevo `scripts/horizon_backdrop.gd`: anillo de montañas facetadas en MultiMesh, con colores por bioma, sin colisión ni sombras para ajustarse al renderizador móvil.
- `scripts/world_props.gd`: densidad de césped aumentada de 760 a 1300 muestras por chunk y tarjetas un poco mayores; mantiene el material procedural, el movimiento por viento y las zonas despejadas de plaza/caminos.
- `scripts/weather_system.gd`: el preset soleado conserva los mismos colores de cielo y niebla que la escena al iniciar.

## Validación completada

- Godot 4.6 headless: escaneo del editor/importación y arranque de la escena durante 600 frames, sin errores de script ni errores de juego.
- Captura renderizada a 1280x720 revisada: cielo, silueta de montañas y vegetación cargan con el renderizador móvil.
- Pruebas temporales headless: alturas visuales y físicas planas en el centro y puntos extremos; daño HP independiente; caída de piezas sin soporte; reinicio de módulos a sus transforms originales; daño de explosión aplicado una sola vez; neutralización de proyectiles iguales y resolución de prioridad; inicio y reinicio con IA.
- Pruebas adicionales: barrido físico contra módulo, terreno y vehículo; señal `area_entered` neutraliza proyectiles iguales sin doble resolución por barrido; orbe arcano vence a bala; regeneración tras agotar el temporizador; vibración disminuye a la mitad al doble de distancia.
- Advertencia esperada de Terrain3D: “No heights > 2m detected”, porque el mapa se importa intencionalmente con altura `0.0`.
- Advertencia preexistente del editor: UID duplicado entre `shaders/terrain_lightweight.gdshader` y `addons/terrain_3d/extras/shaders/lightweight.gdshader`.
- El `godot` predeterminado de este equipo es 4.5.2 y no es compatible con la extensión Terrain3D, que requiere Godot 4.6 o posterior. Las validaciones se hicieron con Godot 4.6.
- Sigue pendiente una pasada interactiva en el menú/partida para revisar clima, audio, controles y densidad percibida desde la cámara del vehículo.

## Pendiente para continuar

1. En una partida interactiva, verificar colisión de proyectiles contra vehículos, Terrain3D, muros y módulos; las pruebas headless cubrieron barridos contra vehículo/terreno/módulo y la señal frente al barrido para proyectiles, pero falta la pasada con controles.
2. Verificar visual/auditivamente explosiones, knockback, audio/VFX y vibración con caída de intensidad por distancia.
3. Esperar la regeneración temporizada natural en juego; el reinicio explícito de cada módulo y sus transforms sí fue comprobado.
4. Inspeccionar en partida decals y props para descartar desniveles aparentes y confirmar rendimiento/densidad de césped desde la cámara del vehículo.
5. No eliminar ninguna entrada de `ChoconesConfig.WEAPONS`, `ChoconesConfig.ABILITIES` o `ChoconesConfig.BUILDS`.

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

## Multijugador ENet

- `scripts/network_manager.gd` es el Autoload `NetworkManager`; el puerto UDP predeterminado es `8910`, con un máximo de 8 clientes. Host y cliente se controlan desde el menú. Para jugar por Internet, permitir el puerto UDP en el firewall/router del anfitrión.
- `PlayersSpawner` en `scenes/ChoconesArena.tscn` crea las instancias de vehículos. Cada vehículo configura su `MultiplayerSynchronizer` por código; el servidor conserva autoridad sobre físicas, impactos, consumo de habilidades y estado de los módulos destructibles.
- Los canales ENet separan movimiento/apuntado (`unreliable_ordered`, canal 1), disparos/habilidades/estado confiable (`reliable`, canal 0) y VFX (`unreliable`, canal 2).
- `ENetPacketPeer.set_timeout()` recibe milisegundos: se usa factor `32`, mínimo `10000 ms` y máximo `30000 ms` para evitar desconexiones por microcortes. El timeout de establecimiento de conexión es independiente (`15 s`).
- Los disparos y habilidades locales muestran feedback predictivo antes de la respuesta del servidor. El servidor valida secuencia, recursos y objetivo; crea la trayectoria autoritativa y replica el resultado para reconciliar el proyectil visual.
- El mapa conserva la semilla `133742`. Al iniciar partida se comparte la semilla; el servidor replica cambios de módulos con sus IDs deterministas y transmite snapshots al incorporarse un cliente durante la partida.
- Los impactos de proyectiles y explosiones deforman los datos de altura de Terrain3D y el `HeightMapShape3D` físico; también oscurecen temporalmente el color de la superficie. El servidor replica los cráteres, envía snapshots a nuevos peers y los restaura tras `18 s`.
- El arma `Cohete de Impacto` usa el índice 4 del selector, causa daño de área y un cráter mayor. Los disparos tienen geometría/emisión más visibles; el Orbe Arcano añade halo, luz y estela ampliada.
- La Mina de Proximidad se arma tras `0.65 s`, detona al detectar un rival cercano y se elimina después de `24 s` si nadie la activa. La mina y su explosión visual se replican; el servidor determina el daño.
- Dos portales enlazados en la arena teletransportan vehículos conservando orientación relativa y velocidad. En multijugador solo el servidor ejecuta el traslado; posición y velocidad se replican con el sincronizador del vehículo.
- Los vehículos no tienen restricciones de habilidades por modelo. Los builds adicionales del menú exponen las habilidades del catálogo, incluida la mina, para cualquier carro.
- Todas las carrocerías y pilotos pueden seleccionar y disparar las cinco armas. `1` o clic izquierdo dispara el arma equipada; `Tab`, `Z` y la rueda cambian de arma. La habilidad del primer espacio pasó a `G`, evitando que ese ataque bloquee el disparo según el build. Las habilidades de fuego, hielo y magnetismo ahora muestran efectos y aplican daño, agarre o empuje; las definitivas indican cuánta carga falta cuando aún no se pueden lanzar.
- El apuntado del mouse proyecta un rayo 3D desde la cámara y usa el primer impacto del cursor contra terreno, vehículos u objetos; el disparo se dirige desde el cañón hasta ese punto. Si no hay impacto se usa un plano de respaldo. Plasma, Gatling, Railgun y cohete no añaden dispersión aleatoria; la escopeta conserva su patrón amplio. Las cinco armas pueden recorrer hasta la diagonal del mapa (aprox. 580 unidades); su temporizador permite cubrir esa distancia y el barrido de colisión retira el proyectil al alcanzar el límite o impactar.
- Las rondas ya no tienen cuenta regresiva ni terminan por tiempo. El Orbe Arcano inflige 55 de daño, puede recorrer el mapa y deja un rastro de cráteres temporales cada 7 unidades; el servidor crea y replica la deformación del terreno.
- Campo de fuerza y muro de tierra son acciones universales para todos los builds: `H` activa el campo, `B` invoca el muro hacia el punto de mira y los mismos controles aparecen como botones del HUD/táctiles. En multijugador, las solicitudes usan la RPC de habilidad existente con códigos reservados `-2` (campo) y `-3` (muro); el servidor valida y aplica costo, enfriamiento, alcance y replicación.
- El Lanzallamas Lateral ahora mantiene dos chorros de partículas visibles por sus 3 segundos de duración y aplica daño por segundo a rivales cercanos, con radio ampliado para coincidir mejor con el alcance visual.
- Se añadieron cinco habilidades originales al catálogo y a los builds seleccionables: Orbe Elemental (proyectil explosivo), Onda Sísmica (daño y empuje radial), Cebo Holográfico (desorienta y ralentiza), Trampa Gravitatoria (atrae y ralentiza) e Impulso Fantasma (acelera y reduce daño recibido brevemente). El servidor resuelve daño/estados y replica sus efectos visuales.
- Explosiones transmiten posición, radio e intensidad de vibración. Muros, torretas y señuelos desplegados reciben una réplica visual; sus colisiones y efectos de juego siguen siendo responsabilidad del servidor. El muro remoto es solo visual y no duplica colisiones locales.

### Estado de la validación de red

- Con Godot 4.6, el análisis headless del proyecto y el arranque breve de la arena finalizaron sin errores de script. Se mantiene la advertencia esperada de terreno plano.
- La prueba de dos procesos ENet en localhost conectó cliente y anfitrión. El anfitrión retuvo 1 peer, 2 vehículos de jugador y 5 vehículos totales (incluidas 3 IA); el cliente recibió el inicio de partida y observó ambos jugadores. La desconexión que aparece al final corresponde al cierre del proceso anfitrión de prueba; no demuestra una caída espontánea durante una sesión prolongada.
- La prueba de juego headless verificó una hendidura visible que se restaura por temporizador, lanzamiento del cohete, armado/detonación de mina y traslado por portal.
- La prueba headless adicional verificó la activación del Orbe Elemental, daño de la Onda Sísmica, estados del Cebo Holográfico y Trampa Gravitatoria, reducción de daño del Impulso Fantasma y creación de réplicas visuales remotas. No sustituye una prueba de combate real entre dos peers.
- La regresión headless recorrió las cinco armas con los cuatro pilotos y comprobó el daño de fuego, la pérdida de tracción por hielo y el empuje magnético.
- La comprobación no cubre partidas prolongadas, pérdida/reconexión de paquetes, combate real entre peers ni todas las habilidades desplegables. Esas pruebas y una pasada visual interactiva siguen pendientes.
- El primer intento de validación con el ejecutable `godot` del sistema no es válido para este proyecto: es Godot 4.5.2 y no carga Terrain3D, que requiere Godot 4.6 o posterior.

