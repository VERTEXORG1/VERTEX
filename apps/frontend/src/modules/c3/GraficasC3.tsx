import { usePermisos } from '../auth/permisos';
import { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import type { Ambito, Agregacion, ObjetosGraficas, SeriesGraficas, VariableId, VistaGuardada, VistaJson } from '../../contracts/graficas';
import { BotonReintentar } from '../dashboard/BotonReintentar';
import { useBackend } from '../dashboard/useBackend';
import type { BackendState } from '../dashboard/useBackend';
import { useTema } from '../consola/tema';
import { fechaHoraColombia } from '../consola/fechaColombia';
import { COLORES_CLARO, COLORES_OSCURO, GAGR, GAMB, GC, GG, GOPN, GV, GVI, PEND, avisoPeriodo } from './graficas/datosGraficas';
import { borrarVista, fetchObjetos, fetchSeries, fetchVistas, guardarVista } from './graficas/graficas.service';
import { construirSeries, estadisticas, fxA, gCSV, gChart, gDM, gLect, gT, nombreArchivo, rangoT, svgExportable } from './graficas/graficasSvg';
import { conM, useMotores } from './motores';
import { useSeleccion } from './seleccion';
import './graficas/graficas.css';

type Eje = Partial<Record<VariableId, 'I' | 'D'>>;
interface Bandas { lote: boolean; paro: boolean; corte: boolean }

/** Estado de la pestaña (S.gr del boceto); obj/desde/hasta en null = los valores por defecto (objeto inicial y mes con datos) */
interface Estado {
  v: VariableId[];
  amb: Ambito;
  obj: string | null;
  desde: string | null;
  hasta: string | null;
  agr: Agregacion;
  doble: boolean;
  eje: Eje;
  bandas: Bandas;
  cruce: string | null;
}
const INICIAL: Estado = { v: ['corr', 'temp'], amb: 'C', obj: null, desde: null, hasta: null, agr: 'h', doble: true, eje: { corr: 'I', temp: 'D' }, bandas: { lote: true, paro: true, corte: true }, cruce: 'ct' };

interface Ctx {
  objetos: BackendState<ObjetosGraficas>;
  mes: { desde: string; hasta: string } | null;
  e: Estado & { obj: string; desde: string; hasta: string };
  col: string[];
  periodoValido: boolean;
  series: BackendState<SeriesGraficas> | null;
  aplicables: VariableId[];
  vistas: VistaGuardada[];
  aviso: string | null;
  elegirVar: (id: VariableId) => void;
  quitarVar: (id: VariableId) => void;
  setAmb: (a: Ambito) => void;
  set: (p: Partial<Estado>) => void;
  alternarEje: (id: VariableId) => void;
  aplicarCruce: (id: string) => void;
  guardar: (nombre: string) => Promise<boolean>;
  abrir: (w: VistaGuardada) => void;
  borrar: (w: VistaGuardada) => Promise<void>;
  avisar: (t: string) => void;
}
const GCtx = createContext<Ctx | null>(null);
function useG(): Ctx {
  const v = useContext(GCtx);
  if (!v) throw new Error('GraficasProvider ausente');
  return v;
}

const enMes = (f: string, m: { desde: string; hasta: string }) => /^\d{4}-\d{2}-\d{2}$/.test(f) && f >= m.desde && f <= m.hasta;

/** Estado compartido entre la columna izquierda (catálogo) y el centro; solo pide datos cuando la pestaña está activa */
export function GraficasProvider({ activo, children }: { activo: boolean; children: ReactNode }) {
  const { seleccion } = useSeleccion();
  const claro = useTema() === 'claro';
  const objetos = useBackend(activo ? 'graf|objetos' : null, (s) => fetchObjetos(s));
  const vistasEst = useBackend(activo ? 'graf|vistas' : null, (s) => fetchVistas(s));
  const [est, setEst] = useState<Estado>(INICIAL);
  const [vistas, setVistas] = useState<VistaGuardada[]>([]);
  const [aviso, setAviso] = useState<string | null>(null);
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null);
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current); }, []);
  useEffect(() => { if (vistasEst.status === 'data') setVistas(vistasEst.data); }, [vistasEst]);
  const avisar = useCallback((t: string) => {
    setAviso(t);
    if (timer.current) clearTimeout(timer.current);
    timer.current = setTimeout(() => setAviso(null), 4000);
  }, []);

  const datos = objetos.status === 'data' ? objetos.data : null;
  const mes = datos && datos.mes.desde ? datos.mes : null;
  const codigos = (a: Ambito): string[] => datos?.objetos[a].map((o) => o.codigo) ?? [];
  /** Primer objeto del ámbito; con ámbito CERO y un CERO elegido en el árbol, ese CERO */
  const objetoInicial = (a: Ambito): string => {
    const l = codigos(a);
    if (a === 'C' && seleccion.cero && l.includes(seleccion.cero)) return seleccion.cero;
    return l[0] ?? '';
  };
  const e = { ...est, obj: est.obj ?? objetoInicial(est.amb), desde: est.desde ?? mes?.desde ?? '', hasta: est.hasta ?? mes?.hasta ?? '' };
  const periodoValido = !!mes && enMes(e.desde, mes) && enMes(e.hasta, mes) && e.desde <= e.hasta;
  const col = claro ? COLORES_CLARO : COLORES_OSCURO;
  const aplicables = e.v.filter((id) => GVI[id].amb.includes(e.amb));
  const hayDatos = !!datos && !!e.obj && periodoValido && aplicables.length > 0;
  const series = useBackend(
    hayDatos ? `graf|s|${e.amb}|${e.obj}|${aplicables.join(',')}|${e.desde}|${e.hasta}|${e.agr}` : null,
    (s) => fetchSeries({ amb: e.amb, obj: e.obj, vars: aplicables, desde: e.desde, hasta: e.hasta, agr: e.agr }, s),
  );

  const set = useCallback((p: Partial<Estado>) => setEst((a) => ({ ...a, ...p })), []);
  const elegirVar = (id: VariableId) => {
    const i = est.v.indexOf(id);
    if (i >= 0) {
      if (est.v.length <= 2) return avisar('Mínimo 2 variables para cruzar.');
      return set({ v: est.v.filter((x) => x !== id), cruce: null });
    }
    if (est.v.length >= 4) return avisar('Máximo 4 variables: quita una primero.');
    set({ v: [...est.v, id], eje: est.eje[id] ? est.eje : { ...est.eje, [id]: est.v.length === 0 ? 'I' : 'D' }, cruce: null });
  };
  const quitarVar = (id: VariableId) => {
    if (est.v.length <= 2) return avisar('Mínimo 2 variables para cruzar.');
    set({ v: est.v.filter((x) => x !== id), cruce: null });
  };
  const setAmb = (a: Ambito) => set({ amb: a, obj: null });
  const alternarEje = (id: VariableId) => set({ eje: { ...est.eje, [id]: (est.eje[id] || 'I') === 'I' ? 'D' : 'I' } });
  /** gAplicar del boceto: variables, ámbito, objeto, agregación (y eje/doble de una vista); eje por defecto I/D por posición */
  const aplicarJ = (j: Partial<VistaJson> & Pick<VistaJson, 'v' | 'amb' | 'obj' | 'agr'>, extra: Partial<Estado> = {}) => {
    const eje: Eje = { ...(j.eje || {}) };
    j.v.forEach((id, i) => { if (!eje[id]) eje[id] = i ? 'D' : 'I'; });
    const existe = codigos(j.amb).includes(j.obj);
    const obj = existe ? j.obj : (j.amb === 'C' && seleccion.cero && codigos('C').includes(seleccion.cero) ? seleccion.cero : (codigos(j.amb)[0] ?? j.obj));
    setEst((a) => ({ ...a, v: [...j.v], amb: j.amb, obj, agr: j.agr, doble: j.doble ?? a.doble, eje, ...extra }));
  };
  const aplicarCruce = (id: string) => {
    const c = GC.find((x) => x[0] === id);
    if (c) aplicarJ({ v: c[2], amb: c[3], obj: c[4], agr: c[5] }, { cruce: c[0] });
  };
  const guardar = async (nombre: string): Promise<boolean> => {
    const nom = nombre.trim();
    if (!nom) { avisar('Escribe un nombre para la vista.'); return false; }
    const j: VistaJson = { v: [...est.v], amb: est.amb, obj: e.obj, agr: est.agr, doble: est.doble, eje: Object.fromEntries(est.v.map((id) => [id, est.eje[id] || 'I'])) as Eje };
    const existia = vistas.some((w) => w.nombre.toLowerCase() === nom.toLowerCase());
    try {
      const w = await guardarVista({ nombre: nom, j, desde: e.desde, hasta: e.hasta });
      setVistas((l) => [w, ...l.filter((x) => x.id !== w.id && x.nombre.toLowerCase() !== nom.toLowerCase())]);
      avisar(`Vista «${nom}» ${existia ? 'reemplazada' : 'guardada'}.`);
      return true;
    } catch (err) {
      avisar(err instanceof Error ? err.message : 'No se pudo guardar la vista');
      return false;
    }
  };
  const abrir = (w: VistaGuardada) => {
    const dentro = !!w.desde && !!w.hasta && !!mes && enMes(w.desde, mes) && enMes(w.hasta, mes);
    aplicarJ(w.j, { desde: dentro ? w.desde : null, hasta: dentro ? w.hasta : null, cruce: null });
    avisar(`Vista «${w.nombre}» abierta.`);
  };
  const borrar = async (w: VistaGuardada) => {
    try {
      await borrarVista(w.id);
      setVistas((l) => l.filter((x) => x.id !== w.id));
      avisar(`Vista «${w.nombre}» borrada.`);
    } catch (err) {
      avisar(err instanceof Error ? err.message : 'No se pudo borrar la vista');
    }
  };

  const valor: Ctx = { objetos, mes, e, col, periodoValido, series: hayDatos ? series : null, aplicables, vistas, aviso, elegirVar, quitarVar, setAmb, set, alternarEje, aplicarCruce, guardar, abrir, borrar, avisar };
  return <GCtx.Provider value={valor}>{children}</GCtx.Provider>;
}

