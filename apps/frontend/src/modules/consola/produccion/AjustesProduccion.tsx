import { useEffect, useState } from 'react';
import { DialogoClave } from './DialogoClave';
import { fmt } from './formato';
import { cambiarAjuste, leerAjustes } from './produccion.service';
import type { Ajuste } from './produccion.service';
import styles from './produccion.module.css';

const NOMBRE: Record<string, string> = {
  PROD_ESPERA_PAQUETE_MIN: 'Espera del primer paquete (min)',
  PROD_HUECO_MAX_MIN: 'Tope entre lecturas para horas y A·h (min)',
  PROD_FORMATO_TOLERANCIA_PCT: 'Tolerancia de la huella del formato (± %)',
  PROD_FORMATO_PAQUETES: 'Paquetes seguidos fuera de la huella',
};

/** Umbrales del Programa de producción: solo el administrador, con clave */
export function AjustesProduccion({ onCerrar, onGuardado }: { onCerrar: () => void; onGuardado: (m: string) => void }) {
  const [ajustes, setAjustes] = useState<Ajuste[] | null>(null);
  const [valores, setValores] = useState<Record<string, string>>({});
  const [error, setError] = useState('');
  const [pedir, setPedir] = useState(false);

  useEffect(() => {
    let vivo = true;
    leerAjustes()
      .then((r) => {
        if (!vivo) return;
        setAjustes(r.ajustes);
        setValores(Object.fromEntries(r.ajustes.map((a) => [a.clave, a.valor])));
      })
      .catch((e: unknown) => vivo && setError(e instanceof Error ? e.message : 'No se pudieron leer los ajustes.'));
    return () => {
      vivo = false;
    };
  }, []);

  const cambiados = (ajustes ?? []).filter((a) => valores[a.clave] !== a.valor);

  const guardar = async (clave: string) => {
    for (const a of cambiados) await cambiarAjuste(a.clave, valores[a.clave], clave);
    setPedir(false);
    onGuardado(`${cambiados.length} ${cambiados.length === 1 ? 'ajuste guardado' : 'ajustes guardados'}.`);
  };

  if (pedir)
    return (
      <DialogoClave
        titulo="Guardar ajustes de producción"
        subtitulo={cambiados.map((a) => `${NOMBRE[a.clave] ?? a.clave}: ${a.valor} → ${valores[a.clave]}`).join(' · ')}
        conNota={false}
        textoBoton="Guardar"
        onConfirmar={guardar}
        onCerrar={() => setPedir(false)}
      />
    );

  return (
    <div className={styles.capa} onMouseDown={(e) => e.target === e.currentTarget && onCerrar()}>
      <div className={styles.box} role="dialog" aria-modal="true" aria-label="Ajustes de producción">
        <b>Ajustes de producción</b>
        <div className={styles.sub} style={{ margin: '4px 0 0' }}>
          Solo el administrador. Se pide la clave al guardar.
        </div>
        {!ajustes && <div className={error ? styles.err : styles.vacio}>{error || 'Cargando…'}</div>}
        {ajustes?.map((a) => (
          <label key={a.clave} className={styles.ajuste}>
            <span>{NOMBRE[a.clave] ?? a.clave}</span>
            <input
              type="text"
              inputMode="numeric"
              value={valores[a.clave] ?? ''}
              onChange={(e) => setValores((v) => ({ ...v, [a.clave]: e.target.value.replace(/[^0-9]/g, '') }))}
            />
            <small>
              {a.descripcion}
              {a.actualizado_por ? ` Último cambio: ${a.actualizado_por}, ${fmt(a.actualizado_en)}.` : ''}
            </small>
          </label>
        ))}
        <div className={styles.err} role="alert">
          {ajustes ? error : ''}
        </div>
        <button type="button" className={styles.pri} disabled={!cambiados.length || cambiados.some((a) => !valores[a.clave])} onClick={() => setPedir(true)}>
          Guardar
        </button>{' '}
        <button type="button" onClick={onCerrar}>
          Cerrar
        </button>
      </div>
    </div>
  );
}
