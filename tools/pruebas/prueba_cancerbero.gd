extends "res://tools/pruebas/base_prueba.gd"
## Nivel 4: el Inframundo y Cancerbero, con las zonas y las escenas reales.
## 0) La barrera de abajo del laberinto (requisito INFRAMUNDO) está cerrada sin el Minotauro
##    vencido y abierta con él (que la salida lleva al pasillo lo prueba prueba_laberinto.gd).
## 1) Llegada al pasillo: diálogo, misión de Cancerbero y `inframundo_visto`; la puerta de la
##    derecha lleva a la arena.
## 2) Encuentro: al subir a la arena, diálogo, cae la reja y empieza el combate (barra gris).
## 3) Ataques: fuera de VULNERABLE no se le hiere; cada ataque avisa antes de dañar (los avisos no
##    hacen daño); la voltereta esquiva la mordida; tras embestida/mordida queda vulnerable.
## 4) Furia al bajar del 25 %: se tiñe y caen explosiones.
## 5) Game Over a mitad (reaparecer automático): Cancerbero reiniciado y el combate vuelve a empezar.
## 6) Derrota: diálogo, entrega (misión, bandera, jefes, corazón extra), se aparta, puertas
##    abiertas, reja arriba; al cruzarlas, la pantalla final.
## 7) Guardar/cargar: la arena queda resuelta (sin combate, puertas abiertas).

const LABERINTO := "res://scenes/levels/laberinto.tscn"
const PASILLO := "res://scenes/levels/pasillo_cancerbero.tscn"
const ARENA := "res://scenes/levels/arena_cancerbero.tscn"

var zona: Zona
var cancerbero: Cancerbero
var escena: EscenaCancerbero
var barra: BarraJefe


func tomar_nodos() -> void:
	zona = game.zona_actual
	cancerbero = zona.get_node_or_null(^"Objetos/Jefe/Cancerbero") as Cancerbero
	escena = zona.get_node_or_null(^"Objetos/Eventos/EscenaCancerbero") as EscenaCancerbero
	barra = (game.get_node(^"HUD") as HUD).barra_jefe


func mucha_vida() -> void:
	j.vida.fijar_maximo(400, true)


## Avanza los diálogos hasta que se cumpla `condicion`.
func hablar_hasta(condicion: Callable, max_ticks: int = 4000) -> bool:
	return await esperar_hasta(func() -> bool:
		if Dialogos.abierto:
			accion(&"interactuar", true)
			accion(&"interactuar", false)
		return condicion.call(), max_ticks)


## Zonas de ataque vivas de Cancerbero (en la zona).
func zonas_ataque() -> Array[Node]:
	return zona.find_children("*", "AtaqueZona", true, false)


## Fuerza el siguiente ataque: espera a ESPERA y fija el último para que salga `ataque`.
func forzar(ataque: Cancerbero.Ataque) -> bool:
	var listo := await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.estado == Cancerbero.Estado.ESPERA, 3000)
	if not listo:
		return false
	# Con dos opciones y la semilla fija sale la primera; para elegir con seguridad se llama directo.
	match ataque:
		Cancerbero.Ataque.EMBESTIDA:
			cancerbero.call(&"_preparar_embestida")
		Cancerbero.Ataque.MORDIDA:
			cancerbero.estado = Cancerbero.Estado.ACERCARSE
			cancerbero.set(&"_tiempo", cancerbero.tiempo_acercarse)
		Cancerbero.Ataque.ALIENTO:
			cancerbero.call(&"_aliento")
	cancerbero.set(&"_ultimo_ataque", ataque)
	return true


