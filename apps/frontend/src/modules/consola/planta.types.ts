export type EstadoCaja = 'ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA';

export interface NodoCaja {
  mac: string;
  /** v2: el nodo es el ESP32 de la caja y el backend ya no lo nombra (llega null) */
  nombre: string | null;
  desde: string;
  firmware_version: string | null;
  intervalo_envio_min: number;
}

export interface Punto {
  punto: number;
  /** v2: id numérico del inversor del punto */
  inversor_num?: number | null;
  conectada: boolean;
  inversor: { serie: string; modelo: string; perfil: string | null; desde: string } | null;
  cero: string | null;
  sonda: { rom: string; alias: string | null } | null;
  /** Solo en la demo (plantaDemo.ts): la sonda envía datos de forma irregular. La API nunca lo llena. */
  sonda_irregular?: boolean;
}

export interface Caja {
  linea: number;
  posicion: number;
  caja: string;
  estado: EstadoCaja;
  activa: boolean;
  caja_num?: number;
  observaciones: string | null;
  nodo: NodoCaja | null;
  puntos_activos: number;
  puntos: Punto[];
}

export interface LineaPlanta {
  linea: number;
  cajas: Caja[];
}

/** Una fila del historial de una sonda (GET /api/admin/sondas/:rom/historial) */
export interface AsignacionSonda {
  rom: string;
  cero: string;
  desde: string;
  hasta: string | null;
  motivo: string | null;
  usuario: string | null;
  /** v2: código de la función del motor */
  funcion?: string | null;
}

export interface DetalleCaja {
  caja: {
    linea: number;
    posicion: number;
    caja: string;
    estado: EstadoCaja;
    activa: boolean;
    caja_num?: number;
    observaciones: string | null;
    /** v2: llegan null (la caja v2 no los guarda) */
    creada_en: string | null;
    activada_en: string | null;
    actualizada_en: string | null;
  };
  nodo: {
    mac: string;
    nombre: string | null;
    fecha_instalacion: string | null;
    intervalo_envio_min: number;
    firmware_version: string | null;
    desde: string;
  } | null;
  puntos: Punto[];
  historial: { mac: string; caja: string; desde: string; hasta: string | null; motivo: string; usuario: string }[];
}
