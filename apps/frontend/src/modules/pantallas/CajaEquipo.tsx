import { Fragment, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import { topeFechas } from './BotonFechas';
import type { KeyboardEvent } from 'react';
import type { ArbolData } from '../../contracts/arbol';
import type { Momento } from '../../contracts/momento';
import { CalendarioArbol } from './CalendarioArbol';
import { diaColombia } from './dash.service';
import { fetchPeriodoCero } from './momento.service';
import { MAX_DIAS_COMUN, MAX_DIAS_LARGO, NOMBRE_EQUIPO, partesRuta, useSeleccion } from './seleccion';
import type { TipoEquipo } from './seleccion';
import { marcaM, useMotores } from './motores';
import { useCierraAfuera } from './useCierraAfuera';
import { SelectorTexto } from './SelectorTexto';
import './desplegable.css';
import styles from './dash.module.css';
import estilosPantallas from './pantallas.module.css';

interface Opcion {
  clave: string;
  /** Caja corta (C01) */
  caja: string;
  texto: string;
  activo: boolean;
  elegir: () => void;
  elegida: boolean;
}

const cajaCorta = (c: string | null | undefined) => (c ? c.split('-').pop()! : '');
/** «CERO-027» → «CERO 027» */
const verCero = (codigo: string) => codigo.replace('-', ' ');
/** ¿El momento es del período que muestra el árbol? (instantes comparados como fecha, no como texto) */
const mismoInstante = (a: string, b: string) => Date.parse(a) === Date.parse(b);

/** «2026-07-01» → «01/07 → …» (rango en curso) */
const textoCurso = (id: string) => `${id.slice(8, 10)}/${id.slice(5, 7)} → …`;

const TIPOS: TipoEquipo[] = ['CEROS', 'TRAMOS'];

/** «18», «018» o «CERO-018» → «CERO-018»; null si no es un número */
const codigoCero = (t: string) => {
  const m = /^(?:cero[-\s]?)?0*(\d{1,3})$/i.exec(t.trim());
  return m ? `CERO-${m[1].padStart(3, '0')}` : null;
};

/** Contenedor de fechas › línea › equipo (CERO o Tramo, y su número): calendario de varios meses (fechas locales), selección automática del primer CERO que trabajó.
 * Lo usan el Dashboard y Equipos, del mismo tamaño y letra */
export function CajaEquipo({ arbol, sinAuto = false, permiteLargo = false }: { arbol: ArbolData | null; /** Dashboard y Bandeja admiten periodos de más de 62 días; Equipos no */ permiteLargo?: boolean; /** Sin elegir solo el primer equipo (Bandeja: sin equipo se ven todas las anomalías de la línea) */ sinAuto?: boolean }) {
  const { rango, rangoLocal, setRangoLocal, seleccion, equipo, momento, periodo, elegirCero, elegirTramo, elegirEquipo, ceroFijado, irA } = useSeleccion();
  const { linea, banco, cero, tramo } = seleccion;
  useMotores();
  const [abierta, setAbierta] = useState(false);
  const btn = useRef<HTMLButtonElement>(null);
  const lista = useRef<HTMLDivElement>(null);
  const [pos, setPos] = useState<{ left: number; top: number; maxH: number } | null>(null);
  // «Todas las líneas»: el panel pide el CERO o el tramo por escrito (no hay lista)
  const todas = !(linea || banco);
  const [tipoP, setTipoP] = useState<TipoEquipo>('CEROS');
  const [txtCero, setTxtCero] = useState('');
  const [txtTramo, setTxtTramo] = useState('');
  const [lineaT, setLineaT] = useState('');
  const [error, setError] = useState<string | null>(null);
  // Consulta del CERO digitado en curso (evita envíos dobles; se cancela al cerrar el panel)
  const [consultando, setConsultando] = useState(false);
  const consulta = useRef<AbortController | null>(null);
  // Tramo elegido desde el panel: la selección automática no lo pisa en ese período (el CERO digitado va en el contexto: ceroFijado)
  const fijado = useRef<{ clave: string; p: string } | null>(null);
  const clavePeriodo = `${periodo?.desde ?? ''}|${periodo?.hasta ?? ''}`;

  // Momento válido: de la línea elegida y del período que se muestra (no el de otra línea o fecha)
  const lineaArbol = arbol && linea ? arbol.lineas.find((l) => l.numero === linea) ?? null : null;
  const mom: Momento | null = useMemo(() => {
    if (!momento || !linea) return null;
    if (periodo && (!mismoInstante(momento.periodo.desde, periodo.desde) || !mismoInstante(momento.periodo.hasta, periodo.hasta))) return null;
    if (lineaArbol && lineaArbol.ceros.length && momento.ceros.length && !momento.ceros.some((c) => lineaArbol.ceros.some((x) => x.codigo === c.codigo))) return null;
    return momento;
  }, [momento, linea, periodo, lineaArbol]);

  const opciones: Opcion[] = useMemo(() => {
    if (equipo === 'CEROS' && linea) {
      if (mom) {
        const orden = new Map(mom.cajas.map((c) => [c.codigo, c.orden ?? 9999]));
        return [...mom.ceros]
          .sort((a, b) => (orden.get(a.cajaCodigo ?? '') ?? 99999) - (orden.get(b.cajaCodigo ?? '') ?? 99999) || a.codigo.localeCompare(b.codigo))
          .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.cajaCodigo), texto: verCero(c.codigo), activo: c.activoEnPeriodo, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
      }
      // Sin momento todavía: los CEROS del árbol, sin saber cuáles trabajaron (la elección automática espera)
      return [...(lineaArbol?.ceros ?? [])]
        .sort((a, b) => (a.caja_codigo ?? '~').localeCompare(b.caja_codigo ?? '~') || a.codigo.localeCompare(b.codigo))
        .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.caja_codigo), texto: verCero(c.codigo), activo: true, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
    }
    if (equipo === 'CEROS' && banco) {
      const f = arbol?.fuera.find((x) => x.clave === banco);
      return [...(f?.ceros ?? [])]
        .sort((a, b) => a.codigo.localeCompare(b.codigo))
        .map((c) => ({ clave: c.codigo, caja: cajaCorta(c.caja_codigo), texto: verCero(c.codigo), activo: true, elegida: c.codigo === cero, elegir: () => elegirCero(c.codigo) }));
    }
    if (equipo === 'TRAMOS' && linea) {
      return [...(lineaArbol?.tramos ?? [])]
        .sort((a, b) => a.numero - b.numero)
        .map((t) => ({ clave: `T${t.numero}`, caja: cajaCorta(t.caja_codigo), texto: `Tramo ${t.numero}`, activo: t.activo, elegida: t.numero === tramo, elegir: () => elegirTramo(t.numero) }));
    }
    return [];
  }, [equipo, linea, banco, mom, lineaArbol, arbol, cero, tramo, elegirCero, elegirTramo]);

  // ¿Ya se sabe qué equipos trabajaron? (línea: hace falta el momento; banco y tramos: el árbol basta)
  const listo = equipo === 'CEROS' ? (linea ? !!mom : !!banco && !!arbol) : equipo === 'TRAMOS' ? !!lineaArbol : false;
  const activos = opciones.filter((o) => o.activo);
  const sinActivos = listo && activos.length === 0;
  // Panel de búsqueda por número: en «Todas las líneas» si en la línea no trabajó ninguno (la lista saldría toda bloqueada)
  // o con un CERO digitado que está en un banco (su lista no tiene tramos ni otras líneas)
  const busca = todas || sinActivos || (!!banco && !!ceroFijado);

  // Selección automática (en el Dashboard y en Equipos): el primero activo en el orden de cajas
  const primero = activos[0]?.clave ?? null;
  const elegidaActiva = activos.some((o) => o.elegida);
  useEffect(() => {
    if (sinAuto || !listo || elegidaActiva) return;
    const actual = equipo === 'CEROS' ? cero : tramo ? `T${tramo}` : null;
    if (actual && fijado.current && fijado.current.clave === actual && fijado.current.p === clavePeriodo) return;
    if (equipo === 'CEROS' && cero && cero === ceroFijado) return;
    // Con fecha local se sigue mirando el mismo CERO, aunque en esas fechas ya no figure en la línea
    if (rangoLocal && equipo === 'CEROS' && cero) return;
    if (equipo === 'CEROS') {
      if (!linea) {
        // Banco: solo si no hay ninguno elegido
        if (!cero && primero) elegirCero(primero);
      } else if (primero) elegirCero(primero);
      else if (cero) elegirCero(null);
    } else if (equipo === 'TRAMOS' && primero) {
      elegirTramo(Number(primero.slice(1)));
    }
  }, [sinAuto, listo, elegidaActiva, primero, equipo, cero, tramo, linea, rangoLocal, clavePeriodo, ceroFijado, elegirCero, elegirTramo]);

  const cancelar = () => {
    consulta.current?.abort();
    consulta.current = null;
    setConsultando(false);
  };
  const cerrar = () => {
    cancelar();
    setAbierta(false);
    setError(null);
  };
  useEffect(() => () => consulta.current?.abort(), []);
  useCierraAfuera(abierta, cerrar, '[data-dashlista]');
  useLayoutEffect(() => {
    if (!abierta) return;
    const b = btn.current?.getBoundingClientRect();
    if (!b) return;
    const w = lista.current?.offsetWidth ?? 258;
    // «Todas»: borde izquierdo con borde izquierdo del botón; si no cabe, borde derecho con borde derecho
    const izq = busca ? (b.left + w + 8 <= window.innerWidth ? b.left : Math.max(8, b.right - w)) : Math.min(b.left, window.innerWidth - w - 8);
    const n = { left: Math.max(8, izq), top: b.bottom + 6, maxH: Math.max(120, window.innerHeight - b.bottom - 20) };
    setPos((a) => (a && a.left === n.left && a.top === n.top && a.maxH === n.maxH ? a : n));
  });
  useEffect(() => {
    if (!abierta) return;
    if (busca) {
      lista.current?.querySelector<HTMLElement>('input, select')?.focus();
      return;
    }
    const o = lista.current?.querySelector<HTMLElement>('[aria-selected="true"]:not(:disabled)') ?? lista.current?.querySelector<HTMLElement>('[role="option"]:not(:disabled)');
    o?.focus();
  }, [abierta, busca, tipoP]);

  // Calendario de fechas de esta pestaña (locales y temporales): panel fijo colocado desde el botón; abre en el mes del día inicial
  const [cal, setCal] = useState<{ anio: number; mes: number } | null>(null);
  // Primer día marcado de un rango a medias: el resto del contenedor queda en marca de agua y el texto de fechas muestra «01/07 → …»
  const [curso, setCurso] = useState<string | null>(null);
  const [posCal, setPosCal] = useState<{ left: number; top: number } | null>(null);
  const btnCal = useRef<HTMLButtonElement>(null);
  useLayoutEffect(() => {
    if (!cal) return;
    const b = btnCal.current?.getBoundingClientRect();
    if (!b) return;
    const n = { left: Math.max(8, Math.min(b.left, window.innerWidth - 278)), top: b.bottom + 6 };
    setPosCal((a) => (a && a.left === n.left && a.top === n.top ? a : n));
  });
  const alternarCal = () => setCal((c) => (c ? null : { anio: Number(rango.desde.slice(0, 4)), mes: Number(rango.desde.slice(5, 7)) - 1 }));

  // Dónde está un CERO digitado: la pregunta es al servidor (no se mueve el árbol; es local de la pestaña)
  const enviarCero = async () => {
    if (consulta.current) return;
    const codigo = codigoCero(txtCero);
    if (!codigo) return setError(`No existe el CERO ${txtCero.trim()}`);
    const ac = new AbortController();
    consulta.current = ac;
    setConsultando(true);
    setError(null);
    try {
      const r = await fetchPeriodoCero(codigo, periodo, ac.signal);
      if (ac.signal.aborted) return;
      if (!r) return setError(`No existe el CERO ${Number(codigo.slice(5))}`);
      // 20/12: la fecha no cambia (la elegida o la de por defecto); va donde estaba el CERO en ese período
      const ep = r.enPeriodo;
      const lin = ep?.lugarLinea ?? ep?.linea ?? (ep?.banco ? null : arbol?.lineas.find((l) => l.ceros.some((c) => c.codigo === codigo))?.numero ?? null);
      const ban = lin ? null : ep?.banco ?? arbol?.fuera.find((f) => f.ceros.some((c) => c.codigo === codigo))?.clave ?? null;
      if (!lin && !ban) return setError(`No se pudo ubicar el CERO ${Number(codigo.slice(5))}`);
      elegirCero(codigo, lin ? { linea: lin } : { banco: ban }, 'fijar');
      setTxtCero('');
      cerrar();
      btn.current?.focus();
    } catch (e) {
      if (!ac.signal.aborted) setError('No se pudo consultar el CERO');
    } finally {
      if (consulta.current === ac) {
        consulta.current = null;
        setConsultando(false);
      }
    }
  };
  const enviarTramo = (lineaSel = lineaT, texto = txtTramo) => {
    const n = Number(lineaSel);
    if (!n) return setError('Elige la línea');
    const nums = (arbol?.lineas.find((l) => l.numero === n)?.tramos ?? []).map((t) => t.numero);
    const num = /^\d{1,3}$/.test(texto.trim()) ? Number(texto.trim()) : 0;
    if (!num || !nums.includes(num)) return setError(nums.length ? `Hay tramos del ${Math.min(...nums)} al ${Math.max(...nums)}` : 'La línea no tiene tramos');
    fijado.current = { clave: `T${num}`, p: clavePeriodo };
    elegirTramo(num, n);
    setTxtTramo('');
    setLineaT('');
    cerrar();
    btn.current?.focus();
  };

  const mover = (e: KeyboardEvent) => {
    if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
    e.preventDefault();
    const todos = Array.from(lista.current?.querySelectorAll<HTMLElement>('[role="option"]:not(:disabled)') ?? []);
    if (!todos.length) return;
    const i = todos.indexOf(document.activeElement as HTMLElement);
    todos[(i + (e.key === 'ArrowDown' ? 1 : -1) + todos.length) % todos.length].focus();
  };

  const partes = partesRuta(rango, seleccion);
  const listaLineas = (arbol?.lineas ?? []).map((l) => ({ clave: String(l.numero), texto: `Línea ${l.numero}` }));
  const tramos = equipo === 'TRAMOS';
  const elegido = tramos ? (tramo ? `Tramo ${tramo}` : '') : cero ? verCero(cero) : '';
  const frase = tramos ? 'Ningún tramo activo' : 'Ningún equipo trabajó en estas fechas';
  // Línea apagada: no trabajó ningún CERO ni hay tramos activos
  const apagada = !!linea && !!mom && !mom.ceros.some((c) => c.activoEnPeriodo) && !(lineaArbol?.tramos ?? []).some((t) => t.activo);
  const corta = apagada ? 'Apagada' : 'Sin equipos';
  const sinElegir = sinAuto && !elegido;
  const etiqueta = elegido || (todas || sinElegir ? 'Elige equipo' : sinActivos ? corta : '—');
  const tipoVista = busca ? tipoP : equipo;
  const titulo = tramos ? 'Tramos de la línea' : linea ? `CEROS de la Línea ${linea} · caja` : 'CEROS del banco';

  return (
    <div className={styles.dbper} data-testid="caja-equipo" data-curso={curso ? '1' : undefined} title={partes.join(' › ')}>
      <div className={styles.rt} aria-label={`Ruta: ${partes.join(', ')}`}>
        {partes.map((t, k) => (
          <Fragment key={k}>
            {k > 0 && <b className={styles.sp}>›</b>}
            {k === 0 ? (
              <button ref={btnCal} type="button" className={styles.fbtn} data-fechas="1" aria-haspopup="dialog" aria-expanded={!!cal} aria-label={`Fechas: ${curso ? textoCurso(curso) : t}`} aria-disabled={!!curso} tabIndex={curso ? -1 : undefined} onClick={curso ? undefined : alternarCal}>
                <svg width="15" height="15" viewBox="0 0 16 16" aria-hidden="true">
                  <rect x="1.5" y="2.5" width="13" height="12" rx="1.5" fill="none" stroke="currentColor" />
                  <path d="M1.5 6h13M5 1v3M11 1v3" stroke="currentColor" />
                </svg>
                <span>{curso ? textoCurso(curso) : t}</span>
              </button>
            ) : k === 1 && linea ? (
              <SelectorTexto texto={t} rotulo="Línea" elegida={String(linea)} opciones={listaLineas} onElegir={(c) => irA({ linea: Number(c) })} />
            ) : (
              <span>{t}</span>
            )}
          </Fragment>
        ))}
        {todas && (
          <>
            <b className={styles.sp}>›</b>
            {listaLineas.length ? <SelectorTexto texto="Línea" rotulo="Línea" elegida={null} opciones={listaLineas} onElegir={(c) => irA({ linea: Number(c) })} /> : <span className={styles.hueco} aria-hidden="true" />}
          </>
        )}
      </div>
      {cal && (
        <div className={estilosPantallas.calFlota} style={posCal ? { left: posCal.left, top: posCal.top } : { left: 0, top: 0, visibility: 'hidden' }}>
          <CalendarioArbol
            anio={cal.anio}
            mes={cal.mes}
            rango={rango}
            hoy={diaColombia(new Date().toISOString())}
            tope={topeFechas(diaColombia(new Date().toISOString()))}
            maxDias={permiteLargo ? MAX_DIAS_LARGO : MAX_DIAS_COMUN}
            onMes={(anio, mes) => setCal({ anio, mes })}
            onCurso={setCurso}
            onElegir={setRangoLocal}
            onCerrar={(volver) => {
              setCal(null);
              if (volver) btnCal.current?.focus();
            }}
          />
        </div>
      )}
      {(
        <>
          <b className={styles.sp}>›</b>
          <div className={styles.cerow} data-dashlista="1">
            <button
              ref={btn}
              type="button"
              className={styles.cbtn}
              aria-haspopup="dialog"
              aria-expanded={abierta}
              title={sinActivos && !elegido && !sinElegir ? frase : undefined}
              aria-label={(todas || sinElegir) && !elegido ? 'Elige equipo' : sinActivos && !elegido ? frase : `${NOMBRE_EQUIPO[equipo]} elegido: ${etiqueta}`}
              data-abrir="1"
              onClick={() => {
                if (!todas) setTipoP(equipo);
                setAbierta((a) => !a);
              }}
            >
              {etiqueta}{!tramos && marcaM(cero) && <span className={styles.motM}>{marcaM(cero)}</span>} <i>▼</i>
            </button>
            {abierta && (
              <div
                ref={lista}
                className={styles.lista}
                role="dialog"
                aria-label="Elegir equipo"
                onKeyDown={mover}
                style={pos ? { left: pos.left, top: pos.top, maxHeight: pos.maxH } : { left: 0, top: 0, visibility: 'hidden' }}
              >
                {(linea || busca) && (
                  <div className={styles.tipos} role="group" aria-label="Tipo de equipo">
                    {TIPOS.map((t) => (
                      <button
                        key={t}
                        type="button"
                        aria-pressed={tipoVista === t}
                        onClick={() => {
                          setTipoP(t);
                          if (busca) {
                            setError(null);
                            cancelar();
                          } else if (equipo !== t) elegirEquipo(t);
                        }}
                      >
                        {NOMBRE_EQUIPO[t]}
                      </button>
                    ))}
                  </div>
                )}
                {busca && (
                  <div className={styles.pbus}>
                    {tipoP === 'CEROS' ? (
                      <span className={`${styles.pcaja} ${styles.pmarca}`} aria-hidden="true">Línea</span>
                    ) : (
                      <select
                        className={styles.pcaja}
                        aria-label="Línea"
                        value={lineaT}
                        onChange={(e) => {
                          setLineaT(e.target.value);
                          setError(null);
                        }}
                      >
                        <option value="">Línea</option>
                        {(arbol?.lineas ?? []).map((l) => (
                          <option key={l.numero} value={l.numero}>{l.numero}</option>
                        ))}
                      </select>
                    )}
                    <div className={`${styles.pcaja} ${styles.pbusca}`}>
                      <input
                        key={tipoP}
                        type="text"
                        inputMode="numeric"
                        placeholder={tipoP === 'CEROS' ? 'N.º del CERO' : 'Digita el tramo'}
                        aria-label={tipoP === 'CEROS' ? 'Digita el CERO' : 'Digita el tramo'}
                        value={tipoP === 'CEROS' ? txtCero : txtTramo}
                        onChange={(e) => {
                          (tipoP === 'CEROS' ? setTxtCero : setTxtTramo)(e.target.value);
                          setError(null);
                        }}
                        readOnly={tipoP === 'CEROS' && consultando}
                        onKeyDown={(e) => e.key === 'Enter' && (tipoP === 'CEROS' ? void enviarCero() : enviarTramo())}
                      />
                      <button
                        type="button"
                        aria-label="Buscar"
                        disabled={consultando || (tipoP === 'CEROS' ? !txtCero.trim() : !lineaT || !txtTramo.trim())}
                        onClick={() => (tipoP === 'CEROS' ? void enviarCero() : enviarTramo())}
                      >
                        <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
                          <circle cx="7" cy="7" r="4.5" fill="none" stroke="currentColor" strokeWidth="1.6" />
                          <path d="M10.5 10.5 14 14" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
                        </svg>
                      </button>
                    </div>
                  </div>
                )}
                {busca && error && <p className={styles.perr} role="alert">{error}</p>}
                {!busca && (
                  <div className={`${styles.pcaja} ${styles.pbusca} ${styles.pbuscaUna}`}>
                    <input
                      key={tipoVista}
                      type="text"
                      inputMode="numeric"
                      placeholder="Buscar equipo"
                      aria-label={tipoVista === 'CEROS' ? 'Buscar CERO' : 'Buscar tramo'}
                      value={tipoVista === 'CEROS' ? txtCero : txtTramo}
                      onChange={(e) => {
                        (tipoVista === 'CEROS' ? setTxtCero : setTxtTramo)(e.target.value);
                        setError(null);
                      }}
                      readOnly={tipoVista === 'CEROS' && consultando}
                      onKeyDown={(e) => e.key === 'Enter' && (tipoVista === 'CEROS' ? void enviarCero() : enviarTramo(String(linea ?? ''), txtTramo))}
                    />
                    <button
                      type="button"
                      aria-label="Buscar"
                      disabled={consultando || !(tipoVista === 'CEROS' ? txtCero : txtTramo).trim()}
                      onClick={() => (tipoVista === 'CEROS' ? void enviarCero() : enviarTramo(String(linea ?? ''), txtTramo))}
                    >
                      <svg width="16" height="16" viewBox="0 0 16 16" aria-hidden="true">
                        <circle cx="7" cy="7" r="4.5" fill="none" stroke="currentColor" strokeWidth="1.6" />
                        <path d="M10.5 10.5 14 14" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" />
                      </svg>
                    </button>
                  </div>
                )}
                {!busca && error && <p className={styles.perr} role="alert">{error}</p>}
                {!busca && <ul role="listbox" aria-label={titulo}>
                  <li className={styles.lh} role="presentation">{titulo}</li>
                  {opciones.map((o) => (
                    <li key={o.clave} role="presentation">
                      <button
                        type="button"
                        className={styles.opc}
                        role="option"
                        aria-selected={o.elegida}
                        disabled={!o.activo}
                        aria-disabled={!o.activo}
                        onClick={() => {
                          o.elegir();
                          cerrar();
                          btn.current?.focus();
                        }}
                      >
                        <b>{o.caja}</b>
                        <span>{o.texto}</span>
                        {marcaM(o.clave) && <i className={styles.motM}>{marcaM(o.clave)}</i>}
                        {!o.activo && <em>sin trabajo</em>}
                      </button>
                    </li>
                  ))}
                </ul>}
              </div>
            )}
          </div>
        </>
      )}
    </div>
  );
}
