# BOCETO C3 · la referencia visual de VERTEX

**Para cualquier persona o IA que llegue aquí:** esta carpeta tiene el boceto aprobado de la interfaz C3 de VERTEX.
Manda sobre cualquier otra idea de diseño: la app real (`apps/frontend/src/modules/c3/`) debe verse y comportarse
como este boceto, pestaña por pestaña, con datos reales de la base en lugar de los de ejemplo.

## Qué hay
| Archivo | Qué es |
|---|---|
| `boceto_C3_aprobado.html` | Boceto completo, un solo HTML autónomo (sin dependencias). Ábrelo con doble clic en Chrome. Aprobado por el usuario el 08/12/2026. |
| `CAMBIOS_boceto_C3_04dic_noche.md` | Cambios de la primera versión aprobada (04/12). |
| `CAMBIOS_boceto_C3_08dic_arbol.md` | Cambios del 08/12: árbol único, selección global (línea · CERO · tramo · período), cabecera, teclado. |

Copia de trabajo original: `docs/fases/F07_implementacion/boceto_C3/boceto_C3_trabajo.html` (mismo contenido).

## Mapa del boceto (líneas de `boceto_C3_aprobado.html`)
| Pestaña | Función principal | Líneas | Estado en la app real (12/12/2026) |
|---|---|---|---|
| Planta | `vistaPlanta` | 1215– | Portada con datos (10/12) |
| Equipos | `vistaEquipos` | 1382– | Portada con ficha real (10/12) |
| Bandeja | `vistaBandeja` | 1502– | Portada (11/12) |
| Mantenimiento | `vistaMant` | 1617– | Portada (11/12) |
| Producción | `vistaProd` | 1710– | Portada (12/12) |
| Energía y costos | `vistaEnergia` | 1860– | Portada (12/12) |
| Red y nodos | `vistaRed` | 1996– | Portada (12/12); falta panel «Atención» e «Informe para TI» |
| Administración | `vistaAdmin` | 2055– | Tanda 1 hecha; Roles y Tablas pendientes |
| Dashboard | `vistaDash` | 2873– | Portado (09/12) |
| Gráficas | `vistaGraf` | 3117– | Pendiente |

## Reglas para terminar los ajustes finos
1. **Porte literal:** mismos textos, colores, tamaños y geometría SVG del boceto; solo cambian los datos.
2. **Datos solo de la base** (`VERTEX_PRUEBA`, julio 2026 minado). Lo que la base no tiene se muestra «—»; nunca se
   inventan valores ni se dejan los de ejemplo del boceto.
3. **Contexto común en todas las pestañas:** la selección global (línea, CERO, tramo y período) de
   `apps/frontend/src/modules/c3/seleccion.tsx`. Línea elegida → resaltada en cian y las demás al 30 %; CERO elegido → aro
   cian; clic en un CERO lo elige en el árbol. Sin período, cada pestaña abre el último mes con datos.
4. **Animaciones** (cintas, ventiladores, pulsos) solo cuando la base dice que algo está en marcha en el período.
5. **Botones que escriben** sin ruta en el backend: visibles y deshabilitados con `title="Pendiente: sin ruta en el backend"`.
6. Una pestaña a la vez; el usuario la revisa en `http://localhost:5173` (backend `npm run dev` en `apps/backend`, puerto 3000).

## Ajustes finos conocidos (pendientes)
- Producción: cierre de lote con calidad «tercera» (la ruta actual no la admite); variables del programa al lanzar;
  altura de fila automática (`ajustarRH` del boceto).
- Energía y costos: panel «Agregar equipos» por tipo (`enPanel`) y correa de tramos (sin datos todavía); permiso
  VER_COSTOS (hoy todos los usuarios con sesión ven pesos).
- Todas: detalles menores de tamaño y alineación que el usuario anote al revisarlas.

Normas del proyecto: `06_PROYECTO/CLAUDE.md` y `docs/fases/F07_implementacion/ESTADO.md`.
