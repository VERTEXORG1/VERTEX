/** GET /api/equipos/:cero/ficha?desde&hasta: ficha de un CERO (motores, sondas, punto, lugar, señales y mantenimiento) */
export interface FichaMotor {
  funcion: string;
  motorId: number;
  serie: string | null;
  modelo: string | null;
  marca: string | null;
  placa: string | null;
  placaVerificada: boolean | null;
  desde: string | null;
  sonda: { codigo: string; desde: string | null } | null;
  punto: { cajaCodigo: string; punto: number | string; inversorNum: number | null; inversor: { modelo: string | null; serie: string | null } | null; desde: string | null } | null;
}

export interface FichaEquipo {
  cero: { equipoNum: number; codigo: string; tienePostdata: boolean | null; rol: string | null };
  motores: FichaMotor[];
  baliza: { mac: string; codigo: string | null; desde: string | null; pila: number | null; ultimaVez: string | null } | null;
  lugar: {
    vigente: { lugar: string | null; sistema: string | null; cajaCodigo: string | null; desde: string | null } | null;
    historial: { lugar: string | null; desde: string | null; hasta: string | null }[];
  };
  /** Sondas que ha tenido el CERO hasta el fin del período: por motor, la más reciente primero (opcional: respuestas viejas no la traen) */
  sondaHistorial?: { motor: string | null; numero: string; desde: string | null; hasta: string | null }[];
  puntoHistorial: { cajaCodigo: string; punto: number | string; inversorNum: number | null; desde: string | null; hasta: string | null }[];
  senales: {
    frecuenciaHz: number | null;
    corrienteA: number | null;
    potenciaKw: number | null;
    temperaturaC: number | null;
    busDcV: number | null;
    energiaKwh: number | null;
    horasMarcha: number | null;
    ultimaLectura: string | null;
  };
  /** Última lectura de cada motor en el período (opcional) */
  ultimas?: { motor: string; inversorNum: number; instante: string | null; enMarcha: boolean; frecuenciaHz: number | null; corrienteA: number | null; potenciaKw: number | null; temperaturaC: number | null }[];
  /** Serie por motor (opcional: respuestas viejas no la traen); mismo nombre y orden que `ultimas` */
  seriesMotor?: { motor: string; puntos: { t: string; frecuenciaHz: number | null; corrienteA: number | null; potenciaKw: number | null; temperaturaC: number | null; segMarcha: number | null }[] }[];
  serie: { t: string; frecuenciaHz: number | null; corrienteA: number | null; potenciaKw: number | null; temperaturaC: number | null; segMarcha: number | null }[];
  mantenimiento: {
    plan: { horasPlan: number | null; diasPlan: number | null } | null;
    ultimaOrden: { codigo: string; fecha: string | null; tipo: string | null } | null;
    /** Horas del ciclo al corte del período (no a hoy) */
    horasDesdeMant: number | null;
    /** Días del ciclo al corte del período; si falta, se cuentan desde la última orden hasta hoy */
    diasCiclo?: number | null;
  };
  /** Último instante (ISO) ≤ fin del período con algún motor en marcha, sin límite inferior; null si nunca */
  ultimaMarcha?: string | null;
  componentes: { tipo: string; serie: string | null; desde: string | null; horas: number | null }[];
}
