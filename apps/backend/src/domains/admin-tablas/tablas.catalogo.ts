/* Lista blanca de Administración › Tablas: las 66 tablas del esquema v2 (docs/fases/F07_implementacion/ESQUEMA_67_TABLAS.md).
   Se conservan los 8 sectores del boceto C3; las tablas nuevas (lecturas, eventos, retención) se reparten entre ellos.
   [tabla, qué guarda, edición, vacía permitida]. Solo estas tablas se pueden leer (esquema real: ver tablas.nombres.ts). */
import type { Edicion } from "./admin-tablas.types";

export type TablaDef = [tabla: string, queGuarda: string, edicion: Edicion, vacia: number];
export type SectorDef = [codigo: string, nombre: string, tablas: TablaDef[]];

export const TAB_SEC: SectorDef[] = [
  [
    "ele", "Eléctrico",
    [
      ["Motores","Placa de cada motor (bomba, agitador, tracción)","VAE",0],
      ["FuncionesMotor","BOMBA, AGITADOR, TRACCION_CORREA… por tipo de equipo","VAE",0],
      ["ModelosInversor","Marca y modelo (GA500, «Por confirmar»)","VAE",0],
      ["MapaRegistrosInversor","Registro Modbus por modelo y variable","H",0],
      ["CodigosFalla","Fallas y alarmas por modelo de inversor","VAE",0],
      ["Inversores","Cada inversor = una toma de la caja (serie, dirección Modbus)","VAE",0],
      ["Umbrales","Aviso, paro, histéresis por modelo o inversor","H",0],
      ["Sondas","Sondas DS18B20 (huella de 64 bits)","VAE",0],
      ["LecturasInversor5min","Lecturas del inversor cada 5 min (solo ver)","V",1],
    ],
  ],
  [
    "mec", "Mecánico y mantenimiento",
    [
      ["Equipos","CEROS y motores de tramo (tipo, postdata, revisar antes de usar)","VAE",0],
      ["Componentes","Piezas serializadas (su tipo es un repuesto)","VAE",1],
      ["AsignacionesEquipo","Sonda, motor, pieza, baliza y rol de cada equipo (historial)","H",0],
      ["Intervenciones","Órdenes (cerrada = solo ver)","V",1],
      ["IntervencionPersonal","Técnicos de cada orden","V",1],
      ["IntervencionRepuestos","Repuestos de cada orden","V",1],
      ["CargasOrdenesMant","Cargas del Excel de SAP","V",1],
      ["Repuestos","Catálogo de repuestos (absorbe los tipos de componente)","VAE",0],
      ["PlanesMantenimiento","SAP 90 d / 2.160 h / por condición","VAE",0],
      ["CausasParo","Causas de paro, «activa»","VAE",0],
      ["Paros","Paros de línea y su causa","V",1],
      ["Balizas","Balizas BLE (móviles y fija de banco)","VAE",1],
      ["SesionesMarcha","Sesiones de marcha de cada equipo","V",1],
      ["Eventos","Eventos del inversor y posturas","V",1],
      ["CambiosEstado","Cambios de estado (Bandeja)","V",1],
      ["BloquesEstado","Bloques de estado de 5 min","V",1],
      ["CiclosMotor","Ciclos de horas de cada motor","V",1],
    ],
  ],
  [
    "pro", "Producción",
    [
      ["ProduccionProductos","Productos","VAE",0],
      ["ProduccionFormatos","Formatos y área por pieza","VAE",0],
      ["CapacidadFormato","Piezas/min por sistema y formato","H",0],
      ["ProgramasMensuales","Programa del mes (se maneja en la pestaña Producción)","V",1],
      ["ProduccionLotes","Lotes (se manejan en la pestaña Producción)","V",1],
      ["CorridasLote","Corridas de cada lote (m² primera, segunda, tercera, rotura)","V",1],
      ["ProduccionLoteCierre","Cierre del lote (se maneja en la pestaña Producción)","V",1],
      ["ProduccionLoteEquipo","Equipos de cada lote","V",1],
      ["HistorialPlanes","Historial inmutable de lotes, programas y órdenes","V",1],
      ["CalendarioSistemas","Sistemas activos / apagados por periodo","H",0],
    ],
  ],
  [
    "ene", "Energía",
    [
      ["LecturasMedidorEnergia","kWh del contador por periodo (el medidor es la clave de la lectura)","H",1],
      ["CostosUnitarios","COP/kWh con vigencia (tarifa) y costos: hora técnico, hora línea parada","H",2],
      ["PreciosProducto","COP/m² por producto × formato × calidad","H",1],
      ["PreciosRepuesto","COP por repuesto","H",2],
      ["ResumenDiarioEquipo","Resumen diario por equipo (solo ver)","V",1],
      ["ResumenDiarioCaja","Resumen diario por caja (solo ver)","V",1],
    ],
  ],
  [
    "pla", "Planta y ubicaciones",
    [
      ["Plantas","Cúcuta","VAE",0],
      ["Secciones","Secciones de la planta","VAE",0],
      ["Sistemas","Líneas L1–L6 y demás sistemas, lado","VAE",0],
      ["Tramos","Tramos de correa, bandas, ductos…","VAE",1],
      ["Cajas","Cajas con su ESP32 (MAC, firmware, intervalo)","VAE",0],
      ["Ubicaciones","Árbol de ubicaciones y plano","VAE",0],
      ["MovimientosEquipo","Dónde estuvo cada equipo (inversor o ubicación)","H",1],
    ],
  ],
  [
    "red", "Red y nodos",
    [
      ["PuntosAcceso","AP-1, AP-2","VAE",1],
      ["Paquetes","Paquetes recibidos de cada caja","V",1],
      ["LecturasNodo5min","Estado del ESP32 cada 5 min","V",1],
      ["EventosRed","Eventos de energía, tensión y Wi-Fi","V",1],
    ],
  ],
  [
    "usr", "Usuarios y roles",
    [
      ["Usuarios","Usuarios de la consola y técnicos (solo editar; alta de usuarios en Administración › Usuarios)","VAE",0],
      ["Roles","7 roles","VAE",0],
      ["UsuarioRoles","Roles de cada usuario","V",0],
      ["Permisos","Permisos por rol o usuario (VER_COSTOS…)","V",0],
      ["Auditoria","Registro de auditoría","V",0],
    ],
  ],
  [
    "par", "Parámetros y catálogos",
    [
      ["Catalogos","Listas cortas","VAE",0],
      ["TiposEquipo","Tipos y perfiles: CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO…","VAE",0],
      ["Variables","Catálogo de variables","VAE",0],
      ["Parametros","Parámetros por ámbito con vigencia","H",0],
      ["ArchivosDetalle","Archivos de detalle del mes cerrado","V",1],
      ["TareasProgramadas","Tareas programadas","V",1],
      ["GraficasGuardadas","Vistas guardadas de Gráficas (se crean allí)","V",1],
    ],
  ],
];
