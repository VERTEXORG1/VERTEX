import { useEffect, useState } from 'react';
import { nombreMes } from '../../consola/espacio/formato';
import { fechaHoraColombia } from '../../consola/fechaColombia';
import { useBackend } from '../../dashboard/useBackend';
import { descargar } from '../../consola/espacio/espacio.service';
import { fetchCompilaciones, fetchGraficaSvg } from './pantallaAdmin.service';
import s from './cierres.module.css';

interface Sel { mes: string; linea: number }

/** Gráfica guardada del mes: lista de meses y líneas a la izquierda, la gráfica de la línea elegida a la derecha */
export function GraficasMes() {
  const comp = useBackend('adm|compilaciones', () => fetchCompilaciones());
  const [sel, setSel] = useState<Sel | null>(null);
  const [abiertos, setAbiertos] = useState<Record<string, boolean>>({});
  const [url, setUrl] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [cargando, setCargando] = useState(false);
  const [aviso, setAviso] = useState<string | null>(null);
  const meses = comp.status === 'data' ? [...comp.data].filter((m) => m.lineasConGrafica.length > 0).sort((x, y) => (x.mes < y.mes ? 1 : -1)) : [];

  useEffect(() => {
    if (sel || meses.length === 0) return;
    setSel({ mes: meses[0].mes, linea: meses[0].lineasConGrafica[0] });
  });

  useEffect(() => {
    if (!sel) return;
    let vivo = true;
    let blobUrl: string | null = null;
    setCargando(true);
    setError(null);
    fetchGraficaSvg(sel.mes, sel.linea).then((b) => {
      if (!vivo) return;
      blobUrl = URL.createObjectURL(b);
      setUrl(blobUrl);
    }).catch((e) => { if (vivo) { setUrl(null); setError(e instanceof Error ? e.message : 'No se pudo cargar la gráfica.'); } })
      .finally(() => { if (vivo) setCargando(false); });
    return () => { vivo = false; if (blobUrl) URL.revokeObjectURL(blobUrl); };
  }, [sel]);

  const bajar = (tipo: 'grafica.svg' | 'datos.csv') => {
    if (!sel) return;
    setAviso(null);
    descargar(sel.mes, sel.linea, tipo).catch((e) => setAviso(e instanceof Error ? e.message : 'No se pudo descargar.'));
  };

  if (comp.status !== 'data') {
    return <p className={s.nota} role="status">{comp.status === 'error' ? comp.message : 'Cargando…'}</p>;
  }
  if (meses.length === 0) return <p className={s.nota}>Sin compilaciones todavía.</p>;

  return (
    <div className={s.gm}>
      <div className={s.gmLista} aria-label="Meses con gráfica guardada">
        {meses.map((m, i) => {
          const abierto = abiertos[m.mes] ?? i === 0;
          return (
            <div key={m.mes} className={s.gmMes}>
              <button type="button" className={s.gmCab} aria-expanded={abierto} onClick={() => setAbiertos((o) => ({ ...o, [m.mes]: !abierto }))}>
                <span>{abierto ? '▾' : '▸'} {nombreMes(m.mes)} · {m.estado === 'COMPILADO' ? 'compilado' : m.estado.toLowerCase()}</span>
                <small>{fechaHoraColombia(m.compiladoUtc)}</small>
              </button>
              {abierto && m.lineasConGrafica.map((l) => (
                <button
                  key={l}
                  type="button"
                  className={`${s.gmLinea} ${sel?.mes === m.mes && sel.linea === l ? s.gmOn : ''}`}
                  onClick={() => setSel({ mes: m.mes, linea: l })}
                >
                  Línea {l}
                </button>
              ))}
            </div>
          );
        })}
      </div>
      <div className={s.gmGraf}>
        {sel && (
          <div className={s.gmBar}>
            <b>{nombreMes(sel.mes)} · Línea {sel.linea}</b>
            <button type="button" className={s.btn} onClick={() => bajar('grafica.svg')}>Descargar SVG</button>
            <button type="button" className={s.btn} onClick={() => bajar('datos.csv')}>Descargar CSV</button>
          </div>
        )}
        {aviso && <p className={s.err} role="alert">{aviso}</p>}
        {error ? <p className={s.err} role="alert">{error}</p> : cargando && !url ? <p className={s.nota}>Cargando…</p> : url && <img className={s.gmImg} src={url} alt={`Gráfica de la línea ${sel?.linea} de ${sel ? nombreMes(sel.mes) : ''}`} />}
      </div>
    </div>
  );
}
