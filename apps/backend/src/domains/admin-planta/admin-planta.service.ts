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
    inversor_num: t.inversor_num ?? null,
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
    caja_num: c.caja_num ?? null,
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
  const r = await ejecutarSp('dbo.sp_vx_distribucion_obtener_v2', [['linea', sql.TinyInt, linea]]);
  return armarDistribucion(r.recordsets[0] ?? [], r.recordsets[1] ?? []);
}

export async function leerArbol(linea: number | null, soloActivas: boolean) {
  const r = await ejecutarSp('dbo.sp_vx_arbol_obtener_v2', [
    ['linea', sql.TinyInt, linea],
    ['solo_activas', sql.Bit, soloActivas],
  ]);
  return armarArbol(r.recordset);
}

export async function leerCaja(codigo: string) {
  const r = await ejecutarSp('dbo.sp_vx_caja_detalle_obtener_v2', [['caja_codigo', sql.VarChar(8), codigo]]);
  const [caja, nodo, tomas, historial] = r.recordsets;
  return { caja: caja?.[0] ?? null, nodo: nodo?.[0] ?? null, tomas: (tomas ?? []).map(tomaDe), historial: historial ?? [] };
}

export async function listarNodos() {
  const r = await ejecutarSp('dbo.sp_vx_nodos_listar_v2', []);
  return r.recordset;
}

export async function historialNodo(mac: string) {
  const r = await ejecutarSp('dbo.sp_vx_nodo_historial_v2', [['mac', sql.VarChar(17), mac]]);
  return r.recordset;
}

// ---------- Escrituras ----------

async function escribir(sp: string, actor: string, ip: string | null, params: Parametro[]) {
  return uno(await ejecutarSp(sp, [...escritura(actor, ip), ...params]));
}

const motivo = (m: string): Parametro => ['motivo', sql.NVarChar(300), m];
const caja = (c: string): Parametro => ['caja_codigo', sql.VarChar(8), c];

export const activarCaja = (a: string, c: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_caja_activar_v2', a, ip, [caja(c), motivo(m)]);

export const desactivarCaja = (a: string, c: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_caja_desactivar_v2', a, ip, [caja(c), motivo(m)]);

/** v2: la caja ya no tiene ubicacion; el procedimiento reemplaza las observaciones */
export const editarCaja = (
  a: string,
  c: string,
  observaciones: string | null,
  m: string,
  ip: string | null,
) =>
  escribir('dbo.sp_vx_caja_editar_v2', a, ip, [
    caja(c),
    ['observaciones', sql.NVarChar(500), observaciones],
    motivo(m),
  ]);

/** v2: el ESP32 es parte de la caja; solo se editan fecha de instalacion e intervalo */
export interface DatosNodo {
  mac: string;
  fecha_instalacion: Date | null;
  intervalo_envio_min: number | null;
}

export const registrarNodo = (a: string, d: DatosNodo, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_registrar_editar_v2', a, ip, [
    ['mac', sql.VarChar(17), d.mac],
    ['fecha_instalacion', sql.Date, d.fecha_instalacion],
    ['intervalo_envio_min', sql.Int, d.intervalo_envio_min],
    motivo(m),
  ]);

export const asignarNodo = (a: string, mac: string, c: string, m: string, confirmar: boolean, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_asignar_caja_v2', a, ip, [
    ['mac', sql.VarChar(17), mac],
    caja(c),
    motivo(m),
    ['confirmar_traslado', sql.Bit, confirmar],
  ]);

export const retirarNodo = (a: string, mac: string, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_nodo_retirar_caja_v2', a, ip, [['mac', sql.VarChar(17), mac], motivo(m)]);

export const configurarToma = (
  a: string,
  c: string,
  accion: 'AGREGAR' | 'QUITAR',
  numero: number | null,
  m: string,
  ip: string | null,
) =>
  escribir('dbo.sp_vx_toma_configurar_v2', a, ip, [
    caja(c),
    ['accion', sql.VarChar(10), accion],
    ['numero', sql.TinyInt, numero],
    motivo(m),
  ]);

/** v2: un inversor vive en una caja; al crear hacen falta caja, posicion y direccion Modbus (lo valida el procedimiento) */
export interface DatosInversor {
  modelo: string;
  serie: string;
  perfil: string | null;
  marca: string | null;
  caja_codigo: string | null;
  posicion_en_caja: number | null;
  direccion_modbus: number | null;
  corriente_nominal_ca: number | null;
  corriente_motor_programada_ca: number | null;
  potencia_kw: number | null;
  firmware: string | null;
}

export const registrarInversor = (a: string, d: DatosInversor, m: string, ip: string | null) =>
  escribir('dbo.sp_vx_inversor_registrar_v2', a, ip, [
    ['modelo', sql.NVarChar(100), d.modelo],
    ['serie', sql.VarChar(50), d.serie],
    ['perfil_codigo', sql.VarChar(120), d.perfil],
    ['marca', sql.NVarChar(60), d.marca],
    ['corriente_nominal_ca', sql.SmallInt, d.corriente_nominal_ca],
    ['corriente_motor_programada_ca', sql.SmallInt, d.corriente_motor_programada_ca],
    ['direccion_modbus', sql.TinyInt, d.direccion_modbus],
    ['potencia_kw', sql.Decimal(6, 2), d.potencia_kw],
    ['firmware', sql.VarChar(20), d.firmware],
    ['caja_codigo', sql.VarChar(8), d.caja_codigo],
    ['posicion_en_caja', sql.TinyInt, d.posicion_en_caja],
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
  motor: string | null = null,
) =>
  escribir('dbo.sp_vx_inversor_asignar_toma_v2', a, ip, [
    ['serie', sql.VarChar(50), serie],
    caja(c),
    ['toma_numero', sql.TinyInt, toma],
    ['cero_codigo', sql.VarChar(30), cero],
    ['motor_codigo', sql.VarChar(30), motor],
    motivo(m),
    ['confirmar_traslado', sql.Bit, confirmar],
  ]);
