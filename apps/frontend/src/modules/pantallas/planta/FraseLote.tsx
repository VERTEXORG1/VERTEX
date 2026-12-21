import { useState } from 'react';
import type { LoteMesFlujo } from '../../../contracts/produccion';
import { Desplegable } from '../desplegable';
import { nombreYm } from '../energia/datosEnergia';
import type { TipoEquipo } from '../seleccion';
import { useCierraAfuera } from '../useCierraAfuera';
import { SelectorTexto } from '../SelectorTexto';
import type { OpcionTexto } from '../SelectorTexto';

interface Props {
  linea: number | null;
  /** Mes completo (AAAA-MM) o, si no lo es, `texto` «dd/mm a dd/mm» */
  ym: string | null;
  texto: string;
  lotes: LoteMesFlujo[];
  elegido: LoteMesFlujo | null;
  /** Lote que trae el momento de la línea, mientras llega la lista */
  codigo: string | null;
  /** CEROS del lote o, con Tramo elegido en el Dashboard, tramos activos de la línea */
  equipos: number | null;
  tipo: TipoEquipo;
  ppm: number | null;
  onLote: (id: number) => void;
  /** Líneas elegibles («Todas las líneas» va aparte) y cambio de línea (null: todas); sin ellas la línea es solo texto */
  lineas?: OpcionTexto[];
  onLinea?: (n: number | null) => void;
}

/** Preposición y fecha: «2026-07» → «en», «julio/2026»; «01/07 a 15/07» → «del», «01/07 al 15/07» */
export function cuando(ym: string | null, texto: string): [string, string] {
  if (ym) return ['en', nombreYm(ym).toLowerCase().replace(' ', '/')];
  const [a, b] = texto.split(' a ');
  return b ? ['del', `${a} al ${b}`] : texto ? ['el', texto] : ['', ''];
}

/** Oración de la franja de Planta: la línea y las fechas se eligen en el árbol; aquí solo el lote */
export function FraseLote({ linea, ym, texto, lotes, elegido, codigo, equipos, tipo, ppm, onLote, lineas, onLinea }: Props) {
  const [abierto, setAbierto] = useState(false);
  useCierraAfuera(abierto, () => setAbierto(false), '[data-endrop]');
  // En azul (.plDato) solo los datos, no las palabras que los unen
  // La fecha no se elige aquí (la fija el árbol): solo se muestra, «diciembre 2026» o «01/12 a 11/12»
  const fecha = <>en <span className="plDato">{ym ? nombreYm(ym).toLowerCase() : texto}</span></>;
  const sel = (txt: string, n: number | null) =>
    lineas && onLinea ? <SelectorTexto texto={txt} rotulo="Línea" elegida={n == null ? '' : String(n)} opciones={[{ clave: '', texto: 'Todas las líneas' }, ...lineas]} onElegir={(c) => onLinea(c ? Number(c) : null)} /> : txt;
  const cod = elegido?.codigo ?? codigo;
  if (linea == null) return <span className="enBtn rcInf plFrase plApret"><span>{sel('Todas las líneas', null)}</span> {fecha}</span>;
  if (!cod) return <span className="enBtn rcInf plFrase plApret"><span>{sel(`Línea ${linea}`, linea)}</span> sin lote {fecha}</span>;
  const nombre = tipo === 'TRAMOS' ? (equipos === 1 ? 'tramo' : 'tramos') : equipos === 1 ? 'CERO' : 'CEROS';
  return (
    <span className="enBtn rcInf plFrase plAncha plApret">
      <span>{sel(`Línea ${linea}`, linea)}</span> produjo {elegido ? <><span className="plDato">{elegido.producto}</span> {elegido.formato}</> : '—'} {fecha} con <span className="plDato">{equipos ?? '—'} {nombre}</span>, un promedio de <span className="plDato">{ppm != null ? Math.round(ppm) : '—'} piezas/minuto</span> bajo el lote (
      {lotes.length > 1 ? (
        <Desplegable abierto={abierto} onAbrir={() => setAbierto((a) => !a)} rotulo="Lote" clase="enFrase plLote" etiqueta={cod}>
          {lotes.map((l) => (
            <button key={l.loteId} type="button" role="menuitem" className={`enIt${l.loteId === elegido?.loteId ? ' x' : ''}`} onClick={() => { onLote(l.loteId); setAbierto(false); }}>
              <span>{l.loteId === elegido?.loteId ? '✓ ' : ''}{l.codigo} · {l.producto} {l.formato}</span>
            </button>
          ))}
        </Desplegable>
      ) : <span className="plDato">{cod}</span>})
    </span>
  );
}
