extends SceneTree
## CLI (con las escenas cerradas en el editor):
##   godot --headless --path . --script res://tools/zonas/cancerbero/montar_cancerbero.gd
## Monta UNA VEZ las dos zonas del nivel 4 (Inframundo, arte de la artista del 2026-12-03):
##   scenes/levels/pasillo_cancerbero.tscn  («Pasillo del Inframundo»: se llega cayendo desde la
##                                           salida de abajo del laberinto; puerta a la derecha)
##   scenes/levels/arena_cancerbero.tscn    («Arena de Cancerbero»: se entra por la puerta del
##                                           cráneo, abajo; Cancerbero guarda las puertas de arriba)
## Como la isla y el laberinto: quedan con `editada_a_mano`, se retocan en el editor y ningún
## generador las sobrescribe; para volver a montarlas hay que quitar antes ese metadato.
##
## Los fondos son pixel art de 300×300 (assets/backgrounds/nivel4/) a ESCALA 2 (decidido con
## Esteban: a ×1 la arena era demasiado pequeña para el combate), con el filtro del proyecto
## (Nearest). No son zonas `pintada`. Las paredes son rectángulos medidos a mano sobre el PNG
## (px del PNG × 2): el suelo de la arena va de x 20 a 280 y de y 90 a 212; el del pasillo, de
## y 140 a 163. Si la artista cambia los fondos, volver a medir.

const Constructor := preload("res://tools/zonas/constructor_zona.gd")
const ZonaPintada := preload("res://tools/zonas/zona_pintada.gd")

const ESCALA := 2.0
const TAM := Vector2(600, 600)
const MUSICA_ARENA := "res://assets/audio/music/bossfight.mp3"
const CANCERBERO := "res://scenes/enemies/cancerbero.tscn"
const ESCENA := "res://scenes/cinematics/escena_cancerbero.tscn"
const LLEGADA := "res://scenes/cinematics/escena_llegada_inframundo.tscn"
const REJA := "res://scenes/entorno/reja.tscn"

# --- Pasillo ---------------------------------------------------------------------------------
const PASILLO := "res://scenes/levels/pasillo_cancerbero.tscn"
const FONDO_PASILLO := "res://assets/backgrounds/nivel4/pasillo_cancerbero.png"
const MUROS_PASILLO := {
	"Norte": Rect2(0, 0, 600, 280),
	"Sur": Rect2(0, 332, 600, 268),
	"Oeste": Rect2(0, 0, 16, 600),
	"Este": Rect2(560, 0, 40, 600),
	# Pies de los pebeteros de abajo (asoman al suelo).
	"Pebetero1": Rect2(24, 320, 20, 12),
	"Pebetero2": Rect2(164, 320, 20, 12),
	"Pebetero3": Rect2(336, 320, 20, 12),
	"Pebetero4": Rect2(490, 320, 20, 12),
}
const DESDE_LABERINTO := Vector2(48, 304)
const DESDE_ARENA := Vector2(500, 304)
## La puerta iluminada de la derecha (PNG x 263–283).
const SALIDA_ARENA := Rect2(536, 280, 24, 46)
const LIMITES_PASILLO := Rect2i(0, 169, 600, 270) # el pasillo, centrado en vertical

# --- Arena -----------------------------------------------------------------------------------
const ARENA := "res://scenes/levels/arena_cancerbero.tscn"
const FONDO_ARENA := "res://assets/backgrounds/nivel4/arena_cancerbero.png"
const MUROS_ARENA := {
	"Norte": Rect2(0, 0, 600, 180),
	"Oeste": Rect2(0, 0, 40, 600),
	"Este": Rect2(560, 0, 40, 600),
	# Muro de abajo, con el hueco de la puerta del cráneo (PNG x 141–159).
	"SurOeste": Rect2(0, 424, 282, 176),
	"SurEste": Rect2(318, 424, 282, 176),
	"FondoPuerta": Rect2(282, 500, 36, 100),
	# Altares de los lados y pies de los pebeteros de abajo.
	"AltarOeste": Rect2(36, 284, 46, 28),
	"AltarEste": Rect2(518, 284, 46, 28),
	"PebeteroOeste": Rect2(48, 392, 36, 32),
	"PebeteroEste": Rect2(516, 392, 36, 32),
}
const DESDE_PASILLO := Vector2(300, 462)
const SALIDA_PASILLO := Rect2(282, 489, 36, 10)
## Cancerbero, delante de las puertas grandes; la escena, en el centro de la arena.
const CANCERBERO_POS := Vector2(300, 240)
const ESCENA_POS := Vector2(300, 300)
## Reja de la puerta de abajo (base de los barrotes, en la boca del hueco).
const REJA_POS := Vector2(300, 432)
const ANCHO_REJA := 40.0
## Suelo de la arena (para las franjas y explosiones de Cancerbero), un poco hacia dentro.
const AREA_COMBATE := Rect2(44, 184, 512, 236)
const LIMITES_ARENA := Rect2i(0, 60, 600, 460)


