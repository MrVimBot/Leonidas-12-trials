@tool
class_name Hitbox
extends Area2D
## Zona que HACE daño: cada tick de física, mientras está `activo`, busca qué toca y llama a
## `recibir_golpe(danio, origen)` en cada objetivo que lo implemente (Hurtbox, vasijas,
## arbustos...); `origen` es la posición global del Hitbox. Ignora a su `owner`.
## Por defecto golpea una sola vez a cada objetivo por activación (`continuo` = false: la
## espada); con `continuo` = true repite cada tick (contacto de un enemigo, nube tóxica).
## No usa `get_overlapping_bodies()` ni señales: `consultar()` pregunta directamente al espacio
## físico con las formas del área, así puede golpear en el mismo tick en que se activa
## (`get_overlapping_*` y `body_entered` van con un tick de retraso; comprobado en Godot 4.7.2,
## también con StaticBody2D). Las consultas se reutilizan (una por forma) para no crear
## objetos en cada tick; también la usa `ComponenteInteraccion`. El daño va en cuartos de corazón.
## Capa y máscara: en la capa golpe_jugador/golpe_enemigo, con máscara de lo que puede golpear.
## `@tool` solo para avisar en el editor si le falta su CollisionShape2D; en el editor no hace
## nada más (no toca `monitoring` ni golpea).

## Al golpear a un objetivo (una vez por objetivo, salvo `continuo`).
signal golpeo(objetivo: Node)

## Daño en cuartos de corazón (4 = un corazón).
@export var danio: int = 1
## Si está activo busca objetivos; al pasar de false a true olvida a quién golpeó ya.
@export var activo: bool = true:
	set(valor):
		if valor and not activo:
			_golpeados.clear() # nueva activación = puede volver a golpear a todos
		activo = valor
## Si es true golpea en cada tick mientras haya contacto, en vez de una vez por activación.
@export var continuo: bool = false
## Ataques en el suelo (fuego, explosiones, zonas avisadas): solo golpea si los PIES del
## objetivo (la posición del nodo padre de su Hurtbox) caen dentro de alguna forma. Sin esto
## cuenta todo el cuerpo y una franja de fuego quema a Leonidas con los pies fuera, porque su
## Hurtbox sube hasta la cabeza (vista cenital: lo de arriba en pantalla no está en el suelo).
@export var por_los_pies: bool = false
## Con `por_los_pies`: píxeles que se encoge cada forma (perdona rozar el borde dibujado).
@export var margen_pies: float = 0.0

var _golpeados: Array[Node] = []
## Consultas reutilizadas: CollisionShape2D -> PhysicsShapeQueryParameters2D.
var _consultas: Dictionary = {}


func _ready() -> void:
	# En el editor no cambia `monitoring` (se guardaría en la escena).
	if Engine.is_editor_hint():
		return
	monitoring = false


func _get_configuration_warnings() -> PackedStringArray:
	var avisos := PackedStringArray()
	# `consultar()` solo usa CollisionShape2D (no CollisionPolygon2D). Que no tenga ninguna
	# forma ya lo avisa el propio Area2D.
	if not get_children().any(func(c: Node) -> bool: return c is CollisionShape2D):
		avisos.append("Necesita un CollisionShape2D hijo (la zona que golpea; CollisionPolygon2D no sirve).")
	return avisos


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or not activo:
		return
	for objetivo in consultar(self, collision_mask, _consultas):
		_golpear(objetivo)


func _golpear(objetivo: Node) -> void:
	if not objetivo.has_method(&"recibir_golpe") or objetivo == owner:
		return
	if por_los_pies and not _pies_dentro(objetivo):
		return
	if not continuo:
		if objetivo in _golpeados:
			return
		_golpeados.append(objetivo)
	# Duck typing a propósito: Hurtbox, ObjetoAgarrable, Decorado y arbustos lo implementan.
	objetivo.call(&"recibir_golpe", danio, global_position)
	golpeo.emit(objetivo)


## ¿Los pies de `objetivo` (la posición global de su padre, o la suya) caen dentro de alguna
## forma, encogida `margen_pies`? Rectángulos y círculos (las formas de los ataques de suelo).
func _pies_dentro(objetivo: Node) -> bool:
	var dueno := objetivo.get_parent() as Node2D
	if dueno == null:
		dueno = objetivo as Node2D
	if dueno == null:
		return true
	for c in get_children():
		var forma := c as CollisionShape2D
		if forma == null or forma.disabled or forma.shape == null:
			continue
		var local := forma.global_transform.affine_inverse() * dueno.global_position
		if forma.shape is CircleShape2D:
			if local.length() <= (forma.shape as CircleShape2D).radius - margen_pies:
				return true
		elif forma.shape.get_rect().grow(-margen_pies).has_point(local):
			return true
	return false


## Qué tocan ahora las formas de `area` en las capas de `mascara` (máx. 16 por forma, sin
## el propio `area`). `cache` guarda las consultas de físicas: pasar siempre el mismo
## Dictionary en cada llamada para reutilizarlas (sin él se crean nuevas cada vez).
## Se actualizan transform, forma y máscara por si cambiaron (p. ej. `ComponenteAtaque`).
static func consultar(area: Area2D, mascara: int, cache: Dictionary = {}) -> Array[Node]:
	var res: Array[Node] = []
	var espacio := area.get_world_2d().direct_space_state
	var usadas := 0
	for c in area.get_children():
		var forma := c as CollisionShape2D
		if forma == null or forma.disabled or forma.shape == null:
			continue
		var q: PhysicsShapeQueryParameters2D = cache.get(forma)
		if q == null:
			q = PhysicsShapeQueryParameters2D.new()
			q.collide_with_areas = true
			q.collide_with_bodies = true
			cache[forma] = q
		if q.shape != forma.shape:
			q.shape = forma.shape
		q.transform = forma.global_transform
		q.collision_mask = mascara
		usadas += 1
		for h in espacio.intersect_shape(q, 16):
			var n: Node = h.collider
			if n != area and n not in res:
				res.append(n)
	# Limpia las formas que ya no existen (la clave sería un objeto liberado).
	if cache.size() > usadas:
		for k: Variant in cache.keys():
			if not is_instance_valid(k):
				cache.erase(k)
	return res