func ejecutar() -> void:
	tiempo_maximo = 240.0
	await crear_game(true, true)

	# 0) La barrera del laberinto.
	var lab := (load(LABERINTO) as PackedScene).instantiate()
	var barrera := lab.get_node(^"Objetos/Eventos/BarreraInframundo") as BarreraMision
	EstadoJuego.minotauro_derrotado = false
	ok("0) sin el Minotauro vencido, la salida al Inframundo está cerrada", barrera.call(&"_cerrada"))
	EstadoJuego.minotauro_derrotado = true
	ok("0) con él, abierta", not barrera.call(&"_cerrada"))
	lab.free()

	# 1) Llegada al pasillo.
	await ir(PASILLO, "desde_laberinto")
	ok("1) en el pasillo", game.ruta_zona == PASILLO, game.ruta_zona)
	var llega := await hablar_hasta(func() -> bool: return EstadoJuego.inframundo_visto and not j.esta_bloqueado(), 1500)
	ok("1) diálogo de llegada y queda visto", llega)
	ok("1) misión de Cancerbero empezada", EstadoJuego.mision_empezada(EstadoJuego.MISION_DERROTAR_CANCERBERO))
	await ticks(2)
	ok("1) la escena de llegada se libera", game.zona_actual.get_node_or_null(^"Objetos/Eventos/LlegadaInframundo") == null)
	j.global_position = (game.zona_actual.find_child("SalidaArena", true, false) as Node2D).global_position
	var a_arena := await esperar_hasta(func() -> bool: return game.ruta_zona == ARENA and not game.cambiando, 600)
	ok("1) la puerta de la derecha lleva a la arena", a_arena, game.ruta_zona)
	await esperar_normal()
	await ticks(10)
	tomar_nodos()
	ok("1) la arena trae a Cancerbero y su escena", cancerbero != null and escena != null)
	if cancerbero == null or escena == null:
		return
	ok("1) al entrar no empieza aún", escena.fase == EscenaCancerbero.Fase.ESPERANDO and cancerbero.estado == Cancerbero.Estado.INACTIVO,
		"fase %d, estado %d, jugador %s" % [escena.fase, cancerbero.estado, j.global_position])

	# 2) Encuentro.
	j.global_position += Vector2(0, -40)
	var combate := await hablar_hasta(func() -> bool: return escena.fase == EscenaCancerbero.Fase.COMBATE)
	await ticks(3)
	ok("2) encuentro hasta el combate", combate)
	ok("2) reja cerrada", escena.cierre.cerrada)
	ok("2) barra con Cancerbero y gris", barra.visible and barra.jefe() == cancerbero and barra.esta_gris())
	ok("2) Leonidas libre", not j.esta_bloqueado())
	mucha_vida()

	# 3) Invulnerable fuera de VULNERABLE.
	await esperar_hasta(func() -> bool: return cancerbero.estado == Cancerbero.Estado.ESPERA, 600)
	ok("3) en espera es invulnerable", cancerbero.invulnerable and cancerbero.vida.invulnerable_extra)
	cancerbero.hurtbox.recibir_golpe(1, j.global_position)
	await ticks(2)
	ok("3) en espera no se le hiere", cancerbero.vida.vida == cancerbero.vida.vida_max, str(cancerbero.vida.vida))

	# 3a) Embestida: aviso sin daño, carrera, vulnerable.
	ok("3a) se fuerza la embestida", await forzar(Cancerbero.Ataque.EMBESTIDA))
	ok("3a) prepara con un aviso en el suelo", cancerbero.estado == Cancerbero.Estado.PREPARAR_EMBESTIDA and zonas_ataque().size() == 1)
	var vida_j := j.vida.vida
	var corre := await esperar_hasta(func() -> bool: return cancerbero.estado == Cancerbero.Estado.EMBESTIDA, 300)
	ok("3a) el aviso no hace daño y luego carga", corre and j.vida.vida >= vida_j)
	var vuln := await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.vulnerable(), 600)
	ok("3a) tras la carrera queda vulnerable", vuln and not cancerbero.invulnerable and not barra.esta_gris())
	await esperar_hasta(func() -> bool: return not cancerbero.vida.es_invulnerable(), 120)
	var antes := cancerbero.vida.vida
	cancerbero.hurtbox.recibir_golpe(1, j.global_position)
	await ticks(2)
	ok("3a) vulnerable sí se le hiere", cancerbero.vida.vida == antes - 1, str(cancerbero.vida.vida))
	var vuelve := await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.estado == Cancerbero.Estado.ESPERA, 1200)
	ok("3a) vuelve a su sitio invulnerable", vuelve and cancerbero.invulnerable)

	# 3b) Mordida: Leonidas rueda durante el golpe y no recibe daño.
	j.global_position = Vector2(300, 360)
	ok("3b) se fuerza la mordida", await forzar(Cancerbero.Ataque.MORDIDA))
	var muerde := await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.estado == Cancerbero.Estado.MORDIDA, 600)
	ok("3b) se acerca y avisa con 3 zonas", muerde and zonas_ataque().size() == 3, str(zonas_ataque().size()))
	# Leonidas dentro de la zona central.
	var central: AtaqueZona = null
	for z in zonas_ataque():
		if central == null or (z as Node2D).global_position.y > central.global_position.y:
			central = z as AtaqueZona
	j.global_position = central.global_position
	await ticks(2)
	await esperar_hasta(func() -> bool: return not j.vida.es_invulnerable(), 300)
	var vida_antes := j.vida.vida
	# Rodar justo antes del golpe.
	await esperar_hasta(func() -> bool: return not is_instance_valid(central) or central._progreso > 0.85, 600)
	j.animador.orientar(Vector2.DOWN) # rueda alejándose (hacia él chocaría con su cuerpo)
	accion(&"pirueta", true)
	accion(&"pirueta", false)
	var vuln_m := await esperar_hasta(func() -> bool: return cancerbero.vulnerable(), 300)
	ok("3b) la voltereta esquiva la mordida", j.vida.vida == vida_antes, "%d → %d" % [vida_antes, j.vida.vida])
	ok("3b) tras morder queda vulnerable", vuln_m)

	# 3c) Mordida sin rodar: hace daño.
	await esperar_hasta(func() -> bool: return cancerbero.estado == Cancerbero.Estado.ESPERA, 1200)
	j.global_position = Vector2(300, 360)
	ok("3c) otra mordida", await forzar(Cancerbero.Ataque.MORDIDA))
	await esperar_hasta(func() -> bool: return cancerbero.estado == Cancerbero.Estado.MORDIDA, 600)
	central = null
	for z in zonas_ataque():
		if central == null or (z as Node2D).global_position.y > central.global_position.y:
			central = z as AtaqueZona
	await esperar_hasta(func() -> bool: return not j.vida.es_invulnerable(), 300)
	vida_antes = j.vida.vida
	var dano := [false]
	await esperar_hasta(func() -> bool:
		if is_instance_valid(central):
			j.global_position = central.global_position
		if j.vida.vida < vida_antes:
			dano[0] = true
		return cancerbero.vulnerable(), 600)
	ok("3c) quieto en la zona, la mordida hace daño (%d)" % cancerbero.danio_mordida, dano[0] and vida_antes - j.vida.vida == cancerbero.danio_mordida,
		"%d → %d" % [vida_antes, j.vida.vida])

	# 3d) Aliento: franjas de fuego que dañan de forma continua.
	await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.estado == Cancerbero.Estado.ESPERA, 1200)
	ok("3d) se fuerza el aliento", await forzar(Cancerbero.Ataque.ALIENTO))
	var franjas := zonas_ataque()
	ok("3d) %d franjas de fuego" % cancerbero.franjas_aliento, franjas.size() >= 1 and franjas.size() <= cancerbero.franjas_aliento, str(franjas.size()))
	# Referencia débil: la franja se libera sola y una lambda no puede capturar un objeto liberado.
	var franja: WeakRef = weakref(franjas[0])
	vida_antes = j.vida.vida
	var golpes := [0, vida_antes]
	await esperar_hasta(func() -> bool:
		var f := franja.get_ref() as AtaqueZona
		if f:
			j.global_position = Vector2(f.global_position.x - 120.0, f.global_position.y)
		if j.vida.vida < golpes[1]:
			golpes[0] += 1
		golpes[1] = j.vida.vida
		return f == null, 1200)
	ok("3d) el fuego quita vida varias veces", golpes[0] >= 2, "golpes: %d" % golpes[0])
	ok("3d) tras el aliento no repite aliento", cancerbero.get(&"_ultimo_ataque") != Cancerbero.Ataque.ALIENTO,
		str(cancerbero.get(&"_ultimo_ataque")))
	mucha_vida()

	# 4) Furia.
	await esperar_hasta(func() -> bool: return cancerbero.vulnerable() or cancerbero.estado == Cancerbero.Estado.ESPERA, 1200)
	cancerbero.invulnerable = false
	await esperar_hasta(func() -> bool: return not cancerbero.vida.es_invulnerable(), 120)
	cancerbero.vida.recibir_danio(cancerbero.vida.vida - ceili(cancerbero.vida.vida_max * cancerbero.umbral_furia))
	var en_furia := await esperar_hasta(func() -> bool:
		mucha_vida()
		return cancerbero.furia, 1500)
	ok("4) a ≤ 25 % entra en furia", en_furia, str(cancerbero.vida.vida))
	var explota := await esperar_hasta(func() -> bool:
		mucha_vida()
		for z in zonas_ataque():
			if (z as AtaqueZona).forma == AtaqueZona.Forma.CIRCULO and (z as AtaqueZona).radio == cancerbero.radio_furia:
				return true
		return false, 1200)
	ok("4) caen explosiones en círculos rojos", explota)

	# 5) Game Over a mitad.
	j.reaparecer_automatico = true
	j.murio.disconnect(game._al_morir_jugador)
	j.vida.fijar_maximo(12, true)
	await esperar_hasta(func() -> bool: return not j.vida.es_invulnerable(), 300)
	j.vida.recibir_danio(99)
	var reinicia := await esperar_hasta(func() -> bool: return escena.fase == EscenaCancerbero.Fase.ESPERANDO or escena.fase == EscenaCancerbero.Fase.ENCUENTRO, 1200)
	await ticks(3)
	ok("5) tras morir el combate se reinicia", reinicia)
	ok("5) Cancerbero con vida llena y sin furia", cancerbero.vida.vida == cancerbero.vida.vida_max and not cancerbero.furia)
	ok("5) sin barra ni ataques en el suelo", not barra.visible and zonas_ataque().is_empty())
	ok("5) nada ganado", not EstadoJuego.cancerbero_derrotado and EstadoJuego.corazones_extra == 0)
	# Reaparece en la entrada (fuera del Disparador): al subir vuelve a empezar.
	if escena.fase == EscenaCancerbero.Fase.ESPERANDO:
		await esperar_normal()
		j.global_position += Vector2(0, -40)
	combate = await hablar_hasta(func() -> bool: return escena.fase == EscenaCancerbero.Fase.COMBATE)
	await ticks(3)
	ok("5) segundo encuentro hasta el combate", combate)

	# 6) Derrota.
	mucha_vida()
	await esperar_hasta(func() -> bool: return cancerbero.estado == Cancerbero.Estado.ESPERA, 1200)
	cancerbero.invulnerable = false
	await esperar_hasta(func() -> bool: return not cancerbero.vida.es_invulnerable(), 120)
	var pos_cancerbero := cancerbero.global_position
	cancerbero.vida.recibir_danio(99)
	await ticks(2)
	ok("6) Cancerbero DERROTADO (no muere)", cancerbero.estado == Cancerbero.Estado.DERROTADO and is_instance_valid(cancerbero))
	ok("6) sin barra y Leonidas bloqueado", not barra.visible and j.esta_bloqueado())
	j.vida.fijar_maximo(12, false)
	j.vida.vida = 4
	var resuelta := await hablar_hasta(func() -> bool: return escena.fase == EscenaCancerbero.Fase.RESUELTA, 3000)
	await ticks(3)
	ok("6) diálogos hasta el final", resuelta)
	ok("6) entrega: misión, bandera y jefes", EstadoJuego.mision_completada(EstadoJuego.MISION_DERROTAR_CANCERBERO)
		and EstadoJuego.cancerbero_derrotado and EstadoJuego.jefes_derrotados == 1, str(EstadoJuego.jefes_derrotados))
	ok("6) corazón extra que cura del todo", EstadoJuego.corazones_extra == 1 and j.vida.vida_max == 16 and j.vida.vida == 16,
		"%d/%d" % [j.vida.vida, j.vida.vida_max])
	ok("6) Cancerbero se aparta", cancerbero.global_position.distance_to(pos_cancerbero + escena.apartarse) < 1.0)
	ok("6) puertas abiertas y reja arriba", escena.puertas_abiertas.visible and not escena.cierre.cerrada)
	ok("6) Leonidas libre", not j.esta_bloqueado())
	var charla := cancerbero.get_node(^"Charla") as ZonaDialogo
	ok("6) Cancerbero con su recordatorio", charla.dialogo == escena.dialogo_recordatorio)

	# 6b) Cruzar las puertas → pantalla final (guarda antes).
	j.global_position = (escena.salida_puertas.get_node(^"Forma") as Node2D).global_position
	var fin := await esperar_hasta(func() -> bool: return game.pantalla_fin.abierta, 300)
	ok("6b) al cruzar las puertas sale la pantalla final", fin and get_tree().paused,
		"jugador %s, salida %s, vigila %s, fase %d" % [j.global_position, escena.salida_puertas.global_position, escena.salida_puertas.monitoring, escena.fase])
	get_tree().paused = false
	game.pantalla_fin.visible = false

	# 7) Cargar: la arena queda resuelta.
	await liberar_game()
	EstadoJuego.reiniciar()
	ok("7) carga la partida guardada al final", EstadoJuego.cargar())
	ok("7) con Cancerbero vencido", EstadoJuego.cancerbero_derrotado and EstadoJuego.jefes_derrotados == 1)
	await crear_game(false, false)
	await ticks(30)
	tomar_nodos()
	ok("7) en la arena", game.ruta_zona == ARENA, game.ruta_zona)
	ok("7) sin combate, Cancerbero derrotado y puertas abiertas", escena != null and escena.fase == EscenaCancerbero.Fase.RESUELTA
		and cancerbero.estado == Cancerbero.Estado.DERROTADO and escena.puertas_abiertas.visible)
	ok("7) sin bloqueo ni barra", not j.esta_bloqueado() and not barra.visible)
