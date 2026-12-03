class_name EscenaCancerbero
extends Node2D
## Combate con Cancerbero en la arena del Inframundo (nivel 4; Guión pp. 113–121). Modelo:
## `EscenaMinotauro` / `EscenaMedusa` (bloqueo con motivo &"escena", diálogos seguidos,
## reinicio tras el Game Over, entrega atómica).
##
## Hijos (posiciones relativas a la raíz, que la zona pone en el centro de la arena):
##   Disparador      Area2D (solo su forma: ver `_physics_process`) que cubre el suelo de la arena salvo el pasillo de
##                   la puerta de abajo: al subir a la arena empieza el encuentro (la entrada
##                   `desde_pasillo` queda fuera; el punto de control, también).
##   PuntoLeonidas   Marker2D: hasta dónde camina Leonidas antes de hablar (en línea recta).
##   PuertasAbiertas Polygon2D: el hueco oscuro de las puertas del Inframundo abiertas
##                   (PROVISIONAL: el dibujo no trae las puertas abiertas). Oculto al principio.
##   SalidaPuertas   Area2D en las puertas: abiertas, al pisarla termina el juego
##                   (`Game.terminar_juego()`, pantalla «Continuará»). No es una SalidaZona: no
##                   lleva a otra zona.
## En el Inspector: `cancerbero` y `cierre` (la `Reja` de la puerta de abajo, de la zona).
##
## Flujo:
##   1. Subir a la arena → bloqueo, Leonidas camina a PuntoLeonidas, cae la reja, la cámara
##      enseña a Cancerbero, que ruge; `dialogo_encuentro`; barra de vida y combate.
##   2. Cancerbero a 0 (`derrotado`, agotado) → `dialogo_derrota` (no lo mata; finge su derrota)
##      → ENTREGA ATÓMICA (misión completada, `jefes_derrotados`, `cancerbero_derrotado`,
##      corazón extra que cura del todo) → `texto_corazon` → Cancerbero se aparta, las puertas se
##      abren y la reja sube. Queda con `dialogo_recordatorio` en su `Charla`.
##   3. Game Over a mitad (`Jugador.reaparecio`): Cancerbero `reiniciar()`, reja abierta y, si
##      reaparece dentro del Disparador, vuelve a empezar.
## Con `EstadoJuego.cancerbero_derrotado` al cargar la zona: Cancerbero apartado y agotado, las
## puertas abiertas y sin combate.
## Textos PROVISIONALES (resources/dialogues/cancerbero_*.tres).

@export var cancerbero: Cancerbero
@export var cierre: Reja
## Nombre en la barra de vida.
@export var nombre_jefe := "Cancerbero"

@export_group("Diálogos")
@export var dialogo_encuentro: Dialogo
## Agotado: Leonidas no lo mata y él acepta fingir su derrota.
@export var dialogo_derrota: Dialogo
## Lo que dice después, al hablarle (su `Charla`).
@export var dialogo_recordatorio: Dialogo
## Aviso del corazón extra (Jugabilidad p. 12).
@export var texto_corazon := "¡Ganaste un corazón! Tu vida máxima aumenta."

@export_group("Movimiento")
## Píxeles por segundo al caminar Leonidas hasta su sitio.
@export var velocidad := 60.0
## Segundos que tarda la cámara en ir hacia Cancerbero y volver.
@export var duracion_camara := 1.0
## Cuánto se aparta Cancerbero de las puertas tras el trato.
@export var apartarse := Vector2(-72, 8)
## Segundos que tardan las puertas en abrirse.
@export var duracion_puertas := 1.2
## `CamaraPixel.desplazamiento` durante el combate: la cámara sube para que se vea a Cancerbero
## entero (84 px de alto, arriba de la arena) con Leonidas debajo; al acabar vuelve el de antes.
@export var desplazamiento_camara := Vector2(0, -56)

enum Fase { ESPERANDO, ENCUENTRO, COMBATE, DERROTA, RESUELTA }

var fase := Fase.ESPERANDO
## Jugador al que esta escena tiene bloqueado (motivo &"escena"); null si no.
var _bloqueado: Jugador = null
## Jugador cuyo `reaparecio` se escucha.
var _jugador: Jugador = null
## Desplazamiento de la cámara antes del combate (null = sin cambiar).
var _desplazamiento_previo: Variant = null

@onready var disparador: Area2D = $Disparador
@onready var forma_disparador: CollisionShape2D = $Disparador/Forma
@onready var punto_leonidas: Marker2D = $PuntoLeonidas
@onready var puertas_abiertas: CanvasItem = $PuertasAbiertas
@onready var salida_puertas: Area2D = $SalidaPuertas


