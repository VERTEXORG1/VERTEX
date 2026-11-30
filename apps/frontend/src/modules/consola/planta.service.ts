import { DEMO_MODE } from '../../shared/api';
import { ErrorAdmin, llamarAdmin } from './adminApi';
import type { Confirmacion } from './adminApi';
import { detalleDemo, historialSondaDemo, plantaDemo } from './plantaDemo';
import type { AsignacionSonda, DetalleCaja, LineaPlanta } from './planta.types';

/** Sin backend (demo) no hay escrituras: los botones ya están deshabilitados, esto es la segunda barrera */
const sinEscritura = <T>(): Promise<T> => Promise.reject(new ErrorAdmin('Solo lectura en la demo'));

const conConfirmacion = (c?: Confirmacion) => (c ? { confirmar_traslado: true, password_actual: c.password_actual } : {});

/** Las 6 líneas con sus 10 cajas (activas y apagadas), tomas, CERO y sondas */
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

export const editarCaja = (caja: string, datos: { ubicacion: string; observaciones: string; motivo: string }) =>
  DEMO_MODE ? sinEscritura() : llamarAdmin(`/api/admin/cajas/${caja}`, { method: 'PATCH', body: datos });

export interface DatosNodo {
  mac: string;
  nombre: string;
  fecha_instalacion?: string;
  intervalo_envio_min?: number;
  motivo: string;
}
export const registrarNodo = (datos: DatosNodo) => post('/nodos', datos);
export const asignarNodo = (caja: string, mac: string, motivo: string, c?: Confirmacion) => post(`/cajas/${caja}/nodo`, { mac, motivo, ...conConfirmacion(c) });
export const retirarNodo = (mac: string, motivo: string) => post(`/nodos/${mac}/retirar`, { motivo });
export const accionToma = (caja: string, accion: 'AGREGAR' | 'QUITAR', motivo: string, numero?: number) =>
  post(`/cajas/${caja}/tomas`, { accion, motivo, ...(numero ? { numero } : {}) });
export const registrarInversor = (modelo: string, serie: string, motivo: string) => post('/inversores', { modelo, serie, motivo });
export const asignarInversor = (caja: string, toma: number, serie: string, cero: string | null, motivo: string, c?: Confirmacion) =>
  post(`/cajas/${caja}/tomas/${toma}/inversor`, { serie, cero_codigo: cero, motivo, ...conConfirmacion(c) });

/** Traslado de una sonda a otro CERO (Etapa 1): el campo de confirmación es `confirmarTraslado` */
export const asignarSonda = (cero: string, rom: string, motivo: string, c?: Confirmacion) =>
  post(`/ceros/${cero}/sonda`, { rom, motivo, ...(c ? { confirmarTraslado: true, password_actual: c.password_actual } : {}) });
