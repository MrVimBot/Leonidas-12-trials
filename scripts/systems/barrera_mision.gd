class_name BarreraMision
extends Area2D
## Pared invisible con diálogo: al pisarla, Leonidas se detiene, sale un diálogo y
## retrocede unos pasos. Según `requisito` se cierra hasta que:
##   MISION     los sabios del templo den la misión (`EstadoJuego.mision_recibida`).
##              Se pone por DENTRO de cada puerta del pueblo, antes de su SalidaZona;
##              con destello y la voz de Zeus (resources/dialogues/zeus_salida_*.tres).
##   VOLTERETA  Leonidas haga su primera voltereta (`EstadoJuego.voltereta_aprendida`,
##              la pone la escena de Kathita). Cierra el paso junto al cartel y Kathita
##              le recuerda que debe hacerla (resources/dialogues/kathita_barrera_*.tres).
##   MINOTAURO  los sabios den la misión del Minotauro (`EstadoJuego.mision_empezada(
##              MISION_DERROTAR_MINOTAURO)`). En la orilla de la isla, al sur de la cueva, antes
##              de la salida al laberinto (resources/dialogues/leonidas_orilla_sur.tres).
##   FIN_DEMO   siempre cerrada: el camino sigue en el guion pero no en la demo. Ya no se usa
##              (la salida de abajo del laberinto pasó a INFRAMUNDO); se queda para cerrar otra.
##   INFRAMUNDO el Minotauro esté vencido (`EstadoJuego.minotauro_derrotado`). Salida de abajo
##              del laberinto, antes del portal al Inframundo (nivel 4,
##              resources/dialogues/leonidas_inframundo_cerrado.tres).
## Necesita un CollisionShape2D hijo que tape todo el hueco por el que se podría pasar.
## La primera vez sale `dialogo`; después `dialogo_repetido`. Las barreras de MISION
## comparten el contador `EstadoJuego.avisos_zeus`; las de VOLTERETA cuentan aparte.
## Textos PROVISIONALES.

## Los valores se guardan como números en las escenas: añadir al final, no reordenar.
enum Requisito { MISION, VOLTERETA, MINOTAURO, FIN_DEMO, INFRAMUNDO }

@export var requisito := Requisito.MISION

@export var dialogo: Dialogo
@export var dialogo_repetido: Dialogo
## Hacia dónde retrocede Leonidas (hacia dentro del pueblo).
@export var direccion_retroceso := Vector2.DOWN
@export var distancia_retroceso := 24.0
## Velocidad (px/s) a la que Leonidas retrocede.
@export var velocidad_retroceso := 80.0
## Destello blanco (el "rayo" de Zeus) antes de hablar.
@export var destello := true

var _en_curso := false
## Jugador al que esta barrera tiene bloqueado (motivo &"escena") mientras lo detiene.
var _jugador: Jugador = null
var _avisos := 0 # veces que ha parado esta barrera (requisito VOLTERETA)

## Rectángulo blanco a pantalla completa del destello (en la escena, con alfa 0).
@onready var _destello: ColorRect = %Destello


func _al_entrar(cuerpo: Node2D) -> void:
	if _en_curso or not _cerrada() or not cuerpo is Jugador:
		return
	_en_curso = true
	await _detener(cuerpo as Jugador)
	_en_curso = false


func _exit_tree() -> void:
	# Liberada a mitad (p. ej. cambio de zona): soltar su motivo si el jugador sigue vivo.
	if _en_curso and is_instance_valid(_jugador):
		_jugador.desbloquear(&"escena")


func _cerrada() -> bool:
	match requisito:
		Requisito.VOLTERETA:
			return not EstadoJuego.voltereta_aprendida
		Requisito.MINOTAURO:
			return not EstadoJuego.mision_empezada(EstadoJuego.MISION_DERROTAR_MINOTAURO)
		Requisito.FIN_DEMO:
			return true
		Requisito.INFRAMUNDO:
			return not EstadoJuego.minotauro_derrotado
	return not EstadoJuego.mision_recibida


func _detener(jugador: Jugador) -> void:
	var dir := direccion_retroceso.normalized()
	_jugador = jugador
	jugador.bloquear(&"escena")

	if destello:
		await _destellar()

	var avisos := EstadoJuego.avisos_zeus if requisito == Requisito.MISION else _avisos
	var d := dialogo if avisos == 0 or dialogo_repetido == null else dialogo_repetido
	if requisito == Requisito.MISION:
		EstadoJuego.avisos_zeus += 1
	else:
		_avisos += 1
	await Dialogos.mostrar(d)

	# Leonidas da media vuelta y vuelve unos pasos hacia el pueblo.
	await jugador.caminar_hasta(jugador.global_position + dir * distancia_retroceso, velocidad_retroceso)
	jugador.desbloquear(&"escena")
	_jugador = null


func _destellar() -> void:
	var t := create_tween()
	t.tween_property(_destello, ^"color:a", 0.8, 0.08)
	t.tween_property(_destello, ^"color:a", 0.0, 0.35)
	await t.finished
