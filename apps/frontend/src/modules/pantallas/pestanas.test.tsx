import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import type { LineaPlanta } from '../consola/planta.types';
import { PantallaEquipos, EquiposVista, avisoSinCaja } from './PantallaEquipos';
import type { FichaEquipo } from '../../contracts/fichaEquipo';
import { PlantaVista } from './PantallaPlanta';
import { cuando } from './planta/FraseLote';
import { FranjaProvider, RanuraFranja } from './franja';
import { SIN_SELECCION, SeleccionProvider } from './seleccion';
import type { Momento } from '../../contracts/momento';


afterEach(cleanup);

const c = (n: number, caja: string | null, estado: string | null = 'MARCHA') => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: caja ? `mac-${caja}` : null, estado, lote: null, rssi: -60, rssi_ts: '2026-07-31T15:00:00Z',
});
const ARBOL: ArbolData = {
  actualizado: '2026-07-31T15:00:00Z',
  lineas: [{ numero: 2, nombre: 'Línea 2', ceros: [c(15, 'L2-C01'), c(17, 'L2-C02', 'PARO')], tramos: [{ numero: 1, activo: true, caja_codigo: 'L2-C01', nodo_mac: 'mac-L2-C01' }] }],
  fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [c(60, null, null)] }],
};

describe('Equipos (reproducción del boceto con datos reales)', () => {
  const eqs = [{ codigo: 'CERO-015', nombre: 'x', sistema: '2', caja: 'L2-C01', punto: 1 }];
  const mom: Momento = {
    periodo: { desde: '2026-07-01T05:00:00Z', hasta: '2026-07-02T05:00:00Z', esAhora: false },
    linea: { sistema_id: 2, codigo: 'L2', activaPorCalendario: true }, lote: null, lotes: [],
    ceros: [{ equipo_num: 15, codigo: 'CERO-015', caja_num: null, cajaCodigo: 'L2-C01', activoEnPeriodo: true, lote: null, horasEnMarcha: 12.5, ultimaLectura: null }],
    cajas: [],
  };
  it('sin CERO elegido muestra el aviso del boceto', () => {
    render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero={null} equipos={eqs} /></FranjaProvider>);
    expect(screen.getByText('Selecciona un equipo')).toBeTruthy();
  });
  it('dibuja el CERO elegido, cambia de subpestaña y abre la ficha de una pieza; lo que falta es «—»', () => {
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} momento={mom} /></FranjaProvider>);
    expect(container.querySelector('svg.esc')).toBeTruthy();
    expect(screen.getByText('Resumen')).toBeTruthy();
    expect(screen.queryByText('Motores y sondas')).toBeNull();
    expect(screen.getByText('Horas en marcha · período')).toBeTruthy();
    expect(container.querySelector('.eqdona text')?.textContent).toBe('12,5');
    fireEvent.click(screen.getByText('Componentes'));
    expect(container.querySelectorAll('.tcomp').length).toBe(1);
    expect(container.querySelector('.tabla tbody td:nth-child(2)')?.textContent).toBe('—');
    fireEvent.click(screen.getByText('Baliza, rol y lugar'));
    expect(screen.getByText('Lugar')).toBeTruthy();
    expect(screen.getByText('Baliza y postura')).toBeTruthy();
    fireEvent.click(container.querySelector('svg.esc [data-pz="tanque"]') as Element);
    expect(screen.getByText(/Pieza · Tanque de esmalte/)).toBeTruthy();
    fireEvent.click(screen.getByText('← Volver a la subpestaña'));
    expect(screen.queryByText(/Pieza · Tanque/)).toBeNull();
  });
});

