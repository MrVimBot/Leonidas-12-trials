class_name Cancerbero
extends CharacterBody2D
## Jefe del Inframundo (nivel 4; Guión pp. 113–121). Hereda de
## scenes/enemies/enemigo_pintado.tscn, pero su arte es pixel art (resources/sprite_frames/
## cancerbero.tres, solo `idle`: la artista no mandó más animaciones), así que su `Sprite` va a
## escala 1 y con el filtro del proyecto. Todo lo demás son efectos: se desliza, tiembla, se
## tiñe y avisa de cada ataque con zonas rojas en el suelo (`AtaqueZona`).
##
## Ataques del guion (los números, en los exports):
##   EMBESTIDA  1 s de preparación (tiembla; el rectángulo rojo enseña la trayectoria, fijada al
##              empezar: hay que apartarse de lado) → carrera en línea recta hasta la pared
##              (`Contacto` con daño de embestida) → VULNERABLE 2 s.
##   MORDIDA    se acerca a Leonidas → 3 zonas delante de él (izquierda, centro, derecha) 1,5 s
##              → muerden (un tirón hacia delante) → VULNERABLE 1,5 s.
##   ALIENTO    ruge y llena franjas de la arena de fuego 4 s (una a la altura de Leonidas): un
##              cuarto de corazón por intervalo. Mientras arden sigue atacando.
##   FURIA      al bajar del 25 % de vida (una vez): ruge, se tiñe de rojo y desde entonces cada
##              `intervalo_furia` s caen explosiones en círculos rojos (uno sobre Leonidas); los
##              demás ataques van más deprisa (`factor_furia`).
## Solo se le puede herir en VULNERABLE (`vida.invulnerable_extra` el resto del tiempo; la barra
## del jefe se pone gris): «después de determinados ataques quedará vulnerable» (p. 120).
## Después del aliento siempre elige embestida o mordida (para que siempre llegue un hueco).
##
## Es un jefe, como Medusa y el Minotauro: a 0 de vida no muere (desconecta el `Muerte`
## heredado), queda DERROTADO (agotado) y emite `derrotado`. API para `EscenaCancerbero`:
## `empezar_combate()`, `reiniciar()`, `quedarse_derrotado()` y `apartarse()`.

signal derrotado
## Cambia al quedar invulnerable o vulnerable: la barra del jefe se pone gris.
signal invulnerable_cambio(activa: bool)

enum Estado { INACTIVO, ESPERA, PREPARAR_EMBESTIDA, EMBESTIDA, ACERCARSE, MORDIDA, ALIENTO, VULNERABLE, VOLVER, DERROTADO }
enum Ataque { EMBESTIDA, MORDIDA, ALIENTO }

## Escena de los avisos/ataques en el suelo.
@export var escena_zona: PackedScene
## Suelo de la arena en coordenadas globales: la embestida acaba en su borde y las franjas y
## explosiones caen dentro. Lo pone la zona.
@export var area_combate := Rect2(40, 180, 520, 244)

@export_group("General")
## Segundos entre un ataque y el siguiente.
@export var pausa := 1.0
## Al volver a su sitio y al acercarse (px/s).
@export var velocidad_caminar := 60.0
## Daño de tocarle fuera de la embestida (cuartos de corazón).
@export var danio_contacto := 2

@export_group("Embestida")
@export var preparar_embestida := 1.0
@export var velocidad_embestida := 300.0
@export var danio_embestida := 4
## Ancho del rectángulo de aviso (algo más que su cuerpo).
@export var ancho_embestida := 40.0
@export var vulnerable_embestida := 2.0
## Píxeles que tiembla al prepararse.
@export var temblor := 1.0

@export_group("Mordida")
## Segundos como mucho acercándose antes de morder.
@export var tiempo_acercarse := 2.5
## Se para a esta distancia de Leonidas (los pies de Leonidas quedan en la zona central).
@export var distancia_mordida := 48.0
@export var aviso_mordida := 1.5
@export var danio_mordida := 4
@export var vulnerable_mordida := 1.5
## Centro de las 3 zonas respecto a sus pies (mira hacia abajo; la del centro, más lejos).
@export var zonas_mordida: Array[Vector2] = [Vector2(-40, 34), Vector2(0, 48), Vector2(40, 34)]
@export var radio_mordida := 18.0

