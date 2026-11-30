export type EstadoCaja = 'ACTIVA_CON_NODO' | 'ACTIVA_SIN_NODO' | 'APAGADA';

export interface NodoCaja {
  mac: string;
  nombre: string;
  desde: string;
  firmware_version: string | null;
  intervalo_envio_min: number;
}

export interface Toma {
  toma: number;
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
  ubicacion: string | null;
  observaciones: string | null;
  nodo: NodoCaja | null;
  tomas_activas: number;
  tomas: Toma[];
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
}

export interface DetalleCaja {
  caja: {
    linea: number;
    posicion: number;
    caja: string;
    estado: EstadoCaja;
    activa: boolean;
    ubicacion: string | null;
    observaciones: string | null;
    creada_en: string | null;
    activada_en: string | null;
    actualizada_en: string | null;
  };
  nodo: {
    mac: string;
    nombre: string;
    fecha_instalacion: string | null;
    intervalo_envio_min: number;
    firmware_version: string | null;
    dispositivo: string | null;
    desde: string;
  } | null;
  tomas: Toma[];
  historial: { mac: string; nombre: string; desde: string; hasta: string | null; motivo: string; usuario: string }[];
}
