extends "res://tools/pruebas/base_prueba.gd"
## Menú principal → «Jefes» (acceso directo a las peleas, `AccesoJefe`):
##  a) el botón «Jefes» va justo debajo de «Jugar»; abre la lista con Medusa, Minotauro, Cancerbero
##     y Ares (desactivado, sin foco); el foco empieza en Medusa, abajo/arriba dan la vuelta y Esc
##     vuelve al menú con el foco en «Jefes»; cada botón pasa a `_elegir_jefe` su índice en `jefes`,
##     que apunta al recurso de ese jefe;
##  b) para cada jefe, `preparar()` + game.tscn: empieza en su zona, con los corazones extra, objetos,
##     misiones y banderas que tendría jugando la historia, la vida llena, `modo_jefes` (el libro no
##     guarda: `EstadoJuego.guardar()` devuelve false y no escribe nada) y el combate empieza.

const MENU_PRINCIPAL := preload("res://scenes/ui/menu_principal.tscn")
const E := preload("res://autoload/estado_juego.gd")

## [recurso, zona, corazones extra, objetos que debe tener, objetos que no, ruta de la escena].
const CASOS := [
	["res://resources/jefes/medusa.tres", "res://scenes/levels/cueva_jefe.tscn", 0,
		[&"espada", &"libro", &"carta"], [&"cabeza_piedra", &"cuerno"], ^"Objetos/Eventos/EscenaMedusa"],
	["res://resources/jefes/minotauro.tres", "res://scenes/levels/laberinto.tscn", 1,
		[&"espada", &"libro", &"cabeza_piedra"], [&"cuerno", &"cuerno_minotauro"], ^"Objetos/Eventos/EscenaMinotauro"],
	["res://resources/jefes/cancerbero.tres", "res://scenes/levels/arena_cancerbero.tscn", 2,
		[&"espada", &"cabeza_piedra", &"cuerno", &"cuerno_minotauro"], [], ^"Objetos/Eventos/EscenaCancerbero"],
]


func ejecutar() -> void:
	await _caso_menu()
	for caso: Array in CASOS:
		await _caso_jefe(caso)


func _foco() -> Control:
	return get_viewport().gui_get_focus_owner()


# --- a) Menú ------------------------------------------------------------------------------------

func _caso_menu() -> void:
	var menu := MENU_PRINCIPAL.instantiate() as MenuPrincipal
	get_tree().root.add_child(menu)
	await ticks(3)
	var hijos := menu.botones.get_children()
	ok("a) «Jefes» va justo debajo de «Jugar»",
		hijos.find(menu.boton_jefes) == hijos.find(menu.boton_jugar) + 1)
	menu.boton_jugar.grab_focus()
	await ticks(1)
	await pulsar_tecla(KEY_DOWN)
	ok("a) abajo desde Jugar → Jefes", _foco() == menu.boton_jefes)
	await pulsar_tecla(KEY_ENTER)
	await ticks(2)
	ok("a) Enter abre la lista de jefes", menu.viendo_jefes and menu.pantalla_jefes.visible
		and not menu.panel.visible)
	ok("a) el foco empieza en Medusa", _foco() == menu.boton_medusa)
	var nombres: Array[String] = []
	for b: Button in menu.botones_jefes.get_children():
		nombres.append(b.get_meta(&"texto") as String)
	ok("a) lista Medusa, Minotauro, Cancerbero, Ares y Volver",
		nombres == ["Medusa", "Minotauro", "Cancerbero", "Ares (próximamente)", "Volver"], str(nombres))
	var ares := menu.botones_jefes.get_node(^"Ares") as Button
	ok("a) Ares desactivado y sin foco", ares.disabled and ares.focus_mode == Control.FOCUS_NONE)
	await pulsar_tecla(KEY_UP)
	ok("a) arriba desde Medusa da la vuelta a Volver", _foco() == menu.botones_jefes.get_node(^"VolverJefes"))
	await pulsar_tecla(KEY_DOWN)
	ok("a) abajo desde Volver da la vuelta a Medusa", _foco() == menu.boton_medusa)
	# Cada botón de jefe → su índice → su recurso.
	for i in CASOS.size():
		var b := menu.botones_jefes.get_child(i) as Button
		var indice := -1
		for c: Dictionary in b.pressed.get_connections():
			var cb := c["callable"] as Callable
			if cb.get_method() == &"_elegir_jefe":
				indice = cb.get_bound_arguments()[0] as int
		ok("a) %s → jefes[%d] = su recurso" % [b.name, i], indice == i
			and menu.jefes[i].resource_path == CASOS[i][0], "%d %s" % [indice, menu.jefes[indice].resource_path if indice >= 0 else ""])
	await pulsar_tecla(KEY_ESCAPE)
	await ticks(2)
	ok("a) Esc vuelve al menú con el foco en Jefes", not menu.viendo_jefes and menu.panel.visible
		and _foco() == menu.boton_jefes)
	menu.free()
	await ticks(2)