## Un fotograma después: ver montar_isla.gd (autoload y scripts de las escenas).
func _initialize() -> void:
	_montar.call_deferred()


func _montar() -> void:
	var err := _montar_pasillo()
	if err == OK:
		err = _montar_arena()
	quit(err)


func _montar_pasillo() -> Error:
	var z := _zona("PasilloCancerbero", "Pasillo del Inframundo", FONDO_PASILLO, MUROS_PASILLO, LIMITES_PASILLO)
	z.entrada("desde_laberinto", DESDE_LABERINTO)
	z.entrada("desde_arena", DESDE_ARENA)
	z.salida("SalidaArena", SALIDA_ARENA.get_center(), SALIDA_ARENA.size, "arena_cancerbero", "desde_pasillo")
	var llegada := z.instancia("Eventos", LLEGADA, DESDE_LABERINTO)
	llegada.name = "LlegadaInframundo"
	var err := z.guardar(PASILLO)
	print("Pasillo montado: ", error_string(err))
	return err


func _montar_arena() -> Error:
	var z := _zona("ArenaCancerbero", "Arena de Cancerbero", FONDO_ARENA, MUROS_ARENA, LIMITES_ARENA)
	z.musica = MUSICA_ARENA
	z.entrada("desde_pasillo", DESDE_PASILLO)
	z.salida("SalidaPasillo", SALIDA_PASILLO.get_center(), SALIDA_PASILLO.size, "pasillo_cancerbero", "desde_arena")

	var cancerbero := z.instancia("Jefe", CANCERBERO, CANCERBERO_POS)
	cancerbero.name = "Cancerbero"
	cancerbero.set("area_combate", AREA_COMBATE)
	var reja := z.instancia("Rejas", REJA, REJA_POS)
	reja.name = "RejaSur"
	reja.set("ancho", ANCHO_REJA)
	var escena := z.instancia("Eventos", ESCENA, ESCENA_POS)
	escena.name = "EscenaCancerbero"
	escena.set("cancerbero", cancerbero)
	escena.set("cierre", reja)

	var err := z.guardar(ARENA)
	print("Arena montada: ", error_string(err))
	return err


## Zona con el fondo a ×2, negro detrás, paredes y límites de cámara.
func _zona(nodo: String, nombre: String, fondo: String, muros: Dictionary, limites: Rect2i) -> Constructor:
	var z := Constructor.new(nodo, nombre, ceili(TAM.x / 16.0), ceili(TAM.y / 16.0), 41)
	z.transiciones = false
	z.raiz.set("limites_camara", limites)
	z.raiz.set_meta(&"editada_a_mano", true)
	z.suelo_prov.free()
	ZonaPintada.poner_mapa(z.raiz, [fondo], ESCALA, false)
	# Negro detrás del dibujo (fuera de los muros el PNG es transparente).
	var negro := Polygon2D.new()
	negro.name = "FondoNegro"
	negro.color = Color.BLACK
	negro.polygon = PackedVector2Array([Vector2(-200, -200), Vector2(TAM.x + 200, -200),
			TAM + Vector2(200, 200), Vector2(-200, TAM.y + 200)])
	var mapa := z.raiz.get_node(^"Mapa")
	mapa.add_child(negro)
	mapa.move_child(negro, 0)
	negro.owner = z.raiz
	for nombre_muro: String in muros:
		z.limite(nombre_muro, muros[nombre_muro])
	return z
