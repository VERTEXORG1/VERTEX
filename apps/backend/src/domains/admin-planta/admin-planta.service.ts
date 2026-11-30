import sql from 'mssql';
import { ejecutarSp, escritura, type Parametro } from './admin-planta.db';

/*
 * Consola de administrador (F04, Etapa 2): cajas, nodos, tomas e inversores.
 * Las reglas y la auditoria viven en los procedimientos; aqui solo se llaman
 * y se anidan los resultados de lectura.
 */

type Fila = Record<string, unknown>;
const uno = (r: { recordset: Fila[] }) => r.recordset[0];

// ---------- Lecturas (anidado) ----------

function porLinea<T extends { linea: unknown }>(cajas: T[]) {
  const lineas = new Map<unknown, T[]>();
  for (const c of cajas) lineas.set(c.linea, [...(lineas.get(c.linea) ?? []), c]);
  return [...lineas].map(([linea, cs]) => ({ linea, cajas: cs }));
}

function tomaDe(t: Fila) {
  return {
    toma: t.toma,
    conectada: t.conectada,
    inversor: t.inversor_serie
      ? { serie: t.inversor_serie, modelo: t.inversor_modelo, perfil: t.perfil ?? null, desde: t.inversor_desde ?? null }
      : null,
    cero: t.cero ?? null,
    sonda: t.sonda_rom ? { rom: t.sonda_rom, alias: t.sonda_alias ?? null } : null,
  };
}

/** Une los dos resultados del procedimiento: linea → cajas → tomas */
export function armarDistribucion(cajas: Fila[], tomas: Fila[]) {
  const cajasConTomas = cajas.map((c) => ({
    linea: c.linea,
    posicion: c.posicion,
    caja: c.caja,
    estado: c.estado,
    activa: c.activa,
    ubicacion: c.ubicacion ?? null,
    observaciones: c.observaciones ?? null,
    nodo: c.nodo_mac
      ? {
          mac: c.nodo_mac,
          nombre: c.nodo_nombre,
          desde: c.nodo_desde,
          firmware_version: c.firmware_version ?? null,
          intervalo_envio_min: c.intervalo_envio_min,
        }
      : null,
    tomas_activas: c.tomas_activas,
    tomas: tomas.filter((t) => t.caja === c.caja).map(tomaDe),
  }));
  return { lineas: porLinea(cajasConTomas) };
}

/** Une el resultado plano del procedimiento: linea → caja → nodo + tomas */
export function armarArbol(filas: Fila[]) {
  const cajas = new Map<unknown, { linea: unknown; tomas: Fila[] } & Fila>();
  for (const f of filas) {
    let c = cajas.get(f.caja);
    if (!c) {
      c = {
        linea: f.linea,
        posicion: f.posicion,
        caja: f.caja,
        estado: f.estado,
        nodo: f.nodo_mac ? { mac: f.nodo_mac, nombre: f.nodo_nombre } : null,
        tomas: [],
      };
      cajas.set(f.caja, c);
    }
    if (f.toma != null) {
      c.tomas.push({
        toma: f.toma,
        inversor: f.inversor_serie ? { serie: f.inversor_serie, modelo: f.inversor_modelo } : null,
        cero: f.cero ?? null,
      });
    }
  }
  return { lineas: porLinea([...cajas.values()]) };
}

export async function leerDistribucion(linea: number | null) {
  const r = await ejecutarSp('dbo.sp_vx_distribucion_obtener', [['linea', sql.TinyInt, linea]]);
  return armarDistribucion(r.recordsets[0] ?? [], r.recordsets[1] ?? []);
}

export async function leerArbol(linea: number | null, soloActivas: boolean) {
  const r = await ejecutarSp('dbo.sp_vx_arbol_obtener', [
    ['linea', sql.TinyInt, linea],
    ['solo_activas', sql.Bit, soloActivas],
  ]);
  return armarArbol(r.recordset);
}