@export_group("Aliento")
@export var aviso_aliento := 0.8
@export var duracion_aliento := 4.0
## Por intervalo de invulnerabilidad de Leonidas (¼ de corazón).
@export var danio_aliento := 1
@export var franjas_aliento := 2
@export var alto_franja := 28.0
## Segundos que espera tras soltar el fuego antes del siguiente ataque.
@export var espera_aliento := 1.0

@export_group("Furia")
## Fracción de vida a la que empieza (0,25 = 25 %).
@export_range(0.0, 1.0) var umbral_furia := 0.25
@export var intervalo_furia := 2.5
@export var circulos_furia := 3
@export var aviso_furia := 2.0
@export var danio_furia := 8
@export var radio_furia := 20.0
## Multiplica pausas y preparaciones en furia (más deprisa).
@export var factor_furia := 0.7
## Franjas de fuego en furia.
@export var franjas_furia := 3
@export var color_furia := Color(1.0, 0.72, 0.72)

@export_group("Sonido")
@export var sonido_rugido: AudioStreamPlayer2D
@export var sonido_embestida: AudioStreamPlayer2D
@export var sonido_choque: AudioStreamPlayer2D
@export var sonido_mordida: AudioStreamPlayer2D
@export var sonido_fuego: AudioStreamPlayer2D
@export var sonido_explosion: AudioStreamPlayer2D

var estado := Estado.INACTIVO
## En furia (≤ `umbral_furia` de vida).
var furia := false
## True mientras no se le puede herir en combate.
var invulnerable := false:
	set(valor):
		if valor == invulnerable:
			return
		invulnerable = valor
		vida.invulnerable_extra = valor
		invulnerable_cambio.emit(valor)

var _ultimo_ataque := -1
var _tiempo := 0.0
var _tiempo_furia := 0.0
var _furia_pendiente := false
var _direccion := Vector2.DOWN
var _recorrido := 0.0
var _largo := 0.0
var _posicion_inicial := Vector2.ZERO
var _offset_sprite := Vector2.ZERO
## Zonas de ataque vivas (para quitarlas al acabar o reiniciar).
var _zonas: Array[AtaqueZona] = []
var _tween: Tween
var _rng := RandomNumberGenerator.new()

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var movimiento: ComponenteMovimiento = $Movimiento
@onready var animador: AnimadorDireccional = $Animador
@onready var vida: ComponenteVida = $Vida
@onready var deteccion: ComponenteDeteccion = $Deteccion
@onready var parpadeo: ComponenteParpadeo = $Parpadeo
@onready var hurtbox: Hurtbox = $Hurtbox
@onready var contacto: Hitbox = $Contacto


func _ready() -> void:
	# Como Medusa y el Minotauro: la base trae `Muerte` conectado a `vida.murio` y en una escena
	# heredada no se puede quitar el nodo; un jefe no muere (DERROTADO).
	var muerte := $Muerte as ComponenteMuerte
	if vida.murio.is_connected(muerte.morir):
		vida.murio.disconnect(muerte.morir)
	vida.danado.connect(_al_recibir_danio)
	vida.murio.connect(_al_ser_derrotado)
	movimiento.choco.connect(_al_chocar)
	_posicion_inicial = global_position
	_offset_sprite = sprite.offset
	_rng.randomize()
	reiniciar()


func _physics_process(delta: float) -> void:
	if estado == Estado.INACTIVO or estado == Estado.DERROTADO:
		movimiento.detener()
		return
	_tiempo -= delta
	if furia:
		_tiempo_furia -= delta
		if _tiempo_furia <= 0.0:
			_tiempo_furia = intervalo_furia
			_lanzar_explosiones()
	match estado:
		Estado.ESPERA:
			movimiento.frenar(delta)
			if _tiempo <= 0.0:
				_elegir_ataque()
		Estado.PREPARAR_EMBESTIDA:
			movimiento.detener()
			# Tiembla a saltos de píxel.
			sprite.offset = _offset_sprite + Vector2(roundf(_rng.randf_range(-temblor, temblor)), 0.0)
			if _tiempo <= 0.0:
				sprite.offset = _offset_sprite
				_empezar_carrera()
		Estado.EMBESTIDA:
			var paso := velocidad_embestida * delta
			_recorrido += paso
			movimiento.impulsar(_direccion * velocidad_embestida)
			if _recorrido >= _largo:
				_acabar_carrera(false)
		Estado.ACERCARSE:
			_acercarse(delta)
		Estado.MORDIDA, Estado.ALIENTO:
			movimiento.detener()
			if _tiempo <= 0.0:
				_tras_ataque()
		Estado.VULNERABLE:
			movimiento.detener()
			# Jadea: sube y baja 1 px.
			sprite.offset = _offset_sprite + Vector2(0.0, roundf(0.5 + 0.5 * sin(_tiempo * 10.0)))
			if _tiempo <= 0.0:
				sprite.offset = _offset_sprite
				invulnerable = true
				estado = Estado.VOLVER
		Estado.VOLVER:
			var hacia := _posicion_inicial - global_position
			if hacia.length() <= 2.0:
				movimiento.detener()
				_esperar(pausa)
			else:
				movimiento.mover(hacia.normalized(), delta, velocidad_caminar)


