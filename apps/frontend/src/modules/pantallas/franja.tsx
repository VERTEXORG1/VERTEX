import { createContext, useContext, useState } from 'react';
import { createPortal } from 'react-dom';
import './franja.css'; // regla única de la franja (altura, letra, esquinas y subpestañas)

/**
 * Franja común (cabecera .hd de PantallasPage): cada pestaña manda su contenido a la ranura con <EnFranja>…</EnFranja>.
 * El proveedor guarda el elemento DOM de la ranura; `RanuraFranja` lo registra y `EnFranja` pinta en él por portal.
 */
interface CtxFranja {
  ranura: HTMLElement | null;
  setRanura: (el: HTMLElement | null) => void;
}
const Ctx = createContext<CtxFranja>({ ranura: null, setRanura: () => {} });

export function FranjaProvider({ children }: { children: React.ReactNode }) {
  const [ranura, setRanura] = useState<HTMLElement | null>(null);
  return <Ctx.Provider value={{ ranura, setRanura }}>{children}</Ctx.Provider>;
}

/** Ranura dentro de la franja (la pone PantallasPage una sola vez); `display: contents` para que su contenido siga la fila de la franja */
export function RanuraFranja() {
  const { setRanura } = useContext(Ctx);
  return <div ref={setRanura} style={{ display: 'contents' }} data-testid="franja-ranura" />;
}

/** Manda su contenido a la franja fija bajo la barra de pestañas; sin ranura (p. ej. pruebas aisladas) no pinta nada */
export function EnFranja({ children }: { children: React.ReactNode }) {
  const { ranura } = useContext(Ctx);
  return ranura ? createPortal(children, ranura) : null;
}