export async function leerCaja(codigo: string) {
  const r = await ejecutarSp('dbo.sp_vx_caja_detalle_obtener', [['caja_codigo', sql.VarChar(8), codigo]]);
  const [caja, nodo, tomas, historial] = r.recordsets;
  return { caja: caja?.[0] ?? null, nodo: nodo?.[0] ?? null, tomas: (tomas ?? []).map(tomaDe), historial: historial ?? [] };
}

export async function listarNodos() {
  const r = await ejecutarSp('dbo.sp_vx_nodos_listar', []);
  return r.recordset;
}

export async function historialNodo(mac: string) {
  const r = await ejecutarSp('dbo.sp_vx_nodo_historial', [['mac', sql.VarChar(17), mac]]);
  return r.recordset;
}

// ---------- Escrituras ----------

async function escribir(sp: string, actor: string, ip: string | null, params: Parametro[]) {
  return uno(await ejecutarSp(sp, [...escritura(actor, ip), ...params]));
}

const motivo = (m: string): Parametro => ['motivo', sql.NVarChar(300), m];
const caja = (c: string): Parametro => ['caja_codigo', sql.VarChar(8), c];

export const activarCaja = (a: string, c: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_caja_activar', a, ip, [caja(c), motivo(m)]);

export const desactivarCaja = (a: string, c: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_caja_desactivar', a, ip, [caja(c), motivo(m)]);

/** El procedimiento reemplaza ambos valores: se envian los dos */
export const editarCaja = (
  a: string,
  c: string,
  ubicacion: string | null,
  observaciones: string | null,
  m: string,
  ip: string | null,
) =>
  escribir('dbo.sp_vx_caja_editar', a, ip, [
    caja(c),
    ['ubicacion', sql.NVarChar(200), ubicacion],
    ['observaciones', sql.NVarChar(500), observaciones],
    motivo(m),
  ]);

export interface DatosNodo {
  mac: string;
  nombre: string | null;
  fecha_instalacion: Date | null;
  intervalo_envio_min: number | null;
  dispositivo_codigo: string | null;
}

export const registrarNodo = (a: string, d: DatosNodo, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_registrar_editar', a, ip, [
    ['mac', sql.VarChar(17), d.mac],
    ['nombre', sql.NVarChar(100), d.nombre],
    ['fecha_instalacion', sql.Date, d.fecha_instalacion],
    ['intervalo_envio_min', sql.Int, d.intervalo_envio_min],
    ['dispositivo_codigo', sql.VarChar(50), d.dispositivo_codigo],
    motivo(m),
  ]);

export const asignarNodo = (a: string, mac: string, c: string, m: string, confirmar: boolean, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_asignar_caja', a, ip, [
    ['mac', sql.VarChar(17), mac],
    caja(c),
    motivo(m),
    ['confirmar_traslado', sql.Bit, confirmar],
  ]);

export const retirarNodo = (a: string, mac: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_retirar_caja', a, ip, [['mac', sql.VarChar(17), mac], motivo(m)]);

export const configurarToma = (
  a: string,
  c: string,
  accion: 'AGREGAR' | 'QUITAR',
  numero: number | null,
  m: string,
  ip: string | null,
) =>
  escribir('dbo.sp_vx_toma_configurar', a, ip, [
    caja(c),
    ['accion', sql.VarChar(10), accion],
    ['numero', sql.TinyInt, numero],
    motivo(m),
  ]);

export const registrarInversor = (a: string, modelo: string, serie: string, perfil: string | null, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_inversor_registrar', a, ip, [
    ['modelo', sql.NVarChar(100), modelo],
    ['serie', sql.VarChar(50), serie],
    ['perfil_codigo', sql.VarChar(30), perfil],
    motivo(m),
  ]);

export const asignarInversor = (
  a: string,
  serie: string,
  c: string,
  toma: number,
  cero: string | null,
  m: string,
  confirmar: boolean,
  ip: string | null,
) =>
  escribir('dbo.sp_vx_inversor_asignar_toma', a, ip, [
    ['serie', sql.VarChar(50), serie],
    caja(c),
    ['toma_numero', sql.TinyInt, toma],
    ['cero_codigo', sql.VarChar(30), cero],
    motivo(m),
    ['confirmar_traslado', sql.Bit, confirmar],
  ]);