# --- API ------------------------------------------------------------------------------------

func empezar_combate() -> void:
	if estado != Estado.INACTIVO:
		return
	contacto.activo = true
	hurtbox.activo = true
	invulnerable = true
	_tiempo_furia = intervalo_furia
	_esperar(pausa)


## Como al principio: en su sitio, vida llena, INACTIVO, sin furia ni ataques en el suelo.
func reiniciar() -> void:
	_matar_tween()
	_quitar_zonas()
	estado = Estado.INACTIVO
	global_position = _posicion_inicial
	movimiento.detener()
	contacto.activo = false
	contacto.danio = danio_contacto
	hurtbox.activo = false
	vida.restaurar()
	parpadeo.detener()
	invulnerable = false
	furia = false
	_furia_pendiente = false
	_ultimo_ataque = -1
	sprite.offset = _offset_sprite
	sprite.self_modulate = Color.WHITE
	sprite.scale = Vector2.ONE
	animador.reproducir_fija(&"idle", false)


## Derrotado sin escena (la arena ya resuelta al cargarla): agotado y quieto, sin la señal.
func quedarse_derrotado() -> void:
	_derrotar()


## Tras el trato se aparta de las puertas (camina de lado). Con `await`.
func apartarse(desplazamiento := Vector2(-72, 8), duracion := 1.2) -> void:
	_matar_tween()
	_tween = create_tween()
	_tween.tween_property(self, ^"global_position", global_position + desplazamiento, duracion)
	await _tween.finished


## ¿Se le puede herir ahora? (para las pruebas)
func vulnerable() -> bool:
	return estado == Estado.VULNERABLE


# --- Elegir ---------------------------------------------------------------------------------

func _esperar(segundos: float) -> void:
	estado = Estado.ESPERA
	_tiempo = segundos * (factor_furia if furia else 1.0)
	if _furia_pendiente:
		_empezar_furia()


func _elegir_ataque() -> void:
	var opciones: Array[int] = [Ataque.EMBESTIDA, Ataque.MORDIDA, Ataque.ALIENTO]
	if _ultimo_ataque == Ataque.ALIENTO:
		opciones = [Ataque.EMBESTIDA, Ataque.MORDIDA]
	elif _ultimo_ataque >= 0:
		opciones.erase(_ultimo_ataque)
	var ataque: int = opciones[_rng.randi_range(0, opciones.size() - 1)]
	_ultimo_ataque = ataque
	match ataque:
		Ataque.EMBESTIDA:
			_preparar_embestida()
		Ataque.MORDIDA:
			estado = Estado.ACERCARSE
			_tiempo = tiempo_acercarse
		Ataque.ALIENTO:
			_aliento()


func _tras_ataque() -> void:
	match estado:
		Estado.MORDIDA:
			_quedar_vulnerable(vulnerable_mordida)
		_:
			_esperar(pausa)


func _quedar_vulnerable(segundos: float) -> void:
	estado = Estado.VULNERABLE
	_tiempo = segundos
	invulnerable = false


# --- Embestida ------------------------------------------------------------------------------

func _preparar_embestida() -> void:
	var objetivo := _objetivo()
	_direccion = (objetivo - global_position).normalized() if objetivo != global_position else Vector2.DOWN
	_largo = _distancia_al_borde(global_position, _direccion)
	var aviso := _nueva_zona()
	aviso.forma = AtaqueZona.Forma.RECTANGULO
	aviso.tamano = Vector2(_largo, ancho_embestida)
	_poner(aviso)
	aviso.global_position = global_position + _direccion * _largo / 2.0
	aviso.rotation = _direccion.angle()
	estado = Estado.PREPARAR_EMBESTIDA
	_tiempo = preparar_embestida * (factor_furia if furia else 1.0)
	aviso.solo_aviso(_tiempo)
	if sonido_rugido:
		sonido_rugido.play()


