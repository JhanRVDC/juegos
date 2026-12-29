# Reuniones Mágicas

Commander por internet con tus amigos, o contra la IA. Hecho con [Godot 4.4.1](https://godotengine.org/).

## Abrirlo

1. Descarga Godot 4.4.1.
2. Importa `project.godot` desde esta carpeta.
3. Pulsa F5 para jugar.

Para crear el `.exe`, usa Proyecto > Exportar. Si tu Godot no encuentra la plantilla indicada en `export_presets.cfg`, borra esa ruta y usará la normal.

## Dónde está cada cosa

| Archivo | Qué hace |
|---|---|
| `src/game.gd` | Estado de la partida, cuentas y mensajes entre jugadores |
| `src/net.gd` | Conexión: mensajes cifrados por servidores MQTT públicos |
| `src/table.gd`, `src/board_view.gd` | La mesa |
| `src/cards.gd` | Cartas, imágenes e importación de mazos |
| `src/bot.gd`, `src/combat.gd` | La IA y el combate |
| `src/aura.gd` | Efectos que una carta da a otras |
| `src/brew.gd`, `src/level.gd` | Creador de mazos y cálculo del bracket |
| `src/ui.gd` | Colores y estilos |
| `src/boot.gd` | Actualizaciones firmadas |
| `test/` | Pruebas automáticas |

## Actualizaciones

El juego solo acepta actualizaciones firmadas. La clave privada no está aquí. Si haces tu propia versión, crea tu pareja de claves, cambia `actualizaciones.pub` y pon tu dirección en `src/boot.gd`.

## Licencia

El código es libre, con licencia [GPL 3](LICENSE).

Esa licencia no cubre lo que es de otros:

- Las letras de `fonts/` tienen licencia OFL.
- `portada.jpg` es una imagen de internet de autor desconocido.
- Los datos y las imágenes de cartas se descargan de [Scryfall](https://scryfall.com/) al jugar.
- Magic: The Gathering es de Wizards of the Coast. Este es un juego de aficionados, gratuito y no oficial, que Wizards no aprueba ni respalda.
