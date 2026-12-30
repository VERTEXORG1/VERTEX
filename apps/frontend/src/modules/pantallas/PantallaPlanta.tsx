import { useCierraAfuera } from './useCierraAfuera';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento } from '../../contracts/momento';
import { DEMO_MODE } from '../../shared/api';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { fetchEquipos } from '../dashboard/equipos.service';
import type { EquipoArbol } from '../dashboard/equipos.service';
import { useBackend } from '../dashboard/useBackend';
import { leerPlanta } from '../consola/planta.service';
import type { LineaPlanta } from '../consola/planta.types';
import { puedeVerConsola } from '../consola/puedeVerConsola';
import { BANCO_DE, construirDatos } from './planta/datosPlanta';
import { DEFS_PLANTA, crearPlanta } from './planta/plantaSvg';
import type { EstadoPlanta } from './planta/plantaSvg';
import { fetchMomentos } from './momento.service';
import { useMotores } from './motores';
import { useSeleccion } from './seleccion';
import { EnFranja } from './franja';
import { mesDeTab } from './recorrido';
import { FraseLote } from './planta/FraseLote';
import { fetchProduccion } from './produccion/prod.service';
import type { RespuestaProduccion } from '../../contracts/produccion';
import './planta/planta.css';
import styles from './pestanas.module.css';

interface Props {
  arbol: ArbolData;
  /** Planta completa (solo la lee el administrador); null: se arma con lo que trae el árbol */
  planta: LineaPlanta[] | null;
  /** Punto de cada CERO (GET /api/equipos); null si no llegó */
  equipos?: EquipoArbol[] | null;
  /** GET /api/periodo/momento de cada línea (calendario, CEROS y cajas activos en el período); null: sin dato */
  momentos?: Record<number, Momento> | null;
  /** «Ficha completa y vida →» y «Resolver en la Bandeja →» cambian de pestaña */
  onIrPestana?: (pestana: 'equipos' | 'bandeja') => void;
  /** Flujo de Producción del mes: lotes, piezas/min y CEROS de cada línea; null: sin dato */
  filas?: FilaProd[] | null;
  /** El mismo flujo pedido con el lote elegido (la fila de su línea es de ese lote) */
  filasLote?: FilaProd[] | null;
  onLote?: (id: number | null) => void;
}

type FilaProd = RespuestaProduccion['flujo']['filas'][number];

const CLAVES = '[data-toast],[data-cerrar],[data-pz],[data-ficha],[data-tab],[data-eq],[data-guia],[data-caja],[data-linea],[data-go]';

/**
 * Planta: reproducción fiel de la pestaña del boceto C3 (strip, vista general con líneas y bancos, vista de línea,
 * vista de banco y vista de caja con el dibujo oficial), alimentada con datos reales (datosPlanta.ts).
 */