/** Columna izquierda de la pestaña: catálogo de variables (gCol del boceto) */
export function GraficasCol() {
  const { e, col, elegirVar } = useG();
  return (
    <div className="vxGraf" data-testid="graf-catalogo">
      <div className="th"><span>Variables · {e.v.length} de 2–4</span><span>{GAMB[e.amb]}</span></div>
      <div className="gcat">
        {GG.map(([g, n]) => {
          const vs = GV.filter((v) => v.g === g);
          return (
            <div key={g}>
              <div className="gg"><span>{n}</span><span>{vs.filter((v) => v.amb.includes(e.amb)).length}/{vs.length}</span></div>
              {vs.map((v) => {
                const on = e.v.includes(v.id);
                const na = !v.amb.includes(e.amb);
                return (
                  <button
                    key={v.id}
                    type="button"
                    className={on ? 'on' : ''}
                    data-gv={v.id}
                    disabled={na && !on}
                    style={{ ['--c' as string]: on ? col[e.v.indexOf(v.id)] : 'var(--dat)' }}
                    title={`${v.n} · ${v.col} · ${v.u} · ${GOPN[v.a]}${v.est ? ' · estimada' : ''}${na ? ` · no aplica en ${GAMB[e.amb]}` : ''}`}
                    onClick={() => elegirVar(v.id)}
                  >
                    <i /><span>{v.n}</span><em>{v.u}</em><code>{v.col}</code>
                  </button>
                );
              })}
            </div>
          );
        })}
      </div>
    </div>
  );
}

