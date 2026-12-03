class_name PantallaFin
extends CanvasLayer
## Pantalla del final de la demo: al cruzar las puertas del Inframundo tras vencer a Cancerbero
## (Guión p. 121: «las grandes puertas del Inframundo se abren» y el último nivel es Ares, que no
## está hecho). Va dentro de `game.tscn`; la abre `Game.terminar_juego()`.
## Toda la interfaz (negro y textos) está en `scenes/ui/pantalla_fin.tscn`; el script solo la
## hace aparecer por partes (`Lineas`, en orden) y, cuando ya se ve todo, con `ui_accept`,
## `interactuar` o `atacar` vuelve al menú principal con los créditos abiertos.
## Abierta = árbol en pausa (nada se mueve detrás; la pausa y el libro no se abren).

## Segundos del fundido a negro.
@export var duracion_negro := 1.2
## Segundos de cada línea al aparecer y pausa entre una y otra.
@export var duracion_linea := 0.8
@export var pausa_linea := 0.5

var abierta := false
## Ya se puede volver al menú (todo el texto a la vista).
var _lista := false

@onready var _negro: ColorRect = %Negro
@onready var _lineas: Control = %Lineas
@onready var _aviso: Label = %Aviso


func _ready() -> void:
	visible = false
	for linea: Control in _lineas.get_children():
		if linea is Label:
			(linea as Label).text = CajaDialogo.adaptar_a_fuente((linea as Label).text)


func mostrar() -> void:
	if abierta:
		return
	abierta = true
	_lista = false
	get_tree().paused = true
	visible = true
	_negro.modulate.a = 0.0
	_aviso.text = Entrada.sustituir(_aviso.text)
	_aviso.modulate.a = 0.0
	for linea: Control in _lineas.get_children():
		linea.modulate.a = 0.0
	var t := create_tween()
	t.tween_property(_negro, ^"modulate:a", 1.0, duracion_negro)
	for linea: Control in _lineas.get_children():
		t.tween_interval(pausa_linea)
		t.tween_property(linea, ^"modulate:a", 1.0, duracion_linea)
	t.tween_interval(pausa_linea)
	t.tween_property(_aviso, ^"modulate:a", 1.0, 0.4)
	t.tween_callback(func() -> void: _lista = true)


func _unhandled_input(event: InputEvent) -> void:
	if not abierta:
		return
	# Mientras aparece se traga todo (la tecla que cruzó las puertas no debe saltarla).
	get_viewport().set_input_as_handled()
	if not _lista:
		return
	if event.is_action_pressed(&"ui_accept") or event.is_action_pressed(&"interactuar") \
			or event.is_action_pressed(&"atacar"):
		_lista = false
		SonidosUI.aceptar()
		get_tree().paused = false
		MenuPrincipal.abrir_creditos = true
		var escena_principal: String = ProjectSettings.get_setting("application/run/main_scene")
		get_tree().change_scene_to_file(escena_principal)