# --- b) Cada jefe -------------------------------------------------------------------------------

func _caso_jefe(caso: Array) -> void:
	var acceso := load(caso[0] as String) as AccesoJefe
	var nombre := (caso[0] as String).get_file().get_basename()
	acceso.preparar()
	ok("b) %s: modo_jefes y lugar en su zona" % nombre, EstadoJuego.modo_jefes
		and EstadoJuego.lugar_cargado != null and EstadoJuego.lugar_cargado.zona == caso[1])
	game = (load("res://game.tscn") as PackedScene).instantiate() as Game
	get_tree().root.add_child(game)
	j = game.get_node(^"Jugador") as Jugador
	await ticks(5)
	ok("b) %s: empieza en su zona" % nombre, game.ruta_zona == caso[1], game.ruta_zona)
	var extra := caso[2] as int
	ok("b) %s: %d corazones extra y vida llena" % [nombre, extra], EstadoJuego.corazones_extra == extra
		and j.vida.vida_max == 12 + 4 * extra and j.vida.vida == j.vida.vida_max,
		"%d/%d" % [j.vida.vida, j.vida.vida_max])
	for id: StringName in caso[3]:
		ok("b) %s: tiene %s" % [nombre, id], EstadoJuego.cantidad(id) == 1)
	for id: StringName in caso[4]:
		ok("b) %s: aún no tiene %s" % [nombre, id], EstadoJuego.cantidad(id) == 0)
	ok("b) %s: jefes derrotados = %d" % [nombre, extra], EstadoJuego.jefes_derrotados == extra)
	match nombre:
		"medusa":
			ok("b) medusa: misión de Medusa activa", EstadoJuego.mision_empezada(E.MISION_DERROTAR_MEDUSA)
				and not EstadoJuego.mision_completada(E.MISION_DERROTAR_MEDUSA) and not EstadoJuego.medusa_derrotada)
		"minotauro":
			ok("b) minotauro: Medusa vencida y misión del Minotauro activa", EstadoJuego.medusa_derrotada
				and EstadoJuego.mision_completada(E.MISION_DERROTAR_MEDUSA)
				and EstadoJuego.mision_completada(E.MISION_REGRESAR_CON_SABIOS)
				and EstadoJuego.mision_empezada(E.MISION_DERROTAR_MINOTAURO)
				and not EstadoJuego.minotauro_derrotado)
		"cancerbero":
			ok("b) cancerbero: Minotauro vencido, cofre del cuerno abierto y misión activa",
				EstadoJuego.minotauro_derrotado and EstadoJuego.inframundo_visto
				and EstadoJuego.cofre_abierto(&"laberinto/CofreCuerno")
				and EstadoJuego.mision_completada(E.MISION_DERROTAR_MINOTAURO)
				and EstadoJuego.mision_empezada(E.MISION_DERROTAR_CANCERBERO)
				and not EstadoJuego.cancerbero_derrotado)
	ok("b) %s: no se guarda" % nombre, not EstadoJuego.guardar(game.datos_guardado())
		and not FileAccess.file_exists(EstadoJuego.ruta_partida))
	# El combate empieza: en las salas de Medusa y Cancerbero hay que subir un poco (como en la
	# historia, la entrada queda bajo su disparador); en el laberinto empieza al llegar.
	var escena := game.zona_actual.get_node_or_null(caso[5] as NodePath)
	ok("b) %s: su escena sigue esperando el combate" % nombre, escena != null)
	if escena == null:
		await liberar_game()
		return
	if nombre != "minotauro":
		j.global_position += Vector2(0, -40)
	var empezo := await esperar_hasta(func() -> bool:
		if Dialogos.abierto:
			accion(&"interactuar", true)
			accion(&"interactuar", false)
		return not is_instance_valid(escena) or escena.get(&"fase") == 2, 4000) # Fase.COMBATE
	ok("b) %s: empieza el combate" % nombre, empezo and is_instance_valid(escena))
	await liberar_game()
	EstadoJuego.reiniciar()
