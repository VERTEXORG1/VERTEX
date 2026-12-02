import { API_URL, DEMO_MODE } from '../../../shared/api';
import { getStoredToken } from '../../auth/auth.service';
import { ErrorAdmin, llamarAdmin } from '../adminApi';

/*
 * Etapa 5 · Retención y espacio en disco: /api/admin/espacio y /api/admin/compilaciones.
 * En modo demo (Cloudflare) hay un valor fijo y ninguna escritura.
 */

export interface Espacio {
  datosUsadosMb: number;
  datosArchivoMb: number;
  logUsadosMb: number;
  logArchivoMb: number;
  discoTotalMb: number | null;
  discoLibreMb: number | null;
  reservaMb: number;
  capacidadMb: number;
  porcentaje: number;
  limite: 'DISCO' | 'EXPRESS_50GB';
  /** null = «nunca» purgar */
  umbralPct: number | null;
  ultimaCompilacion: string | null;
  ultimaPurgaUtc: string | null;
}

export interface Compilacion {
  mes: string;
  estado: 'COMPILADO' | 'PURGADO';
  filasDetalle: number;
  filasResumen: number;
  compiladoUtc: string;
  purgadoUtc: string | null;
  filasPurgadas: number | null;
  lineasConGrafica: number[];
}

export const LINEAS = [1, 2, 3, 4, 5, 6] as const;
/** Umbrales que ofrece el selector; null = «Nunca» */
export const UMBRALES: { valor: number | null; texto: string }[] = [
  { valor: null, texto: 'Nunca' },
  { valor: 70, texto: '70 %' },
  { valor: 75, texto: '75 %' },
  { valor: 80, texto: '80 % (recomendado)' },
  { valor: 85, texto: '85 %' },
  { valor: 90, texto: '90 %' },
];

export const ESPACIO_DEMO: Espacio = {
  datosUsadosMb: 12288,
  datosArchivoMb: 20480,
  logUsadosMb: 256,
  logArchivoMb: 1024,
  discoTotalMb: null,
  discoLibreMb: null,
  reservaMb: 14336,
  capacidadMb: 51200,
  porcentaje: 24,
  limite: 'EXPRESS_50GB',
  umbralPct: 80,
  ultimaCompilacion: null,
  ultimaPurgaUtc: null,
};

const sinEscritura = <T>(): Promise<T> => Promise.reject(new ErrorAdmin('Solo lectura en la demo'));

export const leerEspacio = (): Promise<Espacio> => (DEMO_MODE ? Promise.resolve({ ...ESPACIO_DEMO }) : llamarAdmin<Espacio>('/api/admin/espacio'));

export const leerCompilaciones = (): Promise<Compilacion[]> => (DEMO_MODE ? Promise.resolve([]) : llamarAdmin<{ compilaciones: Compilacion[] }>('/api/admin/compilaciones').then((r) => r.compilaciones));

export const guardarUmbral = (umbralPct: number | null, motivo: string) =>
  DEMO_MODE ? sinEscritura<unknown>() : llamarAdmin<unknown>('/api/admin/espacio/umbral', { method: 'PUT', body: { umbralPct, motivo } });

export const compilarMes = (mes: string) =>
  DEMO_MODE ? sinEscritura<unknown>() : llamarAdmin<unknown>(`/api/admin/compilaciones/${mes}`, { method: 'POST', body: {} });

export type TipoDescarga = 'grafica.svg' | 'datos.csv';

/** Nombre del archivo que se descarga: p. ej. linea-3_2026-11_grafica.svg */
export const nombreDescarga = (mes: string, linea: number, tipo: TipoDescarga) => `linea-${linea}_${mes}_${tipo}`;

/** Descarga con el token (fetch + blob): un enlace directo no llevaría la cabecera Authorization */
export async function descargar(mes: string, linea: number, tipo: TipoDescarga): Promise<void> {
  if (DEMO_MODE) throw new ErrorAdmin('Sin descargas en la demo');
  let res: Response;
  try {
    res = await fetch(`${API_URL}/api/admin/compilaciones/${mes}/lineas/${linea}/${tipo}`, { headers: { Authorization: `Bearer ${getStoredToken() ?? ''}` } });
  } catch {
    throw new ErrorAdmin('No se pudo descargar el archivo. Intenta de nuevo.');
  }
  if (!res.ok) throw new ErrorAdmin(res.status === 404 ? 'Ese archivo aún no existe.' : 'No se pudo descargar el archivo. Intenta de nuevo.', res.status);
  const url = URL.createObjectURL(await res.blob());
  const a = document.createElement('a');
  a.href = url;
  a.download = nombreDescarga(mes, linea, tipo);
  document.body.appendChild(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 0);
}

/** Mes anterior al de `ahora` (hora de Colombia, UTC−5) como AAAA-MM */
export function mesAnterior(ahora = new Date()): string {
  const c = new Date(ahora.getTime() - 5 * 3600_000);
  const d = new Date(Date.UTC(c.getUTCFullYear(), c.getUTCMonth() - 1, 1));
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`;
}
