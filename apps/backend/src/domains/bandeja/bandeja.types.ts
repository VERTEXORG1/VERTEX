/** Contrato de la pestaña Bandeja: copia literal de apps/frontend/src/contracts/bandeja.ts (no se cambia aquí). */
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
  /** Eventos.origen_frecuencia (p. ej. DESCONOCIDO) */
  origen: string | null;
  /** Eventos.motivo_valor_id → texto, o null */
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
  /** Prefijo + clave: «CE:<cambio_num>», «EV:<evento_id>», «AV:<cambio_num> (CambiosEstado tipo LECT_SIN_IDENT)», «PA:<paro_id>»; la clave es un entero */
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
  /** Inversores.inversor_num del caso; null si el caso no es de un inversor */
  inversor_num: number | null;
  /** Posición del inversor en la caja (el «punto» del boceto) */
  posicion_en_caja: number | null;
  /** Punto de la caja del caso (= posicion_en_caja); null si no es de un inversor */
  punto: number | null;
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
  /** El caso esta en revision (bandeja.CasosGestion.estado REVISION) y no cerrado */
  enRevision: boolean;
  /** Quien y cuando lo cerro/anoto; null si nadie lo ha tocado */
  cierre: CierreCaso | null;
  /** true si el caso no tenía equipo y un usuario le asignó el CERO */
  ceroAsignado: boolean;
  /** Solo SOBRECARGA agrupada: ultima lectura (UTC ISO); la pantalla la devuelve como `hasta` */
  ultimaLectura: string | null;
}

export interface CierreCaso {
  usuario: string | null;
  en: string | null;
  nota: string | null;
  descartado: boolean;
  /** Lo cerro la carga de datos (sin gestion desde la Bandeja) */
  automatico: boolean;
}

export type AccionGestion = 'ANOTAR' | 'DESCARTAR' | 'REVISION' | 'ASIGNAR';

export interface EntradaGestion {
  accion?: unknown;
  causaId?: unknown;
  nota?: unknown;
  ceroDestino?: unknown;
  hasta?: unknown;
}

export interface RespuestaGestion {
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
  /** false: el usuario no tiene VER_COSTOS y todo valor en COP (costo.precioM2 y costo.total) va en null */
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
