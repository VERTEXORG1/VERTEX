/* Lista blanca de Administración › Tablas: copia literal de TAB_SEC del boceto C3 (líneas 2111–2142).
   [tabla, qué guarda, edición, vacía permitida]. Solo estas tablas se pueden leer. */
import type { Edicion } from "./admin-tablas.types";

export type TablaDef = [tabla: string, queGuarda: string, edicion: Edicion, vacia: number];
export type SectorDef = [codigo: string, nombre: string, tablas: TablaDef[]];

export const TAB_SEC: SectorDef[] = [
  [
    "ele", "Eléctrico",
    [
      ["Motores","Placa de cada motor (bomba, agitador, tracción)","VAE",0],
      ["FuncionesMotor","BOMBA, AGITADOR, TRACCION_CORREA…","VAE",0],
      ["ModelosInversor","Marca y modelo (GA500, «Por confirmar»)","VAE",0],
      ["MapaRegistrosInversor","Registro Modbus por modelo y variable","H",0],
      ["CodigosFallaInversor","Fallas y alarmas por modelo","VAE",0],
      ["Inversores","Cada inversor (serie, dirección Modbus)","VAE",0],
      ["UmbralesInversor","Aviso, paro, histéresis por modelo o inversor","H",0],
      ["Sondas","Sondas DS18B20","VAE",0],
      ["TomaInversorHistorial","Qué inversor y motor hay en cada toma","H",0],
      ["AsignacionSondaCero","Sonda de cada motor","H",0],
      ["EquipoMotorHistorial","Motor de cada equipo por función","H",0],
    ],
  ],
  [
    "mec", "Mecánico y mantenimiento",
    [
      ["Equipos","CEROS y motores de tramo (perfil, postdata, revisar antes de usar)","VAE",0],
      ["TiposComponente","Partes (impeller, reductor, sonda…)","VAE",0],
      ["Componentes","Piezas serializadas","VAE",1],
      ["EquipoComponenteHistorial","Qué pieza tuvo cada equipo","H",1],
      ["EquipoRolHistorial","Principal / auxiliar / reserva","H",0],
      ["IntervencionesMantenimiento","Órdenes (cerrada = solo ver)","V",1],
      ["Personal","Técnicos por código","VAE",1],
      ["Repuestos","Catálogo de repuestos","VAE",0],
      ["PlanesMantenimiento","SAP 90 d / 2.160 h","H",0],
      ["CausasParo","19 causas, «activa»","VAE",0],
      ["Balizas","Balizas BLE (móviles y fija de banco)","VAE",1],
      ["AsignacionBalizaEquipo","Baliza de cada CERO","H",1],
    ],
  ],
  [
    "pro", "Producción",
    [
      ["ProduccionProductos","Productos (sin SP de guardado)","V",0],
      ["ProduccionFormatos","Formatos y área por pieza (sin SP de guardado)","V",0],
      ["CapacidadLineaFormato","Piezas/min por línea y formato","H",0],
      ["ProgramasMensuales","Programa del mes (se maneja en la pestaña Producción)","V",1],
      ["ProduccionLotes","Lotes (se manejan en la pestaña Producción)","V",1],
      ["ProduccionLoteCierre","Cierre del lote (se maneja en la pestaña Producción)","V",1],
      ["CalendarioLineas","Líneas activas / apagadas por periodo","H",0],
    ],
  ],
  [
    "ene", "Energía",
    [
      ["MedidoresEnergia","Contadores de línea y planta","VAE",1],
      ["LecturasMedidorEnergia","kWh del contador por periodo","H",1],
      ["TarifasEnergia","COP/kWh con vigencia","H",0],
      ["CostosUnitarios","Hora técnico, hora línea parada","H",2],
      ["PreciosProducto","COP/m² por producto × formato × calidad","H",1],
      ["PreciosRepuesto","COP por repuesto","H",2],
    ],
  ],
  [
    "pla", "Planta y ubicaciones",
    [
      ["Plantas","Cúcuta","VAE",0],
      ["Areas","8 áreas (solo Líneas con datos)","VAE",0],
      ["Lineas","L1–L6, lado","VAE",0],
      ["TramosLinea","Tramos de correa","VAE",1],
      ["CajasInversores","Cajas","VAE",0],
      ["Tomas","Tomas por caja","VAE",0],
      ["Lugares","Árbol de lugares y plano","VAE",0],
      ["UbicacionesActivo","Dónde estuvo cada activo","H",1],
    ],
  ],
  [
    "red", "Red y nodos",
    [
      ["Nodos","ESP32 (CAJA, PILOTO, RECEPTOR_BANCO)","VAE",0],
      ["Dispositivos","Identidad y clave del ESP32 (clave nunca visible)","VAE",0],
      ["AsignacionNodoCaja","Nodo de cada caja","H",0],
      ["PuntosAcceso","AP-1, AP-2","VAE",1],
    ],
  ],
  [
    "usr", "Usuarios y roles",
    [
      ["Usuarios","Usuarios de la consola (alta en Administración › Usuarios)","V",0],
      ["Roles","7 roles","VAE",0],
      ["Permisos","Permisos (VER_COSTOS…)","V",0],
    ],
  ],
  [
    "par", "Parámetros y catálogos",
    [
      ["CatalogosValores","Listas cortas","VAE",0],
      ["TiposEquipo","CERO, MOTOR_TRAMO_CORREA","VAE",0],
      ["PerfilesEquipo","CERO_SIMPLE, CERO_DOBLE, MOTOR_TRAMO","VAE",0],
      ["Variables","Catálogo de variables","VAE",0],
      ["ParametrosHistorial","Parámetros por ámbito con vigencia","H",0],
      ["ConfiguracionSistema","Valor vigente (espejo)","V",0],
      ["ConfiguracionVariables","Valor vigente por variable (espejo)","V",0],
      ["ConfiguracionCalculo","Valor vigente del cálculo (espejo)","V",0],
      ["GraficasGuardadas","Vistas guardadas de Gráficas (se crean allí)","V",1],
    ],
  ],
];