export function PlantaVista({ arbol, planta, equipos = null, momentos = null, onIrPestana, filas = null, filasLote = null, onLote }: Props) {
  const { seleccion, irA, elegirCero, periodo, equipo } = useSeleccion();
  useMotores(); // «1M» / «2M»: vuelve a dibujar al llegar el dato
  const [loteE, setLoteE] = useState<{ linea: number; id: number } | null>(null);
  const datos = useMemo(() => construirDatos(arbol, planta, equipos, momentos), [arbol, planta, equipos, momentos]);

  const [caja, setCaja] = useState<string | null>(null);
  const [guia, setGuia] = useState(-1);
  const [ficha, setFicha] = useState<string | null>(null);
  const [aviso, setAviso] = useState<string | null>(null);
  // La caja o el CERO elegido parpadea 3 s (también al entrar a Planta desde otra pestaña) y queda resaltado
  const [flash, setFlash] = useState(() => !!seleccion.cero);
  const raiz = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setCaja(null);
    setGuia(-1);
    setFicha(null);
    if (!seleccion.cero) return;
    setFlash(true);
    const t = setTimeout(() => setFlash(false), 3000);
    return () => clearTimeout(t);
  }, [seleccion.linea, seleccion.banco, seleccion.cero]);
  useEffect(() => {
    if (!flash) return;
    const t = setTimeout(() => setFlash(false), 3000);
    return () => clearTimeout(t);
  }, [flash]);

  // Qué se muestra: caja abierta, línea (del CERO o elegida), banco (del CERO o elegido) o la planta completa
  const cz = seleccion.cero ? datos.CEROS[seleccion.cero] : null;
  const estado: EstadoPlanta = {
    caja: caja && datos.CAJA[caja] ? caja : null,
    linea: cz ? cz.linea : seleccion.linea,
    fuera: cz ? (cz.linea ? null : cz.banco ? BANCO_DE[cz.banco] : null) : seleccion.banco ? BANCO_DE[seleccion.banco] : null,
    guia, ficha, sel: { cero: seleccion.cero }, flash,
  };
  if (estado.linea && !datos.LINEAS.some((l) => l.n === estado.linea)) estado.linea = null;
  // El dibujo lee el estado de un objeto único que se actualiza antes de dibujar (como el objeto S del boceto)
  const estadoRef = useRef<EstadoPlanta>(estado);
  Object.assign(estadoRef.current, estado);
  const P = useMemo(() => crearPlanta(datos, estadoRef.current), [datos]);
  const html = P.encabezado() + `<div class="plVista">${P.vistaPlanta()}</div>`;
  const fichaHtml = P.fichaHtml();
  const infoFranja = P.infoFranja();
  // Oración de la franja: la línea y las fechas vienen del árbol; aquí solo se elige el lote (entra el primero del período)
  const mes = mesDeTab(periodo);
  const lin = estado.linea ? datos.LINEAS.find((l) => l.n === estado.linea) ?? null : null;
  const lotes = lin ? filas?.find((f) => f.linea === lin.n)?.lotesMes ?? [] : [];
  const loteAct = lotes.find((l) => loteE?.linea === lin?.n && l.loteId === loteE?.id) ?? lotes[0] ?? null;
  const loteId = loteAct?.loteId ?? null;
  useEffect(() => { onLote?.(loteId); }, [loteId]); // eslint-disable-line react-hooks/exhaustive-deps
  // Piezas por minuto y CEROS son los del lote, no los de la línea; mientras llegan, «—»
  const filaL = loteId != null ? filasLote?.find((f) => f.loteElegidoId === loteId) ?? null : null;
  // Los tramos no se asignan a lotes: se cuentan los activos de la línea
  const tramosAct = lin ? arbol.lineas.find((l) => l.numero === lin.n)?.tramos.filter((t) => t.activo).length : undefined;
  const legado = !!estado.caja || (!estado.linea && !!estado.fuera);

  // Escenas animadas del dibujo oficial: se montan cuando cambia el dibujo; un solo bucle de animación
  useEffect(() => {
    P.iniciarAnim();
    return () => P.detenerAnim();
  }, [P]);
  useEffect(() => {
    if (!raiz.current) return;
    try {
      P.montarEscenas(raiz.current);
    } catch {
      /* sin SVG animable (p. ej. pruebas): el dibujo queda fijo */
    }
    if (guia >= 0) {
      const g = P.GUIA[guia][0];
      raiz.current.querySelectorAll('.esc .pz').forEach((p) => p.classList.toggle('foco', (p as HTMLElement).dataset.k === g));
    }
  }, [P, html, guia]);

  const mostrarAviso = useCallback((t: string) => {
    setAviso(t);
    setTimeout(() => setAviso(null), 2800);
  }, []);

  // Ficha lateral: clic en cualquier parte fuera de ella y de su disparador (data-pz / data-ficha) o Esc la cierra (B:3284)
  useCierraAfuera(!!ficha, () => setFicha(null), '.plDrawer,[data-ficha],[data-pz]');

  const alClic = (ev: React.MouseEvent<HTMLDivElement>) => {
    const t = ev.target as HTMLElement;
    if (t.closest('[data-nada]')) return; // punto sin CERO: el clic no lleva a ningún lado
    const g = t.closest(CLAVES) as HTMLElement | null;
    if (!g) return;
    const d = g.dataset;
    if (d.toast) return mostrarAviso(d.toast);
    if (d.cerrar) return setFicha(null);
    if (d.pz != null) {
      const clave = 'pz:' + d.pz + ':' + (d.c || '');
      return setFicha((f) => (f === clave ? null : clave));
    }
    if (d.ficha) return setFicha((f) => (f === d.ficha ? null : d.ficha!));
    if (d.tab) return onIrPestana?.(d.tab as 'bandeja');
    if (d.eq) {
      const c = datos.CEROS[d.eq];
      elegirCero(d.eq, { linea: c?.linea ?? null, banco: c?.banco ?? null });
      return onIrPestana?.('equipos');
    }
    if (d.guia != null) return setGuia(d.guia === 'fin' ? -1 : Number(d.guia));
    if (d.caja) {
      const cj = datos.CAJA[d.caja];
      if (!cj || !cj.puntos.some((t) => t.cero && datos.CEROS[t.cero])) return;
      setCaja(d.caja);
      setGuia(-1);
      return setFicha(null);
    }
    if (d.linea) {
      setCaja(null);
      setFicha(null);
      return irA({ linea: Number(d.linea) });
    }
    if (d.go) {
      setCaja(null);
      setFicha(null);
      return irA({});
    }
  };
  const alTeclear = (ev: React.KeyboardEvent<HTMLDivElement>) => {
    if (ev.key !== 'Enter' && ev.key !== ' ') return;
    const el = (ev.target as HTMLElement).closest('[role=button]') as HTMLElement | null;
    if (el && el !== ev.target) return;
    if (el) {
      ev.preventDefault();
      el.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  };

  return (
    <div ref={raiz} className={'vxPlanta' + (fichaHtml ? ' conFicha' : '')} data-testid="pestana-contenido" onClick={alClic} onKeyDown={alTeclear} role="presentation">
      <EnFranja>
        <FraseLote
          linea={lin?.n ?? null} ym={mes.ym} texto={mes.texto} lotes={lotes} elegido={loteAct} codigo={lin?.lote || null}
          tipo={equipo} equipos={(equipo === 'TRAMOS' ? tramosAct : filaL?.lote?.ceros.length) ?? null} ppm={filaL?.ppm ?? null}
          onLote={(id) => { if (lin) setLoteE({ linea: lin.n, id }); }}
          lineas={arbol.lineas.map((l) => ({ clave: String(l.numero), texto: `Línea ${l.numero}` }))}
          onLinea={(n) => { setCaja(null); setFicha(null); irA(n ? { linea: n } : {}); }}
        />
        {legado && infoFranja && <span className="plFranja" dangerouslySetInnerHTML={{ __html: infoFranja }} />}
      </EnFranja>
      <svg width="0" height="0" style={{ position: 'absolute' }} aria-hidden="true" dangerouslySetInnerHTML={{ __html: DEFS_PLANTA.replace(/^<svg[^>]*>|<\/svg>$/g, '') }} />
      <div dangerouslySetInnerHTML={{ __html: html }} />
      <aside className="plDrawer" aria-label="Ficha" dangerouslySetInnerHTML={{ __html: fichaHtml }} />
      {aviso && <div className="plToast" role="status">{aviso}</div>}
    </div>
  );
}

