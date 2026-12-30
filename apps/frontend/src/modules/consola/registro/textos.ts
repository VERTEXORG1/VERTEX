import { fechaHoraColombia } from '../fechaColombia';
import type { AreaRegistro, FilaRegistro, ResultadoRegistro } from './registro.service';

/* Textos en palabras simples del Registro de cambios. */

export const AREAS: [AreaRegistro, string][] = [
  ['SEG', 'Seguridad'],
  ['PLA', 'Planta'],
  ['AJU', 'Ajustes'],
  ['PRO', 'Producción'],
  ['MAN', 'Mantenimiento'],
];

export const NOMBRE_AREA: Record<string, string> = Object.fromEntries(AREAS);

export const TEXTO_RESULTADO: Record<ResultadoRegistro, string> = { EXITO: 'Bien', FALLO: 'Falló', DENEGADO: 'Negado' };

const ACCIONES: Record<string, string> = {
  REAUTENTICAR: 'Confirmó ser administrador',
  CAMBIAR_PASSWORD: 'Cambió una contraseña',
  RESTABLECER_PASSWORD: 'Restableció una contraseña',
  CREAR_USUARIO: 'Creó un usuario',
  SONDA_REGISTRAR: 'Registró una sonda',
  SONDA_ASIGNAR: 'Puso una sonda en un CERO',
  SONDA_DESASIGNAR: 'Quitó una sonda',
  SONDA_BAJA: 'Dio de baja una sonda',
  CAJA_ACTIVAR: 'Activó una caja',
  CAJA_DESACTIVAR: 'Desactivó una caja',
  CAJA_EDITAR: 'Cambió datos de una caja',
  NODO_REGISTRAR: 'Registró un nodo',
  NODO_EDITAR: 'Cambió datos de un nodo',
  NODO_ASIGNAR_CAJA: 'Puso un nodo en una caja',
  NODO_RETIRAR_CAJA: 'Quitó un nodo de una caja',
  INVERSOR_REGISTRAR: 'Registró un inversor',
  INVERSOR_EDITAR: 'Cambió datos de un inversor',
  INVERSOR_ASIGNAR_PUNTO: 'Movió un CERO de punto',
  PUNTO_CONFIGURAR: 'Configuró un punto',
  OPCION_CAPTURA_CAMBIAR: 'Cambió la forma de captura',
  CAMBIO_ESTADO_CLASIFICAR: 'Explicó un cambio de estado',
  CAMBIO_ESTADO_SISTEMA: 'Explicó un cambio de estado',
  REGISTRAR_INTERVENCION: 'Registró un mantenimiento',
  DEMO_MODIFICAR_MEDICION: 'Modificó una medición demo',
  DEMO_RESTABLECER: 'Restableció los datos demo',
  SEED_MEDICIONES: 'Cargó mediciones de prueba',
  PREPARAR_SEED_MEDICIONES: 'Preparó la carga de mediciones de prueba',
  SEEDS_DEMO_CARGADOS: 'Cargó los datos de prueba',
  CORRECCION_DATOS_VARIABLES: 'Corrigió datos de las variables',
  PROD_PROGRAMA_CARGAR: 'Cargó el programa de producción',
  PROD_INICIAR: 'Inició un lote',
  PROD_DETENER: 'Detuvo un lote',
  PROD_REANUDAR: 'Reanudó un lote',
  PROD_FINALIZAR: 'Finalizó un lote',
  PROD_CANCELAR: 'Canceló un lote',
  PROD_M2_GUARDAR: 'Guardó m² de primera, segunda y rotura',
  PROD_HORA_CONFIRMAR: 'Confirmó la hora real de un tramo',
  PROD_UMBRAL_CAMBIAR: 'Cambió un ajuste de producción',
  PUNTO_AGREGAR: 'Agregó un punto',
  PUNTO_QUITAR: 'Quitó un punto',
  RETENCION_UMBRAL_CAMBIAR: 'Cambió el umbral de espacio en disco',
  COMPILACION_MENSUAL: 'Compiló un mes de mediciones',
  PURGA_MEDICIONES: 'Purgó mediciones antiguas',
};

/** Una acción del árbol del Registro: su texto y los códigos que agrupa (varios códigos pueden decir lo mismo) */
export interface AccionArbol {
  id: string;
  texto: string;
  codigos: string[];
}