func _ready() -> void:
	puertas_abiertas.visible = false
	disparador.monitoring = false # solo se usa su forma
	salida_puertas.monitoring = false
	salida_puertas.body_entered.connect(_al_cruzar_puertas)
	if cierre:
		cierre.abrir(false)
	if cancerbero == null:
		# P. ej. el verificador de zonas quita los CharacterBody2D antes de añadir la zona.
		push_warning("EscenaCancerbero: falta `cancerbero`; no hay combate.")
		return
	if not cancerbero.is_node_ready():
		await cancerbero.ready
	if EstadoJuego.cancerbero_derrotado:
		fase = Fase.RESUELTA
		cancerbero.global_position += apartarse
		cancerbero.quedarse_derrotado()
		_dejar_recordatorio()
		_abrir_puertas(0.0)
		return
	cancerbero.derrotado.connect(_al_derrotar)


## Mientras espera, mira cada tick si Leonidas está dentro de la forma del `Disparador` (no
## `body_entered`): al cargar la zona el área recibe un aviso con el jugador aún en la posición
## de la zona anterior (la puerta del pasillo cae dentro de esta forma) y luego ya no avisa al
## entrar de verdad, así que el encuentro empezaba al llegar o no empezaba nunca.
func _physics_process(_delta: float) -> void:
	if fase != Fase.ESPERANDO or EstadoJuego.cancerbero_derrotado or not is_instance_valid(cancerbero):
		return
	var game := Game.actual(self)
	if game and game.cambiando:
		return
	var jugador := Jugador.actual(self)
	if jugador and not jugador.esta_bloqueado() and not jugador.vida.muerto and _dentro(jugador.global_position):
		_al_entrar(jugador)


func _exit_tree() -> void:
	_bajar_camara()
	# Liberada a mitad (cambio de zona o fin): soltar su motivo si el jugador sigue vivo.
	if is_instance_valid(_bloqueado):
		_bloqueado.desbloquear(&"escena")
		_bloqueado = null


func _al_entrar(cuerpo: Node2D) -> void:
	if fase != Fase.ESPERANDO or not cuerpo is Jugador or not is_instance_valid(cancerbero):
		return
	fase = Fase.ENCUENTRO
	_encuentro(cuerpo as Jugador)


# --- 1. Encuentro ---------------------------------------------------------------------------

func _encuentro(jugador: Jugador) -> void:
	_escuchar(jugador)
	_bloquear(jugador)
	await jugador.caminar_hasta(punto_leonidas.global_position, velocidad)
	jugador.mirar_hacia(Vector2.UP)
	if cierre:
		cierre.cerrar()
	var camara := _camara()
	if camara:
		# Un poco por debajo de sus pies: así se le ve entero y la caja de diálogo no lo tapa.
		await camara.enfocar(cancerbero.global_position + Vector2(0, 24), duracion_camara)
		camara.sacudir(3.0, 0.5)
	if cancerbero.sonido_rugido:
		cancerbero.sonido_rugido.play()
	await get_tree().create_timer(0.6, false).timeout
	await Dialogos.mostrar(dialogo_encuentro)
	if camara:
		_subir_camara(camara)
		await camara.soltar_foco(duracion_camara)
	if fase != Fase.ENCUENTRO:
		return # Game Over imposible aquí (bloqueado = invulnerable), pero por si acaso
	_desbloquear(jugador)
	fase = Fase.COMBATE
	var game := Game.actual(self)
	if game:
		game.empezar_jefe(cancerbero, nombre_jefe)
	cancerbero.empezar_combate()


# --- 2. Derrota -----------------------------------------------------------------------------

func _al_derrotar() -> void:
	if fase != Fase.COMBATE:
		return
	fase = Fase.DERROTA
	_derrota()


func _derrota() -> void:
	var game := Game.actual(self)
	if game:
		game.terminar_jefe()
	# La cámara sigue alta (sin saltos): las puertas que se abren están arriba. Vuelve al
	# salir de la arena (`_exit_tree`).
	var jugador := _jugador if is_instance_valid(_jugador) else Jugador.actual(self)
	if jugador == null:
		_entregar()
		_abrir_puertas(0.0)
		fase = Fase.RESUELTA
		return
	_bloquear(jugador)
	await get_tree().create_timer(0.8, false).timeout
	if is_instance_valid(cancerbero):
		jugador.mirar_hacia(cancerbero.global_position - jugador.global_position)
	await Dialogos.mostrar(dialogo_derrota)

	_entregar()
	await Dialogos.mostrar_texto(texto_corazon)

	# Cancerbero se aparta y las puertas se abren.
	if is_instance_valid(cancerbero):
		await cancerbero.apartarse(apartarse)
		_dejar_recordatorio()
	if cierre:
		cierre.abrir()
	await _abrir_puertas(duracion_puertas)
	if is_instance_valid(cancerbero):
		jugador.mirar_hacia(Vector2.UP)
	_desbloquear(jugador)
	fase = Fase.RESUELTA


