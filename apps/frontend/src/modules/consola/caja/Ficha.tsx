import { useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import { Pill, PillPendiente } from '../comun';
import { pendientesToma } from '../pendientes';
import { fechaColombia, fechaHoraColombia } from '../fechaColombia';
import { CHIP_CAJA, romCorto, tomasDe } from '../formato';
import { Ico } from '../Iconos';
import type { NombreIcono } from '../Iconos';
import { propsEscritura } from '../lectura';
import { leerHistorialSonda } from '../planta.service';
import type { AsignacionSonda, Caja, DetalleCaja } from '../planta.types';
import type { Planta } from '../usePlanta';
import type { DialogoCaja, Seleccion } from './seleccion';
import { TrasladarSonda } from './TrasladarSonda';
import styles from '../d4.module.css';

interface FichaProps {
  caja: Caja;
  planta: Planta;
  sel: Seleccion;
  detalle: DetalleCaja | null;
  errorDetalle: string;
  version: number;
  onCambio: () => void;
  onAbrir: (d: DialogoCaja) => void;
}

function Dato({ etiqueta, children }: { etiqueta: string; children: ReactNode }) {
  return (
    <>
      <dt>{etiqueta}</dt>
      <dd>{children === null || children === undefined || children === '' ? '—' : children}</dd>
    </>
  );
}

function Cabecera({ icono, rotulo, titulo }: { icono: NombreIcono; rotulo: string; titulo: string }) {
  return (
    <div className={styles.fh}>
      <Ico n={icono} size={22} />
      <div>
        <small className={styles.mono10c}>{rotulo}</small>
        <h3>{titulo}</h3>
      </div>
    </div>
  );
}

/** "Datos en vivo · Llega en la Etapa 4" */
function Vivo() {
  return (
    <div className={styles.vivo}>
      <h4>DATOS EN VIVO</h4>
      <p>Llega en la Etapa 4</p>
    </div>
  );
}

/** Historial de una sonda (los CERO por los que pasó) */
function HistorialSonda({ rom, version }: { rom: string; version: number }) {
  const clave = `${rom}|${version}`;
  const [lectura, setLectura] = useState<{ clave: string; filas: AsignacionSonda[]; error: string } | null>(null);
  useEffect(() => {
    let vigente = true;
    leerHistorialSonda(rom).then(
      (filas) => vigente && setLectura({ clave, filas, error: '' }),
      (err: unknown) => vigente && setLectura({ clave, filas: [], error: err instanceof Error ? err.message : 'No se pudo leer el historial.' }),
    );
    return () => {
      vigente = false;
    };
  }, [rom, clave]);
  const hist = lectura?.clave === clave ? lectura : null;
  if (!hist) return <p className={styles.nota}>Cargando…</p>;
  if (hist.error)
    return (
      <p className={styles.error} role="alert">
        {hist.error}
      </p>
    );
  return (
    <table className={styles.hist} aria-label="Historial de la sonda">
      <thead>
        <tr>
          <th>CERO</th>
          <th>Desde</th>
          <th>Hasta</th>
          <th>Quién</th>
          <th>Motivo</th>
        </tr>
      </thead>
      <tbody>
        {hist.filas.map((h) => (
          <tr key={`${h.cero}-${h.desde}`}>
            <td>{h.cero}</td>
            <td title={fechaColombia(h.desde)}>{fechaColombia(h.desde).slice(0, 5)}</td>
            <td>{h.hasta ? fechaColombia(h.hasta).slice(0, 5) : '—'}</td>
            <td>{h.usuario ?? '—'}</td>
            <td>{h.motivo ?? '—'}</td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}

/** Ficha técnica (columna derecha) del elemento elegido: caja, nodo, inversor, motor (CERO) o sonda */
export function Ficha({ caja, planta, sel, detalle, errorDetalle, version, onCambio, onAbrir }: FichaProps) {
  const toma = sel.toma !== undefined ? caja.tomas.find((t) => t.toma === sel.toma) : undefined;
  const ubic = toma ? `${caja.caja} · Toma ${toma.toma}` : caja.caja;
  const btn = `${styles.btn} ${styles.s}`;
  const aviso = errorDetalle && (
    <p className={styles.error} role="alert">
      {errorDetalle}
    </p>
  );

  if (sel.tipo === 'nodo') {
    const nodo = caja.nodo;
    return (
      <aside className={styles.ficha2} aria-label="Ficha técnica">
        <Cabecera icono="chip" rotulo="FICHA TÉCNICA · NODO ESP32" titulo={nodo?.nombre ?? 'Sin nodo'} />
        <dl>
          <Dato etiqueta="Nombre">{nodo?.nombre}</Dato>
          <Dato etiqueta="MAC">{nodo ? <span className={styles.mono}>{nodo.mac}</span> : null}</Dato>
          <Dato etiqueta="Caja">{caja.caja}</Dato>
          <Dato etiqueta="En la caja desde">{nodo ? fechaHoraColombia(nodo.desde) : null}</Dato>
          <Dato etiqueta="Instalado">{detalle?.nodo?.fecha_instalacion ? fechaColombia(detalle.nodo.fecha_instalacion.slice(0, 10)) : null}</Dato>
          <Dato etiqueta="Intervalo">{nodo ? `${nodo.intervalo_envio_min} min` : null}</Dato>
          <Dato etiqueta="Programa">{nodo?.firmware_version}</Dato>
          <Dato etiqueta="Marca">
            <PillPendiente />
          </Dato>
        </dl>
        {aviso}
        <div className={styles.sub}>HISTORIAL DEL NODO</div>
        {!detalle && !errorDetalle && <p className={styles.nota}>Cargando…</p>}
        {detalle &&
          (detalle.historial.length === 0 ? (
            <p className={styles.nota}>Esta caja nunca tuvo nodo.</p>
          ) : (
            <table className={styles.hist} aria-label="Historial de nodos">
              <thead>
                <tr>
                  <th>Nodo</th>
                  <th>Desde</th>
                  <th>Hasta</th>
                  <th>Quién</th>
                  <th>Motivo</th>
                </tr>
              </thead>
              <tbody>
                {detalle.historial.map((h) => (
                  <tr key={`${h.mac}-${h.desde}`}>
                    <td title={h.mac}>{h.nombre}</td>
                    <td>{fechaColombia(h.desde).slice(0, 5)}</td>
                    <td>{h.hasta ? fechaColombia(h.hasta).slice(0, 5) : '—'}</td>
                    <td>{h.usuario}</td>
                    <td>{h.motivo}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          ))}
        <Vivo />
        <div className={styles.fb}>
          {nodo ? (
            <button type="button" className={btn} onClick={() => onAbrir({ tipo: 'retirar' })} {...propsEscritura()}>
              Retirar nodo
            </button>
          ) : (
            <button type="button" className={btn} onClick={() => onAbrir({ tipo: 'anexar' })} {...propsEscritura()}>
              Asignar nodo
            </button>
          )}
        </div>
      </aside>
    );
  }

  if (sel.tipo === 'inversor') {
    const inv = toma?.inversor;
    return (
      <aside className={styles.ficha2} aria-label="Ficha técnica">
        <Cabecera icono="inv" rotulo="FICHA TÉCNICA · INVERSOR" titulo={inv?.serie ?? 'Sin inversor'} />
        <dl>
          <Dato etiqueta="Serie">{inv ? <span className={styles.mono}>{inv.serie}</span> : null}</Dato>
          <Dato etiqueta="Modelo">{inv?.modelo}</Dato>
          <Dato etiqueta="Perfil">{inv?.perfil}</Dato>
          <Dato etiqueta="Caja · toma">{ubic}</Dato>
          <Dato etiqueta="CERO que mueve">{toma?.cero}</Dato>
          <Dato etiqueta="Desde">{inv ? fechaColombia(inv.desde) : null}</Dato>
          <Dato etiqueta="Marca">
            <PillPendiente />
          </Dato>
        </dl>
        <Vivo />
        <div className={styles.fb}>
          <button type="button" className={btn} onClick={() => onAbrir({ tipo: 'inversor', toma: toma?.toma })} {...propsEscritura()}>
            {inv ? 'Editar inversor' : 'Asignar inversor'}
          </button>
        </div>
      </aside>
    );
  }

  if (sel.tipo === 'cero' || sel.tipo === 'sonda') {
    const rom = toma?.sonda?.rom ?? null;
    const cero = toma?.cero ?? null;
    const ceros = tomasDe(planta.lineas, null).flatMap((t) => (t.toma.cero ? [t.toma.cero] : []));
    const editar = (
      <button type="button" className={btn} onClick={() => onAbrir({ tipo: 'inversor', toma: toma?.toma })} {...propsEscritura()}>
        Editar motor
      </button>
    );
    const mover = rom ? <TrasladarSonda rom={rom} ceroActual={cero} ceros={ceros} onHecho={onCambio} antes={sel.tipo === 'cero' ? editar : undefined} /> : null;

    if (sel.tipo === 'cero')
      return (
        <aside className={styles.ficha2} aria-label="Ficha técnica">
          <Cabecera icono="motor" rotulo="FICHA TÉCNICA · MOTOR" titulo={cero ?? 'Sin CERO'} />
          <dl>
            <Dato etiqueta="Código">{cero ? <span className={styles.mono}>{cero}</span> : null}</Dato>
            <Dato etiqueta="Caja · toma">{ubic}</Dato>
            <Dato etiqueta="Inversor">
              {toma?.inversor ? (
                <>
                  {toma.inversor.modelo} · <span className={styles.mono}>{toma.inversor.serie}</span>
                </>
              ) : null}
            </Dato>
            <Dato etiqueta="Sonda">{rom ? <span className={styles.mono} title={rom}>{romCorto(rom)}</span> : null}</Dato>
            <Dato etiqueta="Desde">{toma?.inversor ? fechaColombia(toma.inversor.desde) : null}</Dato>
            <Dato etiqueta="Marca">
              {toma && pendientesToma(toma).length === 0 ? (
                <Pill fondo="#9FB2BF" tinta="#0E2530" icono="sin">
                  Sin eventos
                </Pill>
              ) : (
                <span title={toma ? pendientesToma(toma).join(' · ') : undefined}>
                  <PillPendiente />
                </span>
              )}
            </Dato>
          </dl>
          <Vivo />
          {mover ?? (
            <div className={styles.fb}>{editar}</div>
          )}
        </aside>
      );

    const desde = rom ? planta.sondas.get(rom)?.desde : null;
    return (
      <aside className={styles.ficha2} aria-label="Ficha técnica">
        <Cabecera icono="sonda" rotulo="FICHA TÉCNICA · SONDA" titulo={rom ? romCorto(rom) : 'Sin sonda'} />
        <dl>
          <Dato etiqueta="ROM">{rom ? <span className={styles.mono}>{rom}</span> : null}</Dato>
          <Dato etiqueta="Alias">{toma?.sonda?.alias}</Dato>
          <Dato etiqueta="CERO">{cero}</Dato>
          <Dato etiqueta="Caja · toma">{ubic}</Dato>
          <Dato etiqueta="Desde">{desde ? fechaColombia(desde) : null}</Dato>
          <Dato etiqueta="Marca">
            <PillPendiente />
          </Dato>
        </dl>
        {rom && (
          <>
            <div className={styles.sub}>HISTORIAL DE LA SONDA</div>
            <HistorialSonda rom={rom} version={version} />
          </>
        )}
        <Vivo />
        {mover}
      </aside>
    );
  }

  // Caja
  const e = CHIP_CAJA[caja.estado];
  return (
    <aside className={styles.ficha2} aria-label="Ficha técnica">
      <Cabecera icono="box" rotulo="FICHA TÉCNICA · CAJA" titulo={caja.caja} />
      <dl>
        <Dato etiqueta="Línea">{`Línea L${caja.linea} · posición ${caja.posicion}`}</Dato>
        <Dato etiqueta="Estado">{e.texto}</Dato>
        <Dato etiqueta="Ubicación">{detalle?.caja.ubicacion ?? caja.ubicacion}</Dato>
        <Dato etiqueta="Observaciones">{detalle?.caja.observaciones ?? caja.observaciones}</Dato>
        <Dato etiqueta="Tomas">{`${caja.tomas_activas} activas de ${caja.tomas.length}`}</Dato>
        <Dato etiqueta="Activada">{detalle?.caja.activada_en ? fechaHoraColombia(detalle.caja.activada_en) : null}</Dato>
        <Dato etiqueta="Actualizada">{detalle?.caja.actualizada_en ? fechaHoraColombia(detalle.caja.actualizada_en) : null}</Dato>
      </dl>
      {aviso}
      {!detalle && !errorDetalle && <p className={styles.nota}>Cargando…</p>}
      {!caja.activa && (
        <div className={styles.fb}>
          <button type="button" className={`${styles.btn} ${styles.pr} ${styles.s}`} onClick={() => onAbrir({ tipo: 'activar' })} {...propsEscritura()}>
            Activar caja
          </button>
        </div>
      )}
    </aside>
  );
}