describe('Equipos con la ficha del CERO (GET /api/equipos/:cero/ficha)', () => {
  const eqs = [{ codigo: 'CERO-015', nombre: 'x', sistema: '2', caja: 'L2-C01', punto: 1 }];
  const ficha = (ver: boolean | null, comps: FichaEquipo['componentes'] = []): FichaEquipo => ({
    cero: { equipoNum: 15, codigo: 'CERO-015', tienePostdata: false, rol: 'PRODUCCION' },
    motores: [{ funcion: 'BOMBA', motorId: 1, serie: 'S1', modelo: 'ZX-90', marca: 'MARCAX', placa: 'P-480', placaVerificada: ver, desde: null, sonda: { codigo: 'SONDA-77', desde: null }, punto: { cajaCodigo: 'L2-C01', punto: 1, inversorNum: 11, inversor: { modelo: 'GA500', serie: 'GA5-1' }, desde: null } }],
    baliza: null, lugar: { vigente: { lugar: 'Cúcuta', sistema: '2', cajaCodigo: 'L2-C01', desde: null }, historial: [] }, puntoHistorial: [],
    senales: { frecuenciaHz: 41.5, corrienteA: 2.3, potenciaKw: 0.9, temperaturaC: 55, busDcV: null, energiaKwh: null, horasMarcha: null, ultimaLectura: null },
    serie: [], mantenimiento: { plan: null, ultimaOrden: null, horasDesdeMant: null }, componentes: comps,
  });
  it('muestra modelo, sonda y placa reales; chip verificada solo si es true; sin texto fijo CEMER', () => {
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} ficha={ficha(true)} /></FranjaProvider>);
    fireEvent.click(screen.getByText('Componentes'));
    const t = container.textContent || '';
    expect(t).toContain('MARCAX');
    expect(t).toContain('ZX-90');
    expect(t).toContain('SONDA-77');
    expect(t).toContain('P-480');
    expect(container.querySelector('.chip.ok')?.textContent).toBe('verificada');
    expect(t).not.toMatch(/CEMER|TECHTOP/i);
  });
  it('sin verificar no hay chip; Componentes: el motor con su serie y lo no asignado «sin registrar»', () => {
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} ficha={ficha(null)} /></FranjaProvider>);
    fireEvent.click(screen.getByText('Componentes'));
    expect(container.querySelector('.chip.ok')).toBeNull();
    const filas = () => [...container.querySelectorAll('.tcomp tbody tr')].map((r) => [...r.children].slice(0, 3).map((x) => x.textContent));
    const sr = 'sin registrar';
    expect(filas()).toEqual([['Motor de la bomba', 'MARCAX ZX-90', 'S1'], ['Placa del motor', 'P-480', '—'], ['Reductor 2K', 'Sí · 2K', sr], ['Caja', 'Punto 1', 'L2-C01'], ['Inversor', 'GA500', 'GA5-1'], ['Sonda', 'actual', 'SONDA-77'],
      ['Cuerpo de bomba', sr, sr], ['Impeller', sr, sr], ['Rodamientos', sr, sr], ['Sellos', sr, sr], ['Postdata', 'Este CERO no tiene', '—']]);
  });
  it('Componentes: una pieza asignada sale con su serie, aunque su tipo no esté en la lista', () => {
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} ficha={ficha(null, [{ tipo: 'Sellos', serie: 'SE-1', desde: null, horas: null }, { tipo: 'Eje', serie: 'EJ-1', desde: null, horas: null }])} /></FranjaProvider>);
    fireEvent.click(screen.getByText('Componentes'));
    expect(screen.getByText('SE-1')).toBeTruthy();
    expect(screen.getByText('EJ-1')).toBeTruthy();
    expect(container.textContent).not.toContain('undefined');
  });
  it('sin ficha todo es «—» y la pieza del motor no muestra marca fija', () => {
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} /></FranjaProvider>);
    fireEvent.click(container.querySelector('svg.esc [data-pz="motorImp"]') as Element);
    expect(container.textContent).not.toMatch(/CEMER|TECHTOP/i);
  });
});

