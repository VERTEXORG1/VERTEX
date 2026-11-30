import { DEMO_MODE } from '../../shared/api';

export const TITULO_DEMO = 'Solo lectura en la demo';

/** Atributos de un botón de escritura: deshabilitado, con su título, en la demo */
export function propsEscritura(extra?: { disabled?: boolean; title?: string }): { disabled?: boolean; title?: string } {
  if (DEMO_MODE) return { disabled: true, title: TITULO_DEMO };
  return { disabled: extra?.disabled, title: extra?.title };
}