## Todo de golpe, antes de devolver el control: si se guarda después, al cargar la arena ya está
## resuelta. Como Medusa: Cancerbero no da objeto (no lo dice el guion), solo el corazón.
func _entregar() -> void:
	if EstadoJuego.cancerbero_derrotado:
		return
	EstadoJuego.completar_mision(EstadoJuego.MISION_DERROTAR_CANCERBERO)
	EstadoJuego.jefes_derrotados += 1
	EstadoJuego.cancerbero_derrotado = true
	EstadoJuego.corazones_extra += 1
	var game := Game.actual(self)
	if game:
		game.aplicar_corazones_extra(true) # sube la vida máxima y cura del todo


func _dejar_recordatorio() -> void:
	var charla := cancerbero.get_node_or_null(^"Charla") as ZonaDialogo
	if charla and dialogo_recordatorio:
		charla.dialogo = dialogo_recordatorio


## Enseña el hueco de las puertas (fundido) y activa la salida. Con `await`.
func _abrir_puertas(duracion: float) -> void:
	salida_puertas.set_deferred(&"monitoring", true)
	puertas_abiertas.visible = true
	if duracion <= 0.0:
		puertas_abiertas.modulate.a = 1.0
		return
	puertas_abiertas.modulate.a = 0.0
	var camara := _camara()
	if camara:
		camara.sacudir(2.0, duracion)
	# El tween va en las puertas (no en la escena): sigue aunque la escena cambie de fase.
	var t := puertas_abiertas.create_tween()
	t.tween_property(puertas_abiertas, ^"modulate:a", 1.0, duracion)
	await t.finished


func _al_cruzar_puertas(cuerpo: Node2D) -> void:
	if fase != Fase.RESUELTA or not cuerpo is Jugador:
		return
	var game := Game.actual(self)
	if game:
		game.terminar_juego()


# --- 3. Game Over a mitad del combate -------------------------------------------------------

## `Jugador.reaparecio` (Continuar del Game Over): el combate vuelve a empezar desde cero.
func _al_reaparecer() -> void:
	if fase != Fase.COMBATE and fase != Fase.ENCUENTRO:
		return
	fase = Fase.ESPERANDO
	var game := Game.actual(self)
	if game:
		game.terminar_jefe()
	_bajar_camara()
	if is_instance_valid(cancerbero):
		cancerbero.reiniciar()
	if cierre:
		cierre.abrir(false)
	# Si reaparece dentro del Disparador, `_physics_process` vuelve a empezar el encuentro.


## ¿`punto` (global) cae dentro de la forma del Disparador?
func _dentro(punto: Vector2) -> bool:
	return forma_disparador.shape.get_rect().has_point(forma_disparador.global_transform.affine_inverse() * punto)


# --- Ayudantes ------------------------------------------------------------------------------

func _subir_camara(camara: CamaraPixel) -> void:
	if _desplazamiento_previo == null:
		_desplazamiento_previo = camara.desplazamiento
	camara.desplazamiento = desplazamiento_camara


func _bajar_camara() -> void:
	var camara := _camara()
	if camara and _desplazamiento_previo != null:
		camara.desplazamiento = _desplazamiento_previo
	_desplazamiento_previo = null


func _camara() -> CamaraPixel:
	var game := Game.actual(self)
	return game.camara if game else null


func _escuchar(jugador: Jugador) -> void:
	if _jugador == jugador:
		return
	if is_instance_valid(_jugador) and _jugador.reaparecio.is_connected(_al_reaparecer):
		_jugador.reaparecio.disconnect(_al_reaparecer)
	_jugador = jugador
	jugador.reaparecio.connect(_al_reaparecer)


func _bloquear(jugador: Jugador) -> void:
	_bloqueado = jugador
	jugador.bloquear(&"escena")


func _desbloquear(jugador: Jugador) -> void:
	jugador.desbloquear(&"escena")
	_bloqueado = null
