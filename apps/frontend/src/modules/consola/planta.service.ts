import { DEMO_MODE } from '../../shared/api';
import { ErrorAdmin, llamarAdmin } from './adminApi';
import type { Confirmacion } from './adminApi';
import { detalleDemo, historialSondaDemo, plantaDemo } from './plantaDemo';
import type { AsignacionSonda, DetalleCaja, LineaPlanta } from './planta.types';

/** Sin backend (demo) no hay escrituras: los botones ya están deshabilitados, esto es la segunda barrera */
const sinEscritura = <T>(): Promise<T> => Promise.reject(new ErrorAdmin('Solo lectura en la demo'));

const conConfirmacion = (c?: Confirmacion) => (c ? { confirmar_traslado: true, password_actual: c.password_actual } : {});

/** Las 6 líneas con sus 10 cajas (activas y apagadas), puntos, CERO y sondas */
export const leerPlanta = (): Promise<LineaPlanta[]> =>
  DEMO_MODE ? Promise.resolve(plantaDemo()) : llamarAdmin<{ lineas: LineaPlanta[] }>('/api/admin/distribucion').then((r) => r.lineas);

export const leerHistorialSonda = (rom: string): Promise<AsignacionSonda[]> =>
  DEMO_MODE ? Promise.resolve(historialSondaDemo(rom)) : llamarAdmin<{ historial: AsignacionSonda[] }>(`/api/admin/sondas/${rom}/historial`).then((r) => r.historial);

export const leerCaja = (codigo: string): Promise<DetalleCaja> => {
  if (!DEMO_MODE) return llamarAdmin<DetalleCaja>(`/api/admin/cajas/${codigo}`);
  const d = detalleDemo(codigo);
  return d ? Promise.resolve(d) : Promise.reject(new ErrorAdmin('Caja no encontrada', 404));
};

const post = <T>(path: string, body: object) => (DEMO_MODE ? sinEscritura<T>() : llamarAdmin<T>(`/api/admin${path}`, { method: 'POST', body }));

export const activarCaja = (caja: string, motivo: string) => post(`/cajas/${caja}/activar`, { motivo });
export const desactivarCaja = (caja: string, motivo: string) => post(`/cajas/${caja}/desactivar`, { motivo });

export const editarCaja = (caja: string, datos: { observaciones: string; motivo: string }) =>
  DEMO_MODE ? sinEscritura() : llamarAdmin(`/api/admin/cajas/${caja}`, { method: 'PATCH', body: datos });

export interface DatosNodo {
  mac: string;
  fecha_instalacion?: string;
  intervalo_envio_min?: number;
  motivo: string;
}
export const registrarNodo = (datos: DatosNodo) => post('/nodos', datos);
export const asignarNodo = (caja: string, mac: string, motivo: string, c?: Confirmacion) => post(`/cajas/${caja}/nodo`, { mac, motivo, ...conConfirmacion(c) });
/** v2: `numero` es obligatorio también al AGREGAR (posición 1-8 de la caja) */
export const accionPunto = (caja: string, accion: 'AGREGAR' | 'QUITAR', motivo: string, numero: number) =>
  post(`/cajas/${caja}/puntos`, { accion, motivo, numero });
/** v2: el inversor vive en una caja: caja_codigo, posicion_en_caja (1-8) y direccion_modbus (1-247) son obligatorios */
export const registrarInversor = (caja: string, posicion: number, direccionModbus: number, modelo: string, serie: string, motivo: string) =>
  post('/inversores', { caja_codigo: caja, posicion_en_caja: posicion, direccion_modbus: direccionModbus, modelo, serie, motivo });
export const asignarInversor = (caja: string, punto: number, serie: string, cero: string | null, motivo: string, c?: Confirmacion, motor?: string | null) =>
  post(`/cajas/${caja}/puntos/${punto}/inversor`, { serie, cero_codigo: cero, ...(motor ? { motor_codigo: motor } : {}), motivo, ...conConfirmacion(c) });

/** Traslado de una sonda a otro CERO (Etapa 1): el campo de confirmación es `confirmarTraslado` */
export const asignarSonda = (cero: string, rom: string, motivo: string, c?: Confirmacion) =>
  post(`/ceros/${cero}/sonda`, { rom, motivo, ...(c ? { confirmarTraslado: true, password_actual: c.password_actual } : {}) });