export function PantallaPlanta({ arbol, onIrPestana }: { arbol: ArbolData; onIrPestana?: Props['onIrPestana'] }) {
  const admin = puedeVerConsola() || DEMO_MODE;
  const planta = useBackend(admin ? 'planta-pantallas' : null, () => leerPlanta());
  const equipos = useBackend('equipos-pantallas', (s) => fetchEquipos(s));
  // Planta dibuja las seis líneas: el momento de cada una en el período global (sin período: «ahora»)
  const { periodo } = useSeleccion();
  const momentos = useBackend(`mom-planta|${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`, (s) => fetchMomentos(arbol.lineas.map((l) => l.numero), periodo, s));
  const prod = useBackend(periodo ? `pl-lotes|${periodo.desde}|${periodo.hasta}` : null, (s) => fetchProduccion(periodo, null, s));
  const [lote, setLote] = useState<number | null>(null);
  const prodLote = useBackend(periodo && lote != null ? `pl-lote|${lote}|${periodo.desde}|${periodo.hasta}` : null, (s) => fetchProduccion(periodo, lote, s));
  // Al cambiar de mes la vista sigue montada y los datos quedan en «sin dato» hasta que llegan
  const visto = useRef(false);
  if (momentos.status === 'data') visto.current = true;
  if (momentos.status === 'loading' && !visto.current) return <p className={styles.nota}>Cargando…</p>;
  if (momentos.status === 'error')
    return (
      <div role="alert" className={styles.wrap}>
        <p>{momentos.message}</p>
        {momentos.reintentar && <BotonReintentar onClick={momentos.reintentar} />}
      </div>
    );
  if (admin && planta.status === 'loading') return <p className={styles.nota}>Cargando…</p>;
  if (planta.status === 'error')
    return (
      <div role="alert" className={styles.wrap}>
        <p>{planta.message}</p>
        {planta.reintentar && <BotonReintentar onClick={planta.reintentar} />}
      </div>
    );
  return <PlantaVista arbol={arbol} planta={planta.status === 'data' ? planta.data : null} equipos={equipos.status === 'data' ? equipos.data : null} momentos={momentos.status === 'data' ? momentos.data : null} onIrPestana={onIrPestana} filas={prod.status === 'data' ? prod.data.flujo.filas : null} filasLote={prodLote.status === 'data' ? prodLote.data.flujo.filas : null} onLote={setLote} />;
}
