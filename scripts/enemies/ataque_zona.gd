class_name AtaqueZona
extends Node2D
## Ataque en una zona del suelo, avisado antes con una mancha roja (Guión pp. 116–120: «los
## círculos rojos advierten las zonas donde caerán los impactos»). Lo crea quien ataca
## (`Cancerbero`) con `add_child` y lo pone en marcha con `lanzar()` o `solo_aviso()`; se libera
## solo al acabar. Va bajo los personajes (`z_index` −1 en la escena, encima del mapa).
##
## Fases: AVISO (la zona parpadea cada vez más deprisa, sin daño) → ACTIVO (el `Golpe` está
## encendido y se dibuja el efecto: llamas o explosión) → se desvanece y se libera.
## La voltereta lo esquiva sin hacer nada aquí: el jugador es invulnerable mientras rueda.
## El `Golpe` va `por_los_pies` (con `margen_pies` 3): solo daña si los pies de Leonidas pisan la
## zona dibujada, no si la roza con la cabeza.
##
## Formas: RECTANGULO (`tamano`, centrado en el nodo; se puede girar con `rotation`) o CIRCULO
## (`radio`). La forma del `Golpe` se crea en `_ready` a partir de esos valores: cada ataque
## lleva la suya y no se comparte el recurso de la escena.
## El dibujo es PROVISIONAL (`_draw`): no hay arte de avisos, fuego ni explosiones.

## Al encenderse el golpe (para un sonido o sacudir la cámara).
signal golpe_empezo
## Justo antes de liberarse.
signal termino

enum Forma { RECTANGULO, CIRCULO }
enum Efecto { NINGUNO, FUEGO, EXPLOSION }

@export var forma := Forma.RECTANGULO
## Rectángulo: ancho y alto en px de mundo.
@export var tamano := Vector2(32, 16)
## Círculo: radio en px de mundo.
@export var radio := 16.0
## Qué se dibuja mientras golpea.
@export var efecto := Efecto.FUEGO

@export_group("Colores")
@export var color_aviso := Color(0.95, 0.12, 0.1, 0.32)
@export var color_borde := Color(1.0, 0.25, 0.18, 0.9)
@export var color_fuego := Color(1.0, 0.45, 0.08, 0.55)
@export var color_llama := Color(1.0, 0.85, 0.3, 0.95)
## Segundos que tarda en desvanecerse al acabar.
@export var duracion_fundido := 0.25

enum Fase { QUIETO, AVISO, ACTIVO, FUNDIDO }

var fase := Fase.QUIETO
## 0..1 dentro de la fase actual.
var _progreso := 0.0
var _duracion_fase := 0.0
var _duracion_activo := 0.0
var _solo_aviso := false
## Llamas: posiciones fijas por zona (semilla propia) que suben y bajan.
var _llamas: PackedVector2Array = []
var _tiempo := 0.0

@onready var golpe: Hitbox = $Golpe
@onready var forma_golpe: CollisionShape2D = $Golpe/Forma


func _ready() -> void:
	golpe.activo = false
	if forma == Forma.CIRCULO:
		var c := CircleShape2D.new()
		c.radius = radio
		forma_golpe.shape = c
	else:
		var r := RectangleShape2D.new()
		r.size = tamano
		forma_golpe.shape = r
	_preparar_llamas()


## Avisa `aviso` s, golpea con `danio` (cuartos de corazón) durante `activo` s y se libera.
## `continuo`: daña en cada tick mientras se esté dentro (fuego; el jugador queda invulnerable
## un rato tras cada golpe, así que quita `danio` por intervalo). Sin `continuo`, una vez.
func lanzar(aviso: float, danio: int, activo: float, continuo := false) -> void:
	golpe.danio = danio
	golpe.continuo = continuo
	_duracion_activo = activo
	_empezar(Fase.AVISO, aviso)


## Solo el aviso (p. ej. la trayectoria de la embestida, cuyo daño hace el cuerpo del jefe):
## parpadea `duracion` s y se desvanece.
func solo_aviso(duracion: float) -> void:
	_solo_aviso = true
	_empezar(Fase.AVISO, duracion)


## Lo quita ya (el jefe deja de atacar: derrota, Game Over).
func cancelar() -> void:
	golpe.activo = false
	if fase != Fase.FUNDIDO:
		_empezar(Fase.FUNDIDO, duracion_fundido)


## ¿Contiene `punto` (global)? Para las pruebas y para elegir sitios.
func contiene(punto: Vector2) -> bool:
	var local := to_local(punto)
	if forma == Forma.CIRCULO:
		return local.length() <= radio
	return Rect2(-tamano / 2.0, tamano).has_point(local)


