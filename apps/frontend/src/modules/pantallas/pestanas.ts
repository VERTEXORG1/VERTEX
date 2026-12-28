export type ClavePestana = 'planta' | 'dash' | 'equipos' | 'graf' | 'bandeja' | 'mant' | 'prod' | 'energia' | 'red' | 'admin';

/** Nombres del boceto C3; Planta va antes de Producción desde el 27/12/2026 (las teclas 1–9 siguen este orden; Administración va al final, con ⚙) */
export const PESTANAS: { clave: ClavePestana; num: string; texto: string }[] = [
  { clave: 'dash', num: '01', texto: 'Dashboard' },
  { clave: 'equipos', num: '02', texto: 'Equipos' },
  { clave: 'bandeja', num: '03', texto: 'Bandeja' },
  { clave: 'mant', num: '04', texto: 'Mantenimiento' },
  { clave: 'planta', num: '05', texto: 'Planta' },
  { clave: 'prod', num: '06', texto: 'Producción' },
  { clave: 'energia', num: '07', texto: 'Energía y costos' },
  { clave: 'red', num: '08', texto: 'Red y nodos' },
  { clave: 'graf', num: '09', texto: 'Gráficas' },
  { clave: 'admin', num: '⚙', texto: 'Administración' },
];

/** Código de la matriz de permisos de cada pestaña */
export const CODIGO_PESTANA: Record<ClavePestana, string> = {
  dash: 'DASHBOARD', planta: 'PLANTA', equipos: 'EQUIPOS', bandeja: 'BANDEJA', mant: 'MANTENIMIENTO', prod: 'PRODUCCION',
  energia: 'ENERGIA', red: 'RED', graf: 'GRAFICAS', admin: 'ADMINISTRACION',
};
