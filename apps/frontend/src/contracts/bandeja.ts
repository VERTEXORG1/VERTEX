/**
 * Contrato de la pestaña Bandeja (fijado por el orquestador, 11/12/2026). El backend lo copia tal cual.
 * GET /api/bandeja?linea=<n>&desde=<ISO>&hasta=<ISO>   (sin desde/hasta = últimos 15 min, como /api/periodo/momento)
 * GET /api/bandeja/caso/:id/serie                        (gráfica del caso)
 * Solo lectura. Horas en UTC (ISO); el frontend las muestra en hora de Colombia. Lo que la base no tiene va en null → «—».
 */

/** Origen en la base de cada caso */
export type OrigenCaso = 'CAMBIO_ESTADO' | 'EVENTO_INVERSOR' | 'AVISO_SIN_IDENTIFICAR' | 'PARO';

/** Tipo visual del boceto (ícono y color): adv ▲ ámbar · paro ■ rojo · red/tension ◆ violeta · huerf ? ámbar · rev ✓ / frec ≈ cian */
export type TipoCaso = 'adv' | 'paro' | 'red' | 'huerf' | 'corte' | 'tension' | 'rev' | 'frec';

/** Filtro del boceto: advertencias o paros */
export type GrupoCaso = 'adv' | 'paro';

/** Gráfica del caso, según el boceto (grafCaso) */
export type GraficaCaso = 'arranque' | 'corriente' | 'temp' | 'nodo' | 'huerf' | 'corte' | 'tension' | 'frec' | 'componente';

export interface CausaParo {
  id: number;
  codigo: string;
  nombre: string;
  /** null = en todos los casos; 'FRECUENCIA' = solo en cambios de frecuencia (V096) */
  ambito?: string | null;
}

export interface CambioFrecuencia {
  antesHz: number;
  despuesHz: number;
  /** EventosInversor.origen_frecuencia (p. ej. DESCONOCIDO) */
  origen: string | null;
  /** EventosInversor.motivo_valor_id → texto, o null */
  motivo: string | null;
  caudalLh: number | null;
}

export interface LoteCaso {
  codigo: string;
  producto: string | null;
  formato: string | null;
}

/** «De la señal al costo»: m² perdidos × precio vigente. null = sin dato en la base */
export interface CostoCaso {
  m2Perdidos: number | null;
  precioM2: number | null;
  total: number | null;
}

export interface CasoBandeja {
  /** Prefijo + entero (v2): «CE:<cambio_num>», «EV:<evento_id>», «AV:<cambio_num> (LECT_SIN_IDENT)», «PA:<paro_id>». Un uuid responde 400 */
  id: string;
  origen: OrigenCaso;
  tipo: TipoCaso;
  grupo: GrupoCaso;
  grafica: GraficaCaso;
  /** Inicio del caso (UTC ISO) */
  instante: string;
  fin: string | null;
  /** Título de la fila (boceto: tit) */
  titulo: string;
  /** Línea secundaria (boceto: sub) */
  detalle: string;
  /** Cabecera corta del caso (boceto: cab) */
  cabecera: string;
  linea: number | null;
  /** Código de caja, p. ej. «L2-C04» */
  caja: string | null;
  /** Código del CERO; null si no hay equipo asignado (sesión huérfana) */
  cero: string | null;
  /** Posición del inversor en la caja (antes «toma», hoy «punto») */
  posicion_en_caja: number | null;
  /** Punto de la caja del caso (= posicion_en_caja); null si no es de un inversor */
  punto: number | null;
  /** Inversores.inversor_num (v2, nuevo) */
  inversor_num: number | null;
  /** Rol del CERO en ese momento (BOMBA, AGITADOR…) o null */
  rol: string | null;
  /** Resuelto/cerrado → subpestaña Historial; si no → Pendientes */
  resuelto: boolean;
  prioridad: string | null;
  minutosParo: number | null;
  causaSugeridaId: number | null;
  causaId: number | null;
  refuerzos: number | null;
  frecuencia: CambioFrecuencia | null;
  lote: LoteCaso | null;
  costo: CostoCaso;
  /** Con revisión creada (aún no cerrado). Puede faltar si el servidor no está actualizado */
  enRevision?: boolean;
  /** Quién y cuándo lo cerró; null si sigue abierto */
  cierre?: CierreCaso | null;
  /** true si el caso no tenía equipo y un usuario le asignó el CERO */
  ceroAsignado?: boolean;
  /** Última lectura del caso (UTC ISO); se envía como `hasta` al gestionar */
  ultimaLectura?: string | null;
}

export interface CierreCaso {
  usuario: string | null;
  en: string | null;
  nota: string | null;
  descartado: boolean;
  /** Cerrado por la carga automática */
  automatico: boolean;
}

/** POST /api/bandeja/caso/:id/gestionar */
export type AccionCaso = 'ANOTAR' | 'DESCARTAR' | 'REVISION' | 'ASIGNAR';

export interface GestionarCaso {
  accion: AccionCaso;
  causaId?: number;
  nota?: string;
  ceroDestino?: string;
  hasta?: string;
}

export interface RespuestaGestionar {
  id: string;
  estado: string;
  causaId: number | null;
  nota: string | null;
}

export interface FilaPareto {
  causa: string;
  minutos: number;
}

export interface RespuestaBandeja {
  periodo: { desde: string | null; hasta: string | null };
  causas: CausaParo[];
  casos: CasoBandeja[];
  /** Minutos de paro por causa en el período (de Paros); vacío si no hay paros minados */
  pareto: FilaPareto[];
  /** Sin permiso de pesos los campos en COP de los casos llegan en null: la vista muestra 🔒 */
  verCostos: boolean;
}

export interface PuntoSerie {
  t: string;
  v: number | null;
}

export interface SerieCaso {
  casoId: string;
  grafica: GraficaCaso;
  /** Título de la gráfica como en el boceto, p. ej. «FRECUENCIA DE SALIDA · <cero> · <caja>» */
  titulo: string;
  unidad: string;
  umbral: { valor: number; texto: string } | null;
  /** Ya en unidades físicas (Hz, A, °C, kW, paquetes por ventana) */
  puntos: PuntoSerie[];
  /** Marca del instante del caso */
  marca: { t: string; texto: string } | null;
}