/** Registros anteriores a V106: código y claves con el nombre viejo de «punto» */
const VIEJO: Record<string, string> = {
  INVERSOR_ASIGNAR_PUNTO: 'INVERSOR_ASIGNAR_TOMA', PUNTO_CONFIGURAR: 'TOMA_CONFIGURAR', PUNTO_AGREGAR: 'TOMA_AGREGAR', PUNTO_QUITAR: 'TOMA_QUITAR',
};
const alDia = (t: string) => t.replace(/TOMA(?=_|$)/, 'PUNTO').replace(/(^|_)toma(?=s?(_|$))/, '$1punto');

const una = (codigo: string): AccionArbol => ({ id: codigo, texto: ACCIONES[codigo] ?? codigo, codigos: VIEJO[codigo] ? [codigo, VIEJO[codigo]] : [codigo] });

/** Acciones de cada área (del catálogo AuditoriaAcciones, migraciones V014, V015 y V016) */
export const ACCIONES_POR_AREA: Record<AreaRegistro, AccionArbol[]> = {
  SEG: [{ id: 'LOGIN', texto: 'Ingresos al sistema', codigos: ['LOGIN'] }, ...['REAUTENTICAR', 'CAMBIAR_PASSWORD', 'RESTABLECER_PASSWORD', 'CREAR_USUARIO'].map(una)],
  PLA: [
    ...['SONDA_REGISTRAR', 'SONDA_ASIGNAR', 'SONDA_DESASIGNAR', 'SONDA_BAJA', 'CAJA_ACTIVAR', 'CAJA_DESACTIVAR', 'CAJA_EDITAR', 'NODO_REGISTRAR', 'NODO_EDITAR', 'NODO_ASIGNAR_CAJA', 'NODO_RETIRAR_CAJA', 'INVERSOR_REGISTRAR', 'INVERSOR_EDITAR', 'INVERSOR_ASIGNAR_PUNTO', 'PUNTO_CONFIGURAR', 'PUNTO_AGREGAR', 'PUNTO_QUITAR', 'OPCION_CAPTURA_CAMBIAR'].map(una),
    { id: 'DATOS_DEMO', texto: 'Datos de prueba (demo)', codigos: ['DEMO_MODIFICAR_MEDICION', 'DEMO_RESTABLECER', 'MODIFICAR_MEDICION_DEMO', 'RESTABLECER_DEMO', 'SEED_MEDICIONES', 'PREPARAR_SEED_MEDICIONES', 'SEEDS_DEMO_CARGADOS', 'CORRECCION_DATOS_VARIABLES'] },
  ],
  AJU: ['RETENCION_UMBRAL_CAMBIAR', 'COMPILACION_MENSUAL', 'PURGA_MEDICIONES'].map(una),
  PRO: ['PROD_PROGRAMA_CARGAR', 'PROD_INICIAR', 'PROD_DETENER', 'PROD_REANUDAR', 'PROD_FINALIZAR', 'PROD_CANCELAR', 'PROD_M2_GUARDAR', 'PROD_HORA_CONFIRMAR', 'PROD_UMBRAL_CAMBIAR'].map(una),
  MAN: [{ id: 'CAMBIO_ESTADO', texto: 'Explicó un cambio de estado', codigos: ['CAMBIO_ESTADO_CLASIFICAR', 'CAMBIO_ESTADO_SISTEMA'] }, { id: 'REGISTRAR_INTERVENCION', texto: 'Registró un mantenimiento', codigos: ['REGISTRAR_INTERVENCION'] }],
};

/** Área de una acción del árbol (por su id) y la acción misma */
export function accionDeArbol(id: string): { area: AreaRegistro; accion: AccionArbol } | null {
  for (const [area, lista] of Object.entries(ACCIONES_POR_AREA) as [AreaRegistro, AccionArbol[]][]) {
    const accion = lista.find((a) => a.id === id);
    if (accion) return { area, accion };
  }
  return null;
}

/** ¿La fila es de esta acción? REGISTRAR_INTERVENCION cubre REGISTRAR_INTERVENCION_<tipo> */
export function coincideAccion(accion: string, a: AccionArbol): boolean {
  return a.codigos.some((c) => accion === c || (c === 'REGISTRAR_INTERVENCION' && accion.startsWith('REGISTRAR_INTERVENCION')));
}