describe('Equipos · mini-gráficas por motor (Resumen)', () => {
  const eqs = [{ codigo: 'CERO-015', nombre: 'x', sistema: '2', caja: 'L2-C01', punto: 1 }];
  type Pt = FichaEquipo['serie'][number];
  const pt = (t: string, f: number | null): Pt => ({ t, frecuenciaHz: f, corrienteA: null, potenciaKw: null, temperaturaC: null, segMarcha: null });
  const T = ['2026-07-01T10:00:00Z', '2026-07-01T11:00:00Z', '2026-07-01T12:00:00Z'];
  const base = (extra: Partial<FichaEquipo>): FichaEquipo => ({
    cero: { equipoNum: 15, codigo: 'CERO-015', tienePostdata: false, rol: 'PRODUCCION' }, motores: [], baliza: null,
    lugar: { vigente: null, historial: [] }, puntoHistorial: [],
    senales: { frecuenciaHz: 41.5, corrienteA: null, potenciaKw: null, temperaturaC: null, busDcV: null, energiaKwh: null, horasMarcha: null, ultimaLectura: null },
    serie: [], mantenimiento: { plan: null, ultimaOrden: null, horasDesdeMant: null }, componentes: [], ...extra,
  } as FichaEquipo);
  const ult = (motor: string, n: number) => ({ motor, inversorNum: n, instante: null, enMarcha: true, frecuenciaHz: 40, corrienteA: 2, potenciaKw: 1, temperaturaC: 50 });
  const mostrar = (f: FichaEquipo) => render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={eqs} ficha={f} /></FranjaProvider>);
  const lineas = (c: HTMLElement) => c.querySelectorAll('.mini > div:first-child polyline');
  it('dos motores: dos líneas de distinto color, valor de cada motor, escala común y leyenda una sola vez', () => {
    const { container } = mostrar(base({
      ultimas: [ult('impeller', 11), ult('aspas', 12)],
      seriesMotor: [{ motor: 'impeller', puntos: [pt(T[0], 10), pt(T[1], 20), pt(T[2], 30)] }, { motor: 'aspas', puntos: [pt(T[0], 40), pt(T[1], 50), pt(T[2], 60)] }],
    }));
    const ls = lineas(container);
    expect(ls.length).toBe(2);
    expect(ls[1].getAttribute('stroke')).not.toBe(ls[0].getAttribute('stroke'));
    expect([...container.querySelectorAll('.mini > div:first-child .eqvalm')].map((x) => x.textContent)).toEqual(['Impeller 20,0', 'Aspas 50,0']);
    /* escala común: el mínimo (10) abajo en la 1.ª línea y el máximo (60) arriba en la 2.ª */
    expect(ls[0].getAttribute('points')!.startsWith('0.0,40.0')).toBe(true);
    expect(ls[1].getAttribute('points')!.endsWith('200.0,4.0')).toBe(true);
    expect(container.querySelectorAll('.eqleym').length).toBe(1);
    expect(container.querySelector('.eqleym')!.textContent).toContain('Impeller');
    expect(container.querySelector('.eqleym')!.textContent).toContain('Aspas');
  });
  it('Equipos: parado al cierre muestra «Última marcha» y los días/horas del ciclo al corte; en marcha no la muestra', () => {
    const mant = { plan: { horasPlan: 1000, diasPlan: 90 }, ultimaOrden: null, horasDesdeMant: 755.9, diasCiclo: 85 };
    const par = { ...ult('impeller', 11), enMarcha: false };
    const { container } = mostrar(base({ ultimas: [par], mantenimiento: mant, ultimaMarcha: '2026-09-23T15:30:00Z' }));
    const t = container.querySelector('.eqdat')!.textContent!;
    expect(t).toContain('parado');
    expect(t).toContain('Última marcha');
    expect(t).toMatch(/756 \/ 1.000 h/);
    expect(t).toMatch(/85 \/ 90 d/);
    cleanup();
    const { container: c2 } = mostrar(base({ ultimas: [ult('impeller', 11)], mantenimiento: mant, ultimaMarcha: '2026-09-23T15:30:00Z' }));
    expect(c2.querySelector('.eqdat')!.textContent).not.toContain('Última marcha');
  });
  it('marcha por día: suma por día de Colombia; un día sin lecturas queda sin barra', () => {
    const m = (t: string, s: number) => ({ ...pt(t, 10), segMarcha: s });
    const { container } = mostrar(base({ serie: [m('2026-07-01T10:00:00Z', 3600), m('2026-07-02T04:00:00Z', 1800), m('2026-07-03T05:00:00Z', 7200)] }));
    expect([...container.querySelectorAll('.eqvida rect')].map((x) => [x.getAttribute('data-dia'), x.getAttribute('data-h'), x.getAttribute('x')])).toEqual([['2026-07-01', '1.50', '1'], ['2026-07-03', '2.00', '21']]);
  });
  it('un motor en seriesMotor: igual que hoy con serie, sin leyenda', () => {
    const { container } = mostrar(base({ serie: [pt(T[0], 10), pt(T[1], 20)], seriesMotor: [{ motor: 'bomba', puntos: [pt(T[0], 99), pt(T[1], 98)] }] }));
    expect(lineas(container).length).toBe(1);
    expect(lineas(container)[0].getAttribute('stroke-dasharray')).toBeNull();
    expect(container.querySelector('.eqleym')).toBeNull();
  });
  it('sin seriesMotor (respuesta vieja) usa serie y no rompe', () => {
    const { container } = mostrar(base({ serie: [pt(T[0], 10), pt(T[1], 20)] }));
    expect(lineas(container).length).toBe(1);
    expect(container.querySelector('.eqleym')).toBeNull();
  });
  it('valores null no se dibujan como cero; un motor con menos de 2 puntos válidos no se dibuja', () => {
    const { container } = mostrar(base({
      serie: [pt(T[0], null), pt(T[1], null)],
      ultimas: [ult('impeller', 11), ult('aspas', 12)],
      seriesMotor: [{ motor: 'impeller', puntos: [pt(T[0], 10), pt(T[1], null), pt(T[2], 30)] }, { motor: 'aspas', puntos: [pt(T[0], null), pt(T[1], 50), pt(T[2], null)] }],
    }));
    const ls = lineas(container);
    expect(ls.length).toBe(1);
    /* con el null tratado como 0 el mínimo sería 0; aquí es 10 y queda abajo */
    expect(ls[0].getAttribute('points')!.split(' ').length).toBe(2);
    expect(ls[0].getAttribute('points')!.startsWith('0.0,40.0')).toBe(true);
    cleanup();
    const v = mostrar(base({ serie: [pt(T[0], null), pt(T[1], null)] }));
    expect(lineas(v.container).length).toBe(0);
  });
});