func _empezar_carrera() -> void:
	estado = Estado.EMBESTIDA
	_recorrido = 0.0
	contacto.danio = danio_embestida
	if sonido_embestida:
		sonido_embestida.play()


func _acabar_carrera(contra_pared: bool) -> void:
	movimiento.detener()
	contacto.danio = danio_contacto
	if contra_pared:
		var game := Game.actual(self)
		if game:
			game.camara.sacudir(3.0, 0.3)
		if sonido_choque:
			sonido_choque.play()
	_quedar_vulnerable(vulnerable_embestida)


func _al_chocar(colision: KinematicCollision2D) -> void:
	# Solo cuenta un choque de frente (pegado a una pared de lado hay «choques» cada tick).
	if estado == Estado.EMBESTIDA and colision.get_normal().dot(_direccion) < -0.5:
		_acabar_carrera(true)


## Distancia desde `desde` hasta el borde de `area_combate` siguiendo `dir`.
func _distancia_al_borde(desde: Vector2, dir: Vector2) -> float:
	var t := INF
	if dir.x > 0.001:
		t = minf(t, (area_combate.end.x - desde.x) / dir.x)
	elif dir.x < -0.001:
		t = minf(t, (area_combate.position.x - desde.x) / dir.x)
	if dir.y > 0.001:
		t = minf(t, (area_combate.end.y - desde.y) / dir.y)
	elif dir.y < -0.001:
		t = minf(t, (area_combate.position.y - desde.y) / dir.y)
	return clampf(t, 16.0, 2000.0)


# --- Mordida --------------------------------------------------------------------------------

func _acercarse(delta: float) -> void:
	var objetivo := _objetivo()
	# Se coloca encima de Leonidas: las mordidas caen delante (abajo).
	var meta := objetivo - Vector2(0.0, distancia_mordida)
	meta.x = clampf(meta.x, area_combate.position.x + 20.0, area_combate.end.x - 20.0)
	meta.y = clampf(meta.y, area_combate.position.y + 4.0, area_combate.end.y - 60.0)
	var hacia := meta - global_position
	if hacia.length() <= 4.0 or _tiempo <= 0.0:
		movimiento.detener()
		_morder()
		return
	movimiento.mover(hacia.normalized(), delta, velocidad_caminar)


func _morder() -> void:
	estado = Estado.MORDIDA
	var aviso := aviso_mordida * (factor_furia if furia else 1.0)
	var primera: AtaqueZona = null
	for centro in zonas_mordida:
		var z := _nueva_zona()
		z.forma = AtaqueZona.Forma.CIRCULO
		z.radio = radio_mordida
		z.efecto = AtaqueZona.Efecto.EXPLOSION
		_poner(z)
		z.global_position = global_position + centro
		z.lanzar(aviso, danio_mordida, 0.12)
		if primera == null:
			primera = z
	if primera:
		primera.golpe_empezo.connect(_al_morder)
	_tiempo = aviso + 0.3


## Las tres cabezas muerden: un tirón del dibujo hacia delante.
func _al_morder() -> void:
	if estado != Estado.MORDIDA:
		return
	if sonido_mordida:
		sonido_mordida.play()
	_matar_tween()
	_tween = create_tween()
	_tween.tween_property(sprite, ^"offset", _offset_sprite + Vector2(0, 6), 0.06)
	_tween.tween_property(sprite, ^"offset", _offset_sprite, 0.2)


# --- Aliento --------------------------------------------------------------------------------

func _aliento() -> void:
	estado = Estado.ALIENTO
	if sonido_rugido:
		sonido_rugido.play()
	var n := franjas_furia if furia else franjas_aliento
	var alturas: Array[float] = []
	# La primera, a la altura de Leonidas (obliga a moverse); las demás, separadas.
	alturas.append(clampf(_objetivo().y, area_combate.position.y + alto_franja / 2.0, area_combate.end.y - alto_franja / 2.0))
	var intentos := 0
	while alturas.size() < n and intentos < 40:
		intentos += 1
		var y := _rng.randf_range(area_combate.position.y + alto_franja / 2.0, area_combate.end.y - alto_franja / 2.0)
		if alturas.all(func(otra: float) -> bool: return absf(otra - y) >= alto_franja * 1.6):
			alturas.append(y)
	var primera: AtaqueZona = null
	for y in alturas:
		var z := _nueva_zona()
		z.forma = AtaqueZona.Forma.RECTANGULO
		z.tamano = Vector2(area_combate.size.x, alto_franja)
		z.efecto = AtaqueZona.Efecto.FUEGO
		_poner(z)
		z.global_position = Vector2(area_combate.get_center().x, roundf(y))
		z.lanzar(aviso_aliento, danio_aliento, duracion_aliento, true)
		if primera == null:
			primera = z
	if primera and sonido_fuego:
		primera.golpe_empezo.connect(sonido_fuego.play)
	_tiempo = (aviso_aliento + espera_aliento) * (factor_furia if furia else 1.0)