func _empezar(nueva: Fase, duracion: float) -> void:
	fase = nueva
	_progreso = 0.0
	_duracion_fase = maxf(duracion, 0.001)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if fase == Fase.QUIETO:
		return
	_tiempo += delta
	_progreso += delta / _duracion_fase
	if _progreso >= 1.0:
		match fase:
			Fase.AVISO:
				if _solo_aviso:
					_empezar(Fase.FUNDIDO, duracion_fundido)
				else:
					golpe.activo = true
					golpe_empezo.emit()
					_empezar(Fase.ACTIVO, _duracion_activo)
			Fase.ACTIVO:
				golpe.activo = false
				_empezar(Fase.FUNDIDO, duracion_fundido)
			Fase.FUNDIDO:
				fase = Fase.QUIETO
				termino.emit()
				queue_free()
				return
	queue_redraw()


# --- Dibujo (PROVISIONAL) ----------------------------------------------------------------------

func _draw() -> void:
	match fase:
		Fase.AVISO:
			# Parpadea cada vez más deprisa (de 3 a 12 veces por segundo).
			var frecuencia := lerpf(3.0, 12.0, _progreso)
			var encendido := fmod(_tiempo * frecuencia, 1.0) < 0.6
			var relleno := color_aviso
			relleno.a *= 1.0 if encendido else 0.45
			_dibujar_forma(relleno, color_borde)
		Fase.ACTIVO:
			_dibujar_efecto(1.0)
		Fase.FUNDIDO:
			if not _solo_aviso:
				_dibujar_efecto(1.0 - _progreso)
			else:
				var c := color_aviso
				c.a *= 1.0 - _progreso
				_dibujar_forma(c, Color(color_borde, color_borde.a * (1.0 - _progreso)))


func _dibujar_forma(relleno: Color, borde: Color) -> void:
	if forma == Forma.CIRCULO:
		draw_circle(Vector2.ZERO, roundf(radio), relleno)
		draw_arc(Vector2.ZERO, roundf(radio) - 0.5, 0.0, TAU, 32, borde, 1.0)
	else:
		var r := Rect2((-tamano / 2.0).round(), tamano.round())
		draw_rect(r, relleno)
		draw_rect(r.grow(-0.5), borde, false, 1.0)


func _dibujar_efecto(alfa: float) -> void:
	match efecto:
		Efecto.FUEGO:
			var base := color_fuego
			base.a *= alfa
			_dibujar_forma(base, Color(color_llama, color_llama.a * alfa * 0.6))
			# Llamas: triángulos de 3 px de ancho que suben y bajan a saltos de píxel.
			var llama := color_llama
			llama.a *= alfa
			for i in _llamas.size():
				var p := _llamas[i]
				var alto := 3.0 + roundf(2.0 + 2.0 * sin(_tiempo * 9.0 + float(i) * 1.7))
				draw_colored_polygon(PackedVector2Array([
					p + Vector2(-2, 0), p + Vector2(2, 0), p + Vector2(0, -alto)]), llama)
		Efecto.EXPLOSION:
			# Destello que crece y se apaga.
			var t := clampf(_progreso if fase == Fase.ACTIVO else 1.0, 0.0, 1.0)
			var r := roundf(radio * lerpf(0.6, 1.15, t)) if forma == Forma.CIRCULO else 0.0
			var fuego := color_fuego
			fuego.a = 0.8 * alfa
			if forma == Forma.CIRCULO:
				draw_circle(Vector2.ZERO, r, fuego)
				draw_circle(Vector2.ZERO, roundf(r * 0.55), Color(color_llama, alfa))
			else:
				_dibujar_forma(fuego, Color(color_llama, alfa))
		_:
			pass


## Puntos de las llamas, repartidos dentro de la forma (uno cada ~10 px²·10).
func _preparar_llamas() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(get_instance_id())
	var area := PI * radio * radio if forma == Forma.CIRCULO else tamano.x * tamano.y
	var n := clampi(int(area / 90.0), 3, 60)
	_llamas.clear()
	for i in n:
		var p: Vector2
		if forma == Forma.CIRCULO:
			p = Vector2.from_angle(rng.randf() * TAU) * radio * sqrt(rng.randf()) * 0.85
		else:
			p = Vector2(rng.randf_range(-0.45, 0.45) * tamano.x, rng.randf_range(-0.4, 0.45) * tamano.y)
		_llamas.append(p.round())