/** Qué pasó, en palabras simples; las acciones nuevas o desconocidas salen con un texto legible */
export function textoAccion(codigo: string, resultado?: ResultadoRegistro): string {
  const accion = alDia(codigo);
  if (accion === 'LOGIN') {
    if (resultado === 'FALLO') return 'Contraseña incorrecta';
    if (resultado === 'DENEGADO') return 'Ingreso bloqueado';
    return 'Entró al sistema';
  }
  if (ACCIONES[accion]) return ACCIONES[accion];
  if (accion.startsWith('REGISTRAR_INTERVENCION')) return ACCIONES.REGISTRAR_INTERVENCION;
  const t = accion.toLowerCase().replace(/_/g, ' ').trim();
  return t ? t.charAt(0).toUpperCase() + t.slice(1) : 'Acción sin nombre';
}

const CLAVES: Record<string, string> = {
  cero: 'CERO',
  caja: 'Caja',
  punto: 'Punto',
  rom: 'Sonda',
  serie: 'Serie',
  mac: 'Nodo (MAC)',
  desde: 'Desde',
  hasta: 'Hasta',
  estado: 'Estado',
  motivo: 'Motivo',
  ubicacion: 'Ubicación',
  observaciones: 'Observaciones',
  activa: 'Activa',
  username: 'Usuario',
  nombre: 'Nombre',
  email: 'Correo',
  rol: 'Rol',
};

export function etiquetaClave(original: string): string {
  const clave = alDia(original);
  if (CLAVES[clave]) return CLAVES[clave];
  const t = clave.replace(/_/g, ' ');
  return t.charAt(0).toUpperCase() + t.slice(1);
}

const ISO = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/;

/** Valor de un JSON de auditoría en texto legible; las fechas ISO salen en hora de Colombia */
export function textoValor(v: unknown): string {
  if (v === null || v === undefined || v === '') return '—';
  if (typeof v === 'boolean') return v ? 'Sí' : 'No';
  if (typeof v === 'string') return ISO.test(v) ? fechaHoraColombia(v.endsWith('Z') || /[+-]\d{2}:\d{2}$/.test(v) ? v : `${v}Z`) : v;
  if (typeof v === 'object') return JSON.stringify(v);
  return String(v);
}

function leerJson(t: string | null): Record<string, unknown> | null {
  if (!t) return null;
  try {
    const o: unknown = JSON.parse(t);
    return o && typeof o === 'object' && !Array.isArray(o) ? (o as Record<string, unknown>) : null;
  } catch {
    return null;
  }
}

export interface CambioValor {
  clave: string;
  antes: string;
  despues: string;
}

/** Claves que cambiaron entre valor_anterior y valor_nuevo (si solo hay una de las dos, la otra sale "—") */
export function cambiosDeValores(f: Pick<FilaRegistro, 'valor_anterior' | 'valor_nuevo'>): CambioValor[] {
  const a = leerJson(f.valor_anterior);
  const n = leerJson(f.valor_nuevo);
  if (!a && !n) return [];
  const claves = [...new Set([...Object.keys(a ?? {}), ...Object.keys(n ?? {})])];
  return claves
    .filter((k) => !a || !n || JSON.stringify(a[k] ?? null) !== JSON.stringify(n[k] ?? null))
    .map((k) => ({ clave: etiquetaClave(k), antes: a ? textoValor(a[k]) : '—', despues: n ? textoValor(n[k]) : '—' }));
}

const DIAS = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const MESES = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const CINCO_H = 5 * 3600 * 1000;

/** Instante UTC corrido a Colombia (UTC-5, sin horario de verano), para leerlo con toISOString */
const aColombia = (iso: string) => new Date(new Date(iso).getTime() - CINCO_H);

/** AAAA-MM-DD del día en Colombia */
export const diaColombia = (iso: string) => aColombia(iso).toISOString().slice(0, 10);

/** hh:mm en Colombia */
export const horaColombia = (iso: string) => aColombia(iso).toISOString().slice(11, 16);

/** "lunes 1 de dic de 2026" a partir de AAAA-MM-DD */
export function textoDia(dia: string): string {
  const [y, m, d] = dia.split('-').map(Number);
  return `${DIAS[new Date(Date.UTC(y, m - 1, d)).getUTCDay()]} ${d} de ${MESES[m - 1]} de ${y}`;
}

/** "2026-12-01 13:12" en UTC, tal como se guarda en la base */
export const textoUtc = (iso: string) => new Date(iso).toISOString().slice(0, 16).replace('T', ' ');

/** Dónde ocurrió: cero · caja · sonda, o "—" */
export const textoDonde = (f: Pick<FilaRegistro, 'cero' | 'caja' | 'sonda'>) => [f.cero, f.caja, f.sonda].filter(Boolean).join(' · ') || '—';
