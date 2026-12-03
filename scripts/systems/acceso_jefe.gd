class_name AccesoJefe
extends Resource
## Acceso directo a la pelea contra un jefe desde el menú principal («Jefes»): el progreso que
## tendría Leonidas al llegar a ese jefe jugando la historia (corazones extra, objetos como la
## cabeza de piedra o el cuerno, misiones y banderas) y dónde empieza (zona + entrada, que lleva
## a la escena del jefe).
##
## Los jefes van en orden: cada uno apunta al `anterior` y `preparar()` aplica antes todo lo de
## la cadena (Cancerbero → Minotauro → Medusa → inicio), así que cada recurso solo declara lo que
## cambia al vencer al jefe previo. Los valores de `progreso` son absolutos (p. ej.
## `corazones_extra` = 2), no se suman. Recursos en resources/jefes/.
##
## No conoce el menú ni Game: `preparar()` deja el estado en `EstadoJuego` (con `modo_jefes`, que
## no deja guardar: la partida de la historia no se toca) y `EstadoJuego.lugar_cargado`, que Game
## consume al cargarse (como al pulsar Continuar).

## Jefe anterior de la historia (vacío = este es el primero o la base).
@export var anterior: AccesoJefe
## Zona donde empieza la pelea (vacía = recurso base, solo progreso).
@export_file("*.tscn") var zona := ""
## Entrada de la zona (debe llevar a la escena del jefe).
@export var entrada := ""
## id del objeto → cantidad (constantes `EstadoJuego.OBJ_*`).
@export var objetos: Dictionary[StringName, int] = {}
## Banderas de `EstadoJuego.PROGRESO` → valor.
@export var progreso: Dictionary[StringName, Variant] = {}
@export var misiones_completadas: Array[StringName] = []
@export var misiones_activas: Array[StringName] = []
## Claves de cofre (`Cofre.clave()`) ya abiertos, p. ej. el del cuerno.
@export var cofres_abiertos: Array[StringName] = []


## Partida nueva con el progreso de toda la cadena y `lugar_cargado` en la zona del jefe.
func preparar() -> void:
	EstadoJuego.reiniciar()
	_aplicar()
	EstadoJuego.modo_jefes = true
	var lugar := DatosLugar.new()
	lugar.zona = zona
	lugar.entrada = entrada
	EstadoJuego.lugar_cargado = lugar # sin vida: Game la llena con los corazones extra


func _aplicar() -> void:
	if anterior:
		anterior._aplicar()
	for id: StringName in objetos:
		EstadoJuego.agregar_objeto(id, objetos[id] - EstadoJuego.cantidad(id))
	for clave: StringName in progreso:
		if not EstadoJuego.PROGRESO.has(clave):
			push_error("AccesoJefe: «%s» no es una bandera de EstadoJuego.PROGRESO" % clave)
			continue
		EstadoJuego.set(clave, progreso[clave])
	for id in misiones_completadas:
		EstadoJuego.completar_mision(id)
	for id in misiones_activas:
		EstadoJuego.empezar_mision(id)
	for clave in cofres_abiertos:
		EstadoJuego.marcar_cofre_abierto(clave)