function descargar(nombre: string, tipo: string, txt: string) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([txt], { type: tipo }));
  a.download = nombre;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 500);
}

/** Centro de la pestaña «Gráficas» (boceto C3 `vistaGraf`) con series de la base */
export function GraficasC3() {
  const g = useG();
  const edita = usePermisos().editar('GRAFICAS');
  useMotores();
  const { e, mes, objetos, col, series, vistas, aviso } = g;
  const [nom, setNom] = useState('');
  const datos = objetos.status === 'data' ? objetos.data : null;
  const lista = datos ? datos.objetos[e.amb].map((o) => o.codigo) : [];
  if (e.obj && !lista.includes(e.obj)) lista.unshift(e.obj);
  const resp = series?.status === 'data' ? series.data : null;
  const ser = construirSeries(resp, e.v, e.amb, col);
  const gref = useRef<HTMLDivElement>(null);

  const exportarCsv = () => {
    if (!resp || !ser.length) return g.avisar('Nada que exportar en este ámbito.');
    descargar(`vertex_graficas_${nombreArchivo(e.obj, e.desde, e.hasta, e.agr)}.csv`, 'text/csv;charset=utf-8', gCSV(ser));
  };
  const exportarSvg = () => {
    const sv = gref.current?.querySelector('#gSvg') as SVGElement | null;
    if (!sv) return g.avisar('Nada que exportar en este ámbito.');
    const cs = getComputedStyle(gref.current!);
    descargar(`vertex_graficas_${nombreArchivo(e.obj, e.desde, e.hasta, e.agr)}.svg`, 'image/svg+xml', svgExportable(sv, (k) => cs.getPropertyValue(k).trim()));
  };

  if (objetos.status === 'error') {
    return (
      <div className="vxGraf" data-testid="pestana-contenido">
        <p className="nota" role="alert">{objetos.message} {objetos.reintentar && <BotonReintentar onClick={objetos.reintentar} />}</p>
      </div>
    );
  }
  if (!datos) return <div className="vxGraf" data-testid="pestana-contenido"><p className="nota">Cargando…</p></div>;
  if (!mes) return <div className="vxGraf" data-testid="pestana-contenido"><p className="nota">Sin lecturas en la base: aún no hay mes con datos para graficar.</p></div>;

  const stats = estadisticas(ser);
  const [t0, t1, st] = resp ? rangoT(resp) : [0, 0, 0];
  const cr = GC.find((c) => c[0] === e.cruce);
  const na = (id: VariableId) => !GVI[id].amb.includes(e.amb) || !!resp?.noAplican.includes(id);
  const cargando = series && (series.status === 'loading' || series.status === 'idle');
  const html = resp && ser.length ? gChart(ser, resp, { doble: e.doble, eje: e.eje, bandas: e.bandas, amb: e.amb }) : '';

  return (
    <div className="vxGraf" data-testid="pestana-contenido">
      <section className="plano" data-pend={PEND}>
        <div className="gx">
          <div className="gbar">
            <label>Ámbito</label>
            <div className="seg">
              {(Object.entries(GAMB) as [Ambito, string][]).map(([k, n]) => (
                <button key={k} type="button" className={e.amb === k ? 'on' : ''} data-gamb={k} onClick={() => g.setAmb(k)}>{n}</button>
              ))}
            </div>
            <select className="inp" id="gObj" aria-label="Objeto del ámbito" value={e.obj} onChange={(ev) => g.set({ obj: ev.target.value })}>
              {lista.map((o) => <option key={o} value={o}>{o}{e.amb === 'C' ? conM(o) : ''}</option>)}
            </select>
            <div className="gper">
              <label htmlFor="gDesde">Desde</label>
              <input type="date" id="gDesde" min={mes.desde} max={mes.hasta} value={e.desde} onChange={(ev) => g.set({ desde: ev.target.value })} />
              <span>→</span>
              <label htmlFor="gHasta">Hasta</label>
              <input type="date" id="gHasta" min={mes.desde} max={mes.hasta} value={e.hasta} onChange={(ev) => g.set({ hasta: ev.target.value })} />
            </div>
            <label>Agregación</label>
            <div className="seg">
              {(Object.entries(GAGR) as [Agregacion, string][]).map(([k, n]) => (
                <button key={k} type="button" className={e.agr === k ? 'on' : ''} data-gagr={k} onClick={() => g.set({ agr: k })}>{n}</button>
              ))}
            </div>
            <button type="button" className={`tgl ${e.doble ? 'on' : ''}`} data-gdoble="1" title="Encendido: eje izquierdo y derecho con sus unidades. Apagado: cada variable en % de su propio rango" onClick={() => g.set({ doble: !e.doble })}>Eje doble</button>
          </div>
          <div className="gchips">
            {e.v.map((id, i) => {
              const v = GVI[id];
              return (
                <span key={id} className={`gchip ${na(id) ? 'na' : ''}`} style={{ ['--c' as string]: col[i] }}>
                  <b>{v.n}</b><em>{v.u}</em><code>{v.col}</code>
                  {v.est && <span className="chip w">estimada</span>}
                  {na(id) && <span className="chip w">no aplica en {GAMB[e.amb]}</span>}
                  {e.doble && !na(id) && <button type="button" data-geje={id} title="Cambiar de eje" onClick={() => g.alternarEje(id)}>{(e.eje[id] || 'I') === 'I' ? '◧ Izq' : 'Der ◨'}</button>}
                  <button type="button" data-gquita={id} aria-label={`Quitar ${v.n}`} onClick={() => g.quitarVar(id)}>×</button>
                </span>
              );
            })}
            <span className="gnota">Agrega o quita variables en la columna izquierda (2–4).</span>
          </div>
          <div className="ggrid">
            <div>
              <div className="pl">
                <div className="gcab">
                  <b>{e.obj} · {resp ? `${gT(t0).slice(0, 5)} → ${gT(t1)}` : `${gDM(e.desde)} → ${gDM(e.hasta)}`} · {GAGR[e.agr]}</b>
                  <span className="gnota">Bandas</span>
                  {([['lote', 'Lotes'], ['paro', 'Paros'], ['corte', 'Cortes']] as const).map(([k, n]) => (
                    <button key={k} type="button" className={`tgl ${e.bandas[k] ? 'on' : ''}`} data-gbanda={k} disabled={k === 'lote' && !'LP'.includes(e.amb)} title={k === 'lote' && !'LP'.includes(e.amb) ? 'Los lotes son de línea o planta' : undefined} onClick={() => g.set({ bandas: { ...e.bandas, [k]: !e.bandas[k] } })}>{n}</button>
                  ))}
                  <button type="button" className="btn" data-gexp="csv" onClick={exportarCsv}>Exportar CSV</button>
                  <button type="button" className="btn" data-gexp="svg" onClick={exportarSvg}>Exportar SVG</button>
                </div>
                <div ref={gref}>
                  {!g.periodoValido ? (
                    <p className="nota" role="alert">El período debe estar dentro del mes con datos ({gDM(mes.desde)} → {gDM(mes.hasta)}) y «Desde» no puede ser posterior a «Hasta».</p>
                  ) : g.aplicables.length === 0 ? (
                    <p className="nota">Ninguna variable elegida aplica en este ámbito.</p>
                  ) : series?.status === 'error' ? (
                    <p className="nota" role="alert">{series.message} {series.reintentar && <BotonReintentar onClick={series.reintentar} />}</p>
                  ) : cargando || !resp ? (
                    <p className="nota">Cargando…</p>
                  ) : ser.length ? (
                    <div dangerouslySetInnerHTML={{ __html: html }} />
                  ) : (
                    <p className="nota">Ninguna variable elegida aplica en este ámbito.</p>
                  )}
                </div>
                {cr && <p className="glect"><i>Qué buscar · {cr[1]}:</i> {cr[6]}</p>}
                <p className="glect" dangerouslySetInnerHTML={{ __html: gLect(ser, st) }} />
                {resp?.nota && <p className="nota">{resp.nota}</p>}
              </div>
              <div className="lista gtab" style={{ padding: '4px 8px' }}>
                <table className="tabla">
                  <thead><tr><th>Variable · Tabla.columna</th><th>Agregación</th><th className="r">Mín</th><th className="r">Prom</th><th className="r">Máx</th><th>Unidad</th><th className="r">Puntos</th></tr></thead>
                  <tbody>
                    {stats.map(({ s, n, min, prom, max }) => (
                      <tr key={s.v.id}>
                        <td className="f"><span className="dot" style={{ ['--c' as string]: s.c }} />{s.v.n}{s.v.est && <> <span className="chip w">estimada</span></>}<br /><code>{s.v.col}</code></td>
                        <td>{GOPN[s.v.a]} · {GAMB[e.amb]}</td>
                        <td className="r">{min == null ? '—' : fxA(min)}</td>
                        <td className="r">{prom == null ? '—' : fxA(prom)}</td>
                        <td className="r">{max == null ? '—' : fxA(max)}</td>
                        <td>{s.v.u}</td>
                        <td className="r">{n}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
              <p className="nota">{avisoPeriodo(gDM(mes.desde), gDM(mes.hasta))}</p>
            </div>
            <div className="gside">
              <div className="pl">
                <div className="plt"><span>Cruces sugeridos</span><span>{GC.length}</span></div>
                <div className="gcr">
                  {GC.map((c) => (
                    <button key={c[0]} type="button" className={e.cruce === c[0] ? 'on' : ''} data-gcruce={c[0]} onClick={() => g.aplicarCruce(c[0])}>
                      {c[1]}<small>{c[2].map((id) => GVI[id].col).join(' × ')}</small>
                    </button>
                  ))}
                </div>
              </div>
              <div className="pl gvis">
                <div className="plt"><span>Vistas guardadas</span><span>GraficasGuardadas</span></div>
                {edita && <div className="row">
                  <input className="inp" id="gNom" maxLength={100} placeholder="Nombre de la vista" value={nom} onChange={(ev) => setNom(ev.target.value)} />
                  <button type="button" className="btn pri" data-gguardar="1" onClick={() => { void g.guardar(nom).then((ok) => { if (ok) setNom(''); }); }}>Guardar vista</button>
                </div>}
                <p className="nota"><code>GraficasGuardadas.nombre · variables_json · rango_desde · rango_hasta</code> · único por usuario y nombre</p>
                <table className="tabla">
                  <thead><tr><th>Nombre</th><th>Rango</th><th /></tr></thead>
                  <tbody>
                    {vistas.length === 0 ? (
                      <tr><td colSpan={3} className="f" style={{ color: 'var(--mute)' }}>Sin vistas guardadas.</td></tr>
                    ) : vistas.map((w) => (
                      <tr key={w.id} data-vista={w.id}>
                        <td className="f" title={JSON.stringify(w.j)}><b>{w.nombre}</b><br /><small style={{ color: 'var(--mute)' }}>{w.j.v.map((id) => GVI[id]?.n ?? id).join(' · ')} · {GAMB[w.j.amb]} {w.j.obj}</small></td>
                        <td>{w.desde && w.hasta ? `${gDM(w.desde)}→${gDM(w.hasta)}` : 'mes en curso'}<br /><small style={{ color: 'var(--dim)' }}>{fechaHoraColombia(w.creada)}</small></td>
                        <td className="r"><button type="button" className="btn" data-gabrir={w.id} onClick={() => g.abrir(w)}>Abrir</button>{edita && <> <button type="button" className="btn dan" data-gborrar={w.id} aria-label={`Borrar ${w.nombre}`} onClick={() => { void g.borrar(w); }}>×</button></>}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          </div>
        </div>
      </section>
      {aviso && <div className="gtoast" role="status">{aviso}</div>}
    </div>
  );
}