# --- Furia ----------------------------------------------------------------------------------

func _empezar_furia() -> void:
	_furia_pendiente = false
	furia = true
	_tiempo_furia = 0.6
	sprite.self_modulate = color_furia
	if sonido_rugido:
		sonido_rugido.play()
	var game := Game.actual(self)
	if game:
		game.camara.sacudir(4.0, 0.6)


func _lanzar_explosiones() -> void:
	var puntos: Array[Vector2] = [_objetivo()]
	var intentos := 0
	var margen := Vector2(radio_furia, radio_furia)
	while puntos.size() < circulos_furia and intentos < 40:
		intentos += 1
		var p := Vector2(
				_rng.randf_range(area_combate.position.x + margen.x, area_combate.end.x - margen.x),
				_rng.randf_range(area_combate.position.y + margen.y, area_combate.end.y - margen.y))
		if puntos.all(func(otro: Vector2) -> bool: return otro.distance_to(p) >= radio_furia * 2.5):
			puntos.append(p)
	var primera: AtaqueZona = null
	for p in puntos:
		var z := _nueva_zona()
		z.forma = AtaqueZona.Forma.CIRCULO
		z.radio = radio_furia
		z.efecto = AtaqueZona.Efecto.EXPLOSION
		_poner(z)
		z.global_position = p.round()
		z.lanzar(aviso_furia, danio_furia, 0.15)
		if primera == null:
			primera = z
	if primera:
		primera.golpe_empezo.connect(_al_explotar)


func _al_explotar() -> void:
	if sonido_explosion:
		sonido_explosion.play()
	var game := Game.actual(self)
	if game:
		game.camara.sacudir(2.0, 0.2)


# --- Daño y derrota -------------------------------------------------------------------------

func _al_recibir_danio(_cantidad: int, _origen: Vector2) -> void:
	if vida.muerto:
		return
	parpadeo.parpadear(vida.tiempo_invulnerable())
	if not furia and not _furia_pendiente and vida.vida <= ceili(vida.vida_max * umbral_furia):
		# Empieza al acabar el ataque en curso (en la siguiente espera).
		_furia_pendiente = true


func _al_ser_derrotado() -> void:
	_derrotar()
	derrotado.emit()


## Agotado: quieto, sin golpes ni Hurtbox, un poco agachado y apagado.
func _derrotar() -> void:
	estado = Estado.DERROTADO
	_quitar_zonas()
	_matar_tween()
	movimiento.detener()
	parpadeo.detener()
	contacto.set_deferred(&"activo", false)
	hurtbox.set_deferred(&"activo", false)
	invulnerable = false
	furia = false
	_furia_pendiente = false
	sprite.offset = _offset_sprite
	sprite.self_modulate = Color(0.75, 0.7, 0.7)
	# Agachado (PROVISIONAL: no hay pose de derrota). La posición del nodo son los pies.
	sprite.scale = Vector2(1.0, 0.94)
	animador.reproducir_fija(&"idle", false)


# --- Ayudantes ------------------------------------------------------------------------------

## Pies de Leonidas (o justo debajo de él si no lo ve).
func _objetivo() -> Vector2:
	if deteccion.viendo():
		return deteccion.objetivo.global_position
	return global_position + Vector2(0, 80)


## Sin añadir al árbol: su forma se configura antes, porque `AtaqueZona._ready` crea la forma
## del golpe a partir de ella.
func _nueva_zona() -> AtaqueZona:
	return escena_zona.instantiate() as AtaqueZona


## Junto al jefe (bajo los personajes por su `z_index`) y apuntada para poder quitarla.
func _poner(z: AtaqueZona) -> void:
	get_parent().add_child(z)
	_zonas.append(z)
	z.tree_exiting.connect(func() -> void: _zonas.erase(z))


func _quitar_zonas() -> void:
	for z in _zonas.duplicate():
		if is_instance_valid(z):
			z.queue_free()
	_zonas.clear()


func _matar_tween() -> void:
	if _tween:
		_tween.kill()
		_tween = null