describe('Planta (reproducción del boceto con datos reales)', () => {
  const planta: LineaPlanta[] = [{
    linea: 2,
    cajas: [{
      linea: 2, posicion: 1, caja: 'L2-C01', estado: 'ACTIVA_CON_NODO', activa: true, observaciones: null,
      nodo: { mac: 'm', nombre: 'L2-C01', desde: '', firmware_version: '1.4.2', intervalo_envio_min: 5 }, puntos_activos: 2,
      puntos: [
        { punto: 1, conectada: true, inversor: { serie: 'GA5-2007', modelo: 'GA500', perfil: null, desde: '' }, cero: 'CERO-015', sonda: { rom: 'r', alias: 'S1' } },
        { punto: 2, conectada: true, inversor: { serie: 'GA5-2014', modelo: 'GA500', perfil: null, desde: '' }, cero: 'CERO-017', sonda: null },
      ],
      ...({ es_sensor_piezas: true } as object),
    }],
  }];
  const arbol: ArbolData = {
    ...ARBOL,
    fuera: [
      { clave: 'BANCO_1', nombre: 'Banco 1', ceros: [c(41, null, null)] },
      { clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [c(60, null, null)] },
    ],
  };
  /** Momento de una línea: calendario, CEROS activos y cajas que envían (GET /api/periodo/momento) */
  const mom = (linea: number, activaPorCalendario: boolean, activos: string[], cajasEnviando: string[], lote: { codigo: string; producto: string } | null = null): Momento => ({
    periodo: { desde: '2026-07-01T05:00:00Z', hasta: '2026-08-01T05:00:00Z', esAhora: false },
    linea: { sistema_id: linea, codigo: `L${linea}`, activaPorCalendario }, lote, lotes: [],
    ceros: ['CERO-015', 'CERO-017'].map((codigo) => ({ equipo_num: Number(codigo.slice(5)), codigo, caja_num: null, cajaCodigo: null, activoEnPeriodo: activos.includes(codigo), lote: null, horasEnMarcha: null, ultimaLectura: null })),
    cajas: ['L2-C01', 'L2-C02'].map((codigo, i) => ({ caja_num: i + 1, codigo, orden: i + 1, esSensorPiezas: false, activaEnPeriodo: cajasEnviando.includes(codigo), cerosActivos: cajasEnviando.includes(codigo) ? 1 : 0 })),
  });
  const MOMS = { 2: mom(2, true, ['CERO-015'], ['L2-C01'], { codigo: 'L2-2607-01', producto: 'Porcelanato' }) };
  const ver = (sel = SIN_SELECCION, p: LineaPlanta[] | null = planta, momentos: Record<number, Momento> | null = MOMS) =>
    render(<SeleccionProvider inicial={sel}><FranjaProvider><RanuraFranja /><PlantaVista arbol={arbol} planta={p} momentos={momentos} /></FranjaProvider></SeleccionProvider>);

  it('vista general: strip, lado del banco 1, pasillo con bancos, lado del banco 2 y las 6 líneas', () => {
    const { container } = ver();
    expect(screen.getByText('Lado del banco 1 · L1 · L2 · L6')).toBeTruthy();
    expect(screen.getByText('Lado del banco 2 · L3 · L4 · L5')).toBeTruthy();
    expect(screen.getByText(/Pasillo · fuera de línea/)).toBeTruthy();
    expect(container.querySelectorAll('svg[aria-label^="Esquema de la línea"]').length).toBe(6);
    for (const b of ['Banco 1', 'Banco 2', 'Disponibles']) expect(container.querySelector(`svg[aria-label="${b}"]`)).toBeTruthy();
    expect(screen.getByText('Líneas activas')).toBeTruthy();
    // Solo la línea 2 está activa por calendario: las demás salen apagadas
    expect(screen.getByText('de 6 · L1, L3, L4, L5 y L6 apagadas')).toBeTruthy();
    expect(screen.getByText('Paquetes recibidos hoy').parentElement?.textContent).toContain('—');
    expect(container.querySelector('[data-caja="L2-C01"]')).toBeTruthy();
  });

  it('cajas: solo envía datos (wifi, pulso y motor girando) la que tiene un CERO activo en el período, aunque la otra esté instalada', () => {
    const { container } = ver({ ...SIN_SELECCION, linea: 2 }, null);
    const wifi = (caja: string) => container.querySelectorAll(`[data-caja="${caja}"] .wifi`).length;
    expect(container.querySelector('[data-caja="L2-C02"]')).toBeTruthy();
    expect(wifi('L2-C01')).toBe(1);
    expect(wifi('L2-C02')).toBe(0);
    // Un pulso hacia la línea por el CERO activo (CERO-015); el inactivo (CERO-017) queda quieto
    const lin = container.querySelector('svg[aria-label="Esquema de la línea 2"]')!;
    expect(lin.querySelectorAll('.pulse')).toHaveLength(1);
    expect(lin.querySelectorAll('g.rot')).toHaveLength(2); // su motor del esquema + el del punto en la caja
  });

  it('trabajó en el período pero está parado al cierre: sin pulso ni giro; el Wi-Fi de la caja sigue (envía)', () => {
    const m = mom(2, true, ['CERO-015'], ['L2-C01']);
    m.ceros[0].enMarchaAlCierre = false;
    const { container } = ver({ ...SIN_SELECCION, linea: 2 }, null, { 2: m });
    const lin = container.querySelector('svg[aria-label="Esquema de la línea 2"]')!;
    expect(lin.querySelectorAll('.pulse')).toHaveLength(0);
    expect(lin.querySelectorAll('g.rot')).toHaveLength(0);
    expect(container.querySelectorAll('[data-caja="L2-C01"] .wifi')).toHaveLength(1);
  });

  it('dos CEROS activos en la misma caja se animan igual que uno (la caja envía una sola vez)', () => {
    const m2 = mom(2, true, ['CERO-015', 'CERO-017'], ['L2-C01', 'L2-C02']);
    m2.cajas[0].cerosActivos = 2;
    const { container } = ver({ ...SIN_SELECCION, linea: 2 }, null, { 2: { ...m2, cajas: [m2.cajas[0]] } });
    expect(container.querySelectorAll('[data-caja="L2-C01"] .wifi')).toHaveLength(1);
    expect(container.querySelectorAll('[data-caja="L2-C02"] .wifi')).toHaveLength(0);
  });

  it('línea apagada por calendario: no depende de que sus CEROS estén en marcha', () => {
    const { container } = ver({ ...SIN_SELECCION, linea: 2 }, null, { 2: mom(2, false, [], []) });
    expect(screen.getByText('APAGADA')).toBeTruthy();
    expect(container.textContent).toContain('APAGADA POR PROGRAMA');
    expect(container.querySelectorAll('.pulse, .wifi')).toHaveLength(0);
    expect(container.textContent).toMatch(/Línea 2▾? sin lote/);
  });

  it('el lote y el producto de la línea son los del período', () => {
    ver({ ...SIN_SELECCION, linea: 2 });
    expect(screen.getByTestId('franja-ranura').textContent).toContain('bajo el lote (L2-2607-01)');
  });

  it('oración de la franja: solo se elige el lote, y sus cifras son las de ese lote', () => {
    const lotesMes = [{ loteId: 7, codigo: 'L2-2607-L1', producto: 'Kalahari', formato: '60×60' }, { loteId: 8, codigo: 'L2-2607-L2', producto: 'Avorio', formato: '45×45' }];
    const fila = (loteElegidoId: number | null, n: number, ppm: number) => ({ linea: 2, ppm, loteElegidoId, lotesMes, lote: { ceros: Array(n).fill({}) } });
    const onLote = vi.fn();
    const vista = (filasLote: unknown) => (
      <SeleccionProvider inicial={{ ...SIN_SELECCION, linea: 2 }}><FranjaProvider><RanuraFranja />
        <PlantaVista arbol={arbol} planta={planta} momentos={MOMS} filas={[fila(null, 9, 99)] as never} filasLote={filasLote as never} onLote={onLote} />
      </FranjaProvider></SeleccionProvider>
    );
    const { rerender } = render(vista(null));
    const texto = () => screen.getByTestId('franja-ranura').textContent;
    expect(onLote).toHaveBeenLastCalledWith(7);
    expect(texto()).toMatch(/Línea 2▾? produjo Kalahari 60×60/);
    expect(texto()).toContain('con — CEROS, un promedio de — piezas/minuto bajo el lote (L2-2607-L1 ▾)');
    rerender(vista([fila(7, 6, 23.2)]));
    expect(texto()).toContain('con 6 CEROS, un promedio de 23 piezas/minuto bajo el lote (L2-2607-L1 ▾)');
    expect(screen.queryByRole('button', { name: /^Recorrido/ })).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Lote: L2-2607-L1' }));
    fireEvent.click(screen.getByRole('menuitem', { name: /L2-2607-L2/ }));
    expect(onLote).toHaveBeenLastCalledWith(8);
    expect(texto()).toContain('produjo Avorio 45×45');
    expect(texto()).toContain('(L2-2607-L2 ▾)');
    cleanup();
    const n = arbol.lineas.find((l) => l.numero === 2)!.tramos.filter((t) => t.activo).length;
    render(<SeleccionProvider inicial={{ ...SIN_SELECCION, linea: 2, tramo: 1 }}><FranjaProvider><RanuraFranja /><PlantaVista arbol={arbol} planta={planta} momentos={MOMS} /></FranjaProvider></SeleccionProvider>);
    expect(texto()).toContain(`con ${n} ${n === 1 ? 'tramo' : 'tramos'},`);
    expect(cuando('2026-07', '')).toEqual(['en', 'julio/2026']);
    expect(cuando(null, '01/07 a 15/07')).toEqual(['del', '01/07 al 15/07']);
  });

  it('sin planta completa (no administrador) arma las líneas y cajas desde el árbol', () => {
    const { container } = ver(SIN_SELECCION, null);
    expect(container.querySelectorAll('svg[aria-label^="Esquema de la línea"]').length).toBe(6);
    expect(container.querySelector('[data-caja="L2-C01"]')).toBeTruthy();
  });

  it('vista de línea: dibujo y desglose con caja, punto, CERO, inversor y sonda; la ficha se abre desde la fila', () => {
    const { container } = ver({ ...SIN_SELECCION, linea: 2 });
    expect(screen.getByText('Desglose de la línea 2 · punto, inversor, sonda y caja de cada CERO')).toBeTruthy();
    const fila = container.querySelector('tr[data-ficha="cero:CERO-015"]') as HTMLElement;
    expect(fila.textContent).toContain('GA500 · GA5-2007');
    expect(fila.textContent).toContain('S1');
    fireEvent.click(fila);
    expect(screen.getByLabelText('Ficha').textContent).toContain('CERO-015');
  });

  it('vista de caja: dibujo oficial, sensor de piezas y recorrido guiado', () => {
    const { container } = ver();
    fireEvent.click(container.querySelector('[data-caja="L2-C01"]')!);
    expect(container.querySelector('svg[aria-label="Dibujo oficial: caja y CERO"]')).toBeTruthy();
    expect(container.textContent).toContain('Caja L2-C01 · lugar Cúcuta / Líneas / Línea 2 · dibujo oficial');
    fireEvent.click(screen.getByText('▶ Recorrido guiado: cómo funciona'));
    expect(screen.getByText('1/8')).toBeTruthy();
    fireEvent.click(screen.getByText('Siguiente →'));
    expect(screen.getByText('2/8')).toBeTruthy();
    fireEvent.click(container.querySelector('[data-pz="motorImp"]')!);
    expect(screen.getByLabelText('Ficha').textContent).toContain('Motor vertical grande');
  });

  it('con un CERO elegido muestra su línea y marca (parpadea) su caja; uno de banco muestra el banco', () => {
    const { container, unmount } = ver({ ...SIN_SELECCION, linea: 2, cero: 'CERO-015' });
    expect(screen.getByText('Desglose de la línea 2 · punto, inversor, sonda y caja de cada CERO')).toBeTruthy();
    expect(container.querySelector('.cj.parpa[data-caja="L2-C01"]')).toBeTruthy();
    unmount();
    ver({ ...SIN_SELECCION, banco: 'BANCO_1', cero: 'CERO-041' });
    expect(screen.getByText(/Banco 1 · CEROS en mantenimiento/)).toBeTruthy();
  });
});

