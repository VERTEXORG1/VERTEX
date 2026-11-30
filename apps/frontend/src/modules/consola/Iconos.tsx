/** Íconos del boceto D4: se definen una vez como símbolos SVG y se usan con <use> (dentro y fuera de los dibujos) */
export type NombreIcono =
  | 'baliza'
  | 'mant'
  | 'huer'
  | 'alerta'
  | 'sin'
  | 'ok'
  | 'x'
  | 'chev'
  | 'down'
  | 'box'
  | 'chip'
  | 'inv'
  | 'motor'
  | 'sonda'
  | 'edit'
  | 'mas'
  | 'menos'
  | 'power'
  | 'menu'
  | 'salir';

/** Símbolos y trama de rayas; va una sola vez dentro de la consola */
export function Simbolos() {
  return (
    <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" focusable="false">
      <defs>
        <pattern id="vx-hat" width="8" height="8" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
          <path d="M0 0V8" stroke="#8AA5B3" strokeWidth="1.2" opacity=".35" />
        </pattern>
        <symbol id="i-baliza" viewBox="0 0 12 12">
          <circle cx="6" cy="6" r="4.6" fill="none" stroke="currentColor" strokeWidth="1.7" />
          <circle cx="6" cy="6" r="2" fill="currentColor" />
        </symbol>
        <symbol id="i-mant" viewBox="0 0 12 12">
          <rect x="1.5" y="1.5" width="9" height="9" fill="currentColor" />
        </symbol>
        <symbol id="i-huer" viewBox="0 0 12 12">
          <circle cx="6" cy="6" r="5" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <path d="M4.4 4.7a1.7 1.7 0 1 1 2.6 1.4c-.6.4-1 .6-1 1.4" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" />
          <circle cx="6" cy="9.1" r=".9" fill="currentColor" />
        </symbol>
        <symbol id="i-alerta" viewBox="0 0 12 12">
          <path d="M6 1L11.3 10.6H.7Z" fill="currentColor" />
        </symbol>
        <symbol id="i-sin" viewBox="0 0 12 12">
          <circle cx="6" cy="6" r="4.3" fill="none" stroke="currentColor" strokeWidth="1.7" />
        </symbol>
        <symbol id="i-ok" viewBox="0 0 12 12">
          <path d="M1.5 6.5l3 3 6-7" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-x" viewBox="0 0 12 12">
          <path d="M2 2l8 8M10 2l-8 8" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </symbol>
        <symbol id="i-chev" viewBox="0 0 12 12">
          <path d="M4 2l4 4-4 4" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-down" viewBox="0 0 14 14">
          <path d="M7 1v8M3.5 6L7 9.5 10.5 6M2 12.5h10" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-box" viewBox="0 0 16 16">
          <path d="M2 5h10v9H2zM12 5l2-2v9l-2 2M2 5l2-2h10" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-chip" viewBox="0 0 16 16">
          <rect x="4" y="4" width="8" height="8" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <path d="M6 1.5v2.5M10 1.5v2.5M6 12v2.5M10 12v2.5M1.5 6h2.5M1.5 10h2.5M12 6h2.5M12 10h2.5" stroke="currentColor" strokeWidth="1.4" />
        </symbol>
        <symbol id="i-inv" viewBox="0 0 16 16">
          <rect x="2" y="3" width="12" height="10" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <path d="M4.5 9.5l2-3 2 3 2-3" fill="none" stroke="currentColor" strokeWidth="1.4" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-motor" viewBox="0 0 16 16">
          <rect x="3" y="4" width="9" height="8" fill="none" stroke="currentColor" strokeWidth="1.5" />
          <path d="M12 8h3M3 6H1.5v4H3M6 2.5h3" stroke="currentColor" strokeWidth="1.5" fill="none" />
        </symbol>
        <symbol id="i-sonda" viewBox="0 0 16 16">
          <path d="M10 2.5a2.5 2.5 0 1 1 0 .01M9 5L3 13" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
          <circle cx="10.5" cy="4" r="2.2" fill="none" stroke="currentColor" strokeWidth="1.5" />
        </symbol>
        <symbol id="i-edit" viewBox="0 0 16 16">
          <path d="M2 14l1-4 8-8 3 3-8 8zM9.5 3.5l3 3" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinejoin="round" />
        </symbol>
        <symbol id="i-mas" viewBox="0 0 16 16">
          <path d="M8 3v10M3 8h10" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </symbol>
        <symbol id="i-menos" viewBox="0 0 16 16">
          <path d="M3 8h10" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </symbol>
        <symbol id="i-power" viewBox="0 0 16 16">
          <path d="M8 2v6M4.5 4.5a5 5 0 1 0 7 0" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" />
        </symbol>
        <symbol id="i-menu" viewBox="0 0 22 22">
          <path d="M3 6h16M3 11h16M3 16h16" stroke="currentColor" strokeWidth="2" strokeLinecap="round" />
        </symbol>
        <symbol id="i-salir" viewBox="0 0 24 24">
          <path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4M16 17l5-5-5-5M21 12H9" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" />
        </symbol>
      </defs>
    </svg>
  );
}

interface IcoProps {
  n: NombreIcono;
  size?: number;
  className?: string;
}

/** Ícono HTML (botones, árbol, leyendas) */
export function Ico({ n, size = 14, className }: IcoProps) {
  return (
    <svg className={className} width={size} height={size} aria-hidden="true" focusable="false">
      <use href={`#i-${n}`} />
    </svg>
  );
}
