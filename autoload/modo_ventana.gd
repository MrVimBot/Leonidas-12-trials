class_name ModoVentana
extends Node
## Pantalla completa / ventana. Autoload `Ventana` (el autoload no puede llamarse como su
## clase).
##
## El juego arranca en pantalla completa (`display/window/size/mode` = Fullscreen en
## project.godot), como es habitual en los juegos de pixel art: en modo ventana a 1920×1080
## no cabía en un monitor de 1080p (la barra de título quedaba fuera de la pantalla, sin
## botones de cerrar/minimizar) y la escala entera bajaba a ×3 con franjas negras.
## Al ejecutar desde el editor arranca en ventana (`mode.editor` = Windowed) y en la web
## también (`mode.web`): el navegador no deja abrir pantalla completa sin un gesto del
## jugador y tiene su propia F11.
##
## La acción `pantalla_completa` (F11 / Alt+Enter, y Ctrl+Cmd+F, el atajo estándar de macOS,
## donde F11 es «Mostrar escritorio» sin fn) alterna entre los dos modos. La elección
## es un ajuste del jugador, no de la partida: va en `user://ajustes.cfg` (como el filtro de
## daltonismo) y, si el jugador nunca la cambió, manda project.godot.
##
## Con escala entera seguirá habiendo un borde negro en pantallas cuyo alto no es múltiplo de
## 270 (p. ej. 1440p → ×5 = 2400×1350): es el precio de no deformar los píxeles.

## Variable (no const) para que las pruebas usen otro archivo, como `EstadoJuego.ruta_partida`.
var ruta_ajustes := "user://ajustes.cfg"


func _ready() -> void:
	# Debe funcionar con el árbol en pausa (menú de pausa, libro, Game Over).
	process_mode = Node.PROCESS_MODE_ALWAYS
	var guardado: Variant = _cargar()
	if guardado is bool:
		_aplicar(guardado)


# En `_input` y no en `_unhandled_input`: es un atajo global que debe funcionar con
# cualquier menú abierto, y Alt+Enter también cuenta como `ui_accept` (Godot no exige que
# coincidan los modificadores), así que la GUI pulsaría el botón con foco si llegara antes.
func _input(event: InputEvent) -> void:
	if OS.has_feature("web"):
		return
	if event.is_action_pressed(&"pantalla_completa"):
		get_viewport().set_input_as_handled()
		alternar()


func es_pantalla_completa() -> bool:
	var modo := DisplayServer.window_get_mode()
	return modo == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or modo == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## Cambia entre pantalla completa y ventana y lo guarda.
func alternar() -> void:
	var completa := not es_pantalla_completa()
	_aplicar(completa)
	_guardar(completa)


func _aplicar(completa: bool) -> void:
	if completa == es_pantalla_completa():
		return
	# FULLSCREEN (sin bordes, a la resolución del escritorio) y no EXCLUSIVE: cambia de
	# aplicación con Alt+Tab sin parpadeos ni cambios de resolución del monitor.
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if completa else DisplayServer.WINDOW_MODE_WINDOWED)


func _cargar() -> Variant:
	var cfg := ConfigFile.new()
	# Sin el ajuste guardado devuelve null (manda project.godot). No vale
	# `get_value(..., null)`: un valor por defecto null cuenta como «sin valor por defecto».
	if cfg.load(ruta_ajustes) != OK or not cfg.has_section_key("pantalla", "completa"):
		return null
	return cfg.get_value("pantalla", "completa")


func _guardar(completa: bool) -> void:
	var cfg := ConfigFile.new()
	cfg.load(ruta_ajustes) # conserva otros ajustes si los hay
	cfg.set_value("pantalla", "completa", completa)
	cfg.save(ruta_ajustes)
