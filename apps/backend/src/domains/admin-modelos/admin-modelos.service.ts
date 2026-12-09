import * as repo from './admin-modelos.repository';

export interface RegistroModelo {
  mapaId: number;
  variableCodigo: string;
  variableNombre: string;
  unidad: string | null;
  registro: string;
  registroAlto: string | null;
  tipoDato: string;
  escala: number;
  columnaLectura: string | null;
  confirmado: boolean;
  vigenteDesde: string | null;
}

export interface ModeloInversor {
  modeloInversorId: number;
  marca: string;
  modelo: string;
  protocolo: string;
  funcionesModbus: string | null;
  baudios: number | null;
  paridad: string | null;
  notas: string | null;
  activo: boolean;
  inversores: number;
  registros: RegistroModelo[];
}

const txt = (v: unknown) => (v == null ? null : String(v));
const iso = (v: unknown) => (v instanceof Date ? v.toISOString() : txt(v));

/** GET /api/admin/modelos → { modelos }: cada modelo con su mapa vigente. Sin modelos → [] */
export async function listarModelos(): Promise<ModeloInversor[]> {
  const [modelos, mapa] = await Promise.all([repo.leerModelos(), repo.leerMapa()]);
  const porModelo = new Map<number, RegistroModelo[]>();
  for (const r of mapa) {
    const id = Number(r.modelo_inversor_id);
    const l = porModelo.get(id) ?? [];
    l.push({
      mapaId: Number(r.mapa_id),
      variableCodigo: String(r.variable_codigo),
      variableNombre: String(r.variable_nombre),
      unidad: txt(r.unidad),
      registro: String(r.registro),
      registroAlto: txt(r.registro_alto),
      tipoDato: String(r.tipo_dato),
      escala: Number(r.escala),
      columnaLectura: txt(r.columna_lectura),
      confirmado: Boolean(r.confirmado),
      vigenteDesde: iso(r.vigente_desde),
    });
    porModelo.set(id, l);
  }
  return modelos.map((m) => ({
    modeloInversorId: Number(m.modelo_inversor_id),
    marca: String(m.marca),
    modelo: String(m.modelo),
    protocolo: String(m.protocolo),
    funcionesModbus: txt(m.funciones_modbus),
    baudios: m.baudios == null ? null : Number(m.baudios),
    paridad: txt(m.paridad),
    notas: txt(m.notas),
    activo: Boolean(m.activo),
    inversores: Number(m.inversores ?? 0),
    registros: porModelo.get(Number(m.modelo_inversor_id)) ?? [],
  }));
}