describe('Equipos: contenedor de la franja (caja)', () => {
  afterEach(cleanup);
  const montar = (p: Partial<React.ComponentProps<typeof EquiposVista>> = {}) =>
    render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero={null} {...p} /></FranjaProvider>);
  it('pone en la franja el contenedor que recibe como `caja` (sin él no dibuja ninguno)', () => {
    montar({ linea: 2, cero: 'CERO-015', caja: <div data-testid="caja-prueba">fechas › línea › equipo</div> });
    expect(screen.getByTestId('caja-prueba')).toBeTruthy();
    cleanup();
    montar({ linea: 2, cero: 'CERO-015' });
    expect(screen.queryByTestId('caja-prueba')).toBeNull();
  });
  it('un tramo elegido sin CERO dice que no hay ficha para tramos', () => {
    const { container } = montar({ linea: 2, tramo: 3 });
    expect(container.textContent).toContain('No hay ficha para tramos');
  });
});

describe('Equipos: aviso de un CERO sin caja que no trabajó en el período', () => {
  const sin = { linea: null, lineas: [], lugarLinea: null, banco: null };
  afterEach(() => vi.unstubAllGlobals());

  it('avisoSinCaja: los cuatro lugares y los formatos de fecha', () => {
    const r = { desde: '2026-12-01', hasta: '2026-12-11' };
    expect(avisoSinCaja('CERO-048', r, { ...sin, lugarLinea: 1 }, null)).toEqual({ titulo: 'El CERO 48 no tiene caja asignada del 1 al 11 de diciembre.', lugar: 'Está ubicado en la línea 1, sin conectar.' });
    expect(avisoSinCaja('CERO-048', r, { ...sin, banco: 'BANCO_1' }, null).lugar).toBe('Está en el Banco 1, en mantenimiento.');
    expect(avisoSinCaja('CERO-048', r, { ...sin, banco: 'BANCO_2' }, null).lugar).toBe('Está en el Banco 2, en mantenimiento.');
    expect(avisoSinCaja('CERO-048', r, { ...sin, banco: 'DISPONIBLES' }, null).lugar).toBe('Está en Disponibles, fuera de línea.');
    expect(avisoSinCaja('CERO-048', r, null, null).lugar).toBe('No hay una ubicación registrada en esas fechas.');
    expect(avisoSinCaja('CERO-007', { desde: '2026-12-05', hasta: '2026-12-05' }, null, null).titulo).toBe('El CERO 7 no tiene caja asignada el 5 de diciembre.');
    expect(avisoSinCaja('CERO-048', { desde: '2026-09-01', hasta: '2026-12-04' }, null, null).titulo).toBe('El CERO 48 no tiene caja asignada del 1 de septiembre al 4 de diciembre.');
    expect(avisoSinCaja('CERO-048', { desde: '2025-12-20', hasta: '2026-01-04' }, null, null).titulo).toBe('El CERO 48 no tiene caja asignada del 20 de diciembre de 2025 al 4 de enero de 2026.');
    expect(avisoSinCaja('CERO-048', r, { ...sin, lugarLinea: 1 }, { caja: 'L1-C06', apagada: true })).toEqual({ titulo: 'El CERO 48 no trabajó del 1 al 11 de diciembre.', lugar: 'Está conectado en la caja L1-C06, pero la línea 1 estaba apagada.' });
    expect(avisoSinCaja('CERO-007', r, { ...sin, lugarLinea: 4 }, { caja: 'L4-C05', apagada: false }).lugar).toBe('Está conectado en la caja L4-C05, de la línea 4.');
    expect(avisoSinCaja('CERO-048', r, { ...sin, lugarLinea: 1 })).toEqual({ titulo: 'El CERO 48 no trabajó del 1 al 11 de diciembre.', lugar: 'Está ubicado en la línea 1.' });
  });

  const arbol: ArbolData = { ...ARBOL, lineas: [{ ...ARBOL.lineas[0], ceros: [...ARBOL.lineas[0].ceros, c(18, null)] }] };
  const montarC = (inicial: typeof SIN_SELECCION, puntoHistorial: object[] = []) => {
    const urls: string[] = [];
    vi.stubGlobal('fetch', vi.fn(async (url: string) => {
      urls.push(String(url));
      if (String(url).includes('/api/periodo/cero')) return { ok: true, status: 200, json: async () => ({ cero: 'CERO-018', ultimo: null, enPeriodo: { ...sin, lugarLinea: 2 } }) } as Response;
      if (String(url).includes('/ficha')) return { ok: true, status: 200, json: async () => ({ cero: { codigo: 'CERO-018' }, puntoHistorial }) } as Response;
      return { ok: false, status: 404, json: async () => ({}) } as Response;
    }));
    render(
      <SeleccionProvider inicial={inicial} rangoInicial={{ desde: '2026-07-01', hasta: '2026-07-31' }}>
        <FranjaProvider><RanuraFranja /><PantallaEquipos arbol={arbol} /></FranjaProvider>
      </SeleccionProvider>,
    );
    return urls;
  };

  it('un CERO sin caja elegido en una línea, sin trabajo: aviso en vez de la ficha, sin subpestañas', async () => {
    montarC({ linea: 2, banco: null, cero: 'CERO-018', tramo: null });
    await screen.findByText('El CERO 18 no tiene caja asignada del 1 al 31 de julio.');
    expect(screen.getByText('Está ubicado en la línea 2, sin conectar.')).toBeTruthy();
    expect(screen.getByText('Selecciona un equipo')).toBeTruthy();
    expect(screen.queryByText('Resumen')).toBeNull();
    expect(document.querySelector('svg.esc')).toBeNull();
  });

  it('«Selecciona un equipo» abre el selector de arriba, también sin nada elegido', async () => {
    montarC(SIN_SELECCION);
    fireEvent.click(await screen.findByRole('button', { name: 'Selecciona un equipo' }));
    expect(screen.getByRole('dialog', { name: 'Elegir equipo' })).toBeTruthy();
    expect(screen.getByLabelText('Digita el CERO')).toBeTruthy();
  });

  it('si el historial dice que está conectado, el aviso nombra la caja y no dice «sin caja»', async () => {
    montarC({ linea: 2, banco: null, cero: 'CERO-018', tramo: null }, [{ cajaCodigo: 'L2-C08', punto: 1, inversorNum: 1, desde: '2026-07-01T00:00:00Z', hasta: null }]);
    await screen.findByText('El CERO 18 no trabajó del 1 al 31 de julio.');
    expect(screen.getByText(/Está conectado en la caja L2-C08/)).toBeTruthy();
    expect(screen.queryByText(/no tiene caja asignada/)).toBeNull();
  });

  it('desde el aviso, «Selecciona un equipo» abre el selector', async () => {
    montarC({ linea: 2, banco: null, cero: 'CERO-018', tramo: null });
    await screen.findByText(/El CERO 18 no tiene caja asignada/);
    fireEvent.click(screen.getByRole('button', { name: 'Selecciona un equipo' }));
    expect(screen.getByRole('dialog', { name: 'Elegir equipo' })).toBeTruthy();
  });

  it('un CERO de banco elegido desde el árbol (no fijado) conserva su ficha y no consulta el lugar', async () => {
    const urls = montarC({ linea: null, banco: 'DISPONIBLES', cero: 'CERO-060', tramo: null });
    await waitFor(() => expect(screen.getByText('Resumen')).toBeTruthy());
    expect(screen.queryByText(/no tiene caja asignada/)).toBeNull();
    expect(urls.some((u) => u.includes('/api/periodo/cero'))).toBe(false);
  });
});
