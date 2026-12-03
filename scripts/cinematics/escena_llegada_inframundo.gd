class_name EscenaLlegadaInframundo
extends Node2D
## Al caer al Inframundo por primera vez (nivel 4, `pasillo_cancerbero`): en cuanto termina el
## fundido de llegada, Leonidas se sorprende (`dialogo`), recibe la misión de Cancerbero
## (`EstadoJuego.MISION_DERROTAR_CANCERBERO`, con su jingle) y queda `inframundo_visto`.
## El guion llega al Inframundo por un portal en el lago del oasis (Guión p. 107); no hay arte
## del oasis, así que se cae desde el pasadizo de abajo del laberinto.
##
## Hijo `Disparador` (Area2D, máscara jugador) alrededor de la entrada `desde_laberinto`.
## Con `inframundo_visto` se libera al cargar.

@export var dialogo: Dialogo

var _jugador: Jugador = null

@onready var disparador: Area2D = $Disparador


func _ready() -> void:
	if EstadoJuego.inframundo_visto:
		queue_free()
		return
	disparador.body_entered.connect(_al_entrar)


func _exit_tree() -> void:
	if is_instance_valid(_jugador):
		_jugador.desbloquear(&"escena")
		_jugador = null


func _al_entrar(cuerpo: Node2D) -> void:
	if _jugador != null or EstadoJuego.inframundo_visto or not cuerpo is Jugador:
		return
	_jugador = cuerpo as Jugador
	_jugador.bloquear(&"escena")
	# Espera a que acabe el cambio de zona (el fundido de vuelta).
	var game := Game.actual(self)
	while game and game.cambiando:
		await get_tree().process_frame
	await get_tree().create_timer(0.3, false).timeout
	await Dialogos.mostrar(dialogo)
	EstadoJuego.inframundo_visto = true
	if not EstadoJuego.mision_empezada(EstadoJuego.MISION_DERROTAR_CANCERBERO):
		EstadoJuego.empezar_mision(EstadoJuego.MISION_DERROTAR_CANCERBERO)
		SonidosUI.mision_nueva()
	_jugador.desbloquear(&"escena")
	_jugador = null
	queue_free()
