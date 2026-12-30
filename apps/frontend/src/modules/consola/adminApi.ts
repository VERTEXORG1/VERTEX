import { API_URL } from '../../shared/api';
import { getStoredToken } from '../auth/auth.service';

/** Errores 409 que piden confirmar el cambio con la contraseña */
export const CODIGOS_CONFIRMACION = ['TRASLADO_REQUIERE_CONFIRMACION', 'REEMPLAZO_REQUIERE_CONFIRMACION', 'CERO_EN_OTRO_PUNTO'];

/** Error de la API de administración, con el estado HTTP y el código del backend */
export class ErrorAdmin extends Error {
  readonly status: number;
  readonly codigo: string | null;
  constructor(mensaje: string, status = 0, codigo: string | null = null) {
    super(mensaje);
    this.name = 'ErrorAdmin';
    this.status = status;
    this.codigo = codigo;
  }
  /** 409 que se resuelve confirmando con la contraseña */
  get pideConfirmacion(): boolean {
    return this.status === 409 && this.codigo !== null && CODIGOS_CONFIRMACION.includes(this.codigo);
  }
}

/** Confirmación de un traslado o reemplazo: la contraseña solo viaja en esta petición */
export interface Confirmacion {
  password_actual: string;
}

const GENERICO = 'No se pudo completar la operación. Intenta de nuevo.';

interface CuerpoError {
  error?: string;
  mensaje?: string;
  codigo?: string;
  requiereConfirmacion?: boolean;
}

/** Petición JSON autenticada a /api/admin; conserva el estado y el código de los errores */
export async function llamarAdmin<T>(path: string, init: { method?: string; body?: object } = {}): Promise<T> {
  let res: Response;
  try {
    res = await fetch(`${API_URL}${path}`, {
      method: init.method ?? 'GET',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${getStoredToken() ?? ''}` },
      body: init.body ? JSON.stringify(init.body) : undefined,
    });
  } catch {
    throw new ErrorAdmin(GENERICO);
  }
  const cuerpo = (await res.json().catch(() => null)) as (T & CuerpoError) | null;
  if (res.ok && cuerpo) return cuerpo;
  const texto = cuerpo?.mensaje ?? cuerpo?.error;
  if (res.status >= 400 && res.status < 500 && texto) {
    // El 409 de las sondas trae `requiereConfirmacion` en lugar de un código
    const codigo = cuerpo?.codigo ?? (cuerpo?.requiereConfirmacion ? 'TRASLADO_REQUIERE_CONFIRMACION' : null);
    throw new ErrorAdmin(texto, res.status, codigo);
  }
  throw new ErrorAdmin(GENERICO, res.status);
}
