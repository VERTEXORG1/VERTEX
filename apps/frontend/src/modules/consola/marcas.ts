import type { NombreIcono } from './Iconos';

/** Marcas de la leyenda "Cómo leer las marcas" (idénticas a las del boceto) */
export interface Marca {
  icono: NombreIcono;
  fondo: string;
  tinta: string;
  nombre: string;
  explica: string;
}

export const MARCAS: Marca[] = [
  { icono: 'baliza', fondo: '#FF6A5F', tinta: '#2A0606', nombre: 'Baliza', explica: 'Motor en marcha sin sonda' },
  { icono: 'mant', fondo: '#FF6A5F', tinta: '#2A0606', nombre: 'Para mant.', explica: 'Para mantenimiento' },
  { icono: 'huer', fondo: '#C7A4FF', tinta: '#1E0A3C', nombre: 'Huérfana', explica: 'Sesión huérfana: sin dueño' },
  { icono: 'alerta', fondo: '#FFB43A', tinta: '#2B1A00', nombre: 'Algo pasó', explica: 'Algo pasó o va retrasado' },
  { icono: 'sin', fondo: '#9FB2BF', tinta: '#0E2530', nombre: 'Sin eventos', explica: 'Sin eventos' },
  { icono: 'ok', fondo: '#55D88A', tinta: '#052A14', nombre: 'Envía señal', explica: 'El nodo y la sonda llegan' },
  { icono: 'x', fondo: '#FF6A5F', tinta: '#2A0606', nombre: 'Sin contacto', explica: 'No llega nada del nodo' },
];
