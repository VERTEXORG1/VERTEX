import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

/* Programa de producción (boceto E6c): tabla, recuadros, detalle, clave + nota y carga pegada. */

const b64 = (o: object) => btoa(JSON.stringify(o)).replace(/=+$/, '');
const tokenAdmin = () => `${b64({ alg: 'none' })}.${b64({ userId: '1', username: 'admin.demo', rol: ['ADMINISTRADOR'], exp: Math.floor(Date.now() / 1000) + 3600 })}.x`;
const respuesta = (cuerpo: unknown, status = 200) => ({ ok: status < 400, status, json: async () => cuerpo });

const LOTE = {
  lote_id: 2,
  codigo: 'LT-00002',
  producto: 'Piedra Gris',
  formato: '60×120',
  area_m2: 0.72,
  linea: 2,
  estado: 'EN_PROCESO',
  inicio_prog: '2026-11-27T11:00:00.000Z',
  fin_prog: '2026-11-29T11:00:00.000Z',
  m2_programados: 4300.5,
  adelantado: false,
  pendiente: true,
};
const RECUADROS = { m2_programados: 4300.5, piezas: 8461.5, m2_sensor: 3046.14, m2_primera: 3050, m2_segunda: 60, m2_rotura: 42, horas: 411.8, ah: 2180.3 };
const TRAMO = {
  tramo_id: 3,
  numero: 1,
  formato: '60×120',
  area_m2: 0.72,
  inicio_clic: '2026-11-27T11:47:00.000Z',
  inicio_por: 'dir.produccion',
  inicio_nota: 'Arranque normal del lote.',
  inicio_real: '2026-11-27T11:48:00.000Z',
  inicio_fuente: 'PAQUETE',
  cierre_tipo: null,
  cierre_clic: null,
  cierre_por: null,
  cierre_nota: null,
  fin_real: null,
  fin_fuente: null,
  piezas_prom: 100,
  m2_prom: 72,
  perdida: 2,
  obstruido_s: 2.41,
  horas: 20,
  ah: 100,
  sellado_en: null,
  hash: null,
  m2_primera: null,
  m2_segunda: null,
  m2_rotura: null,
  m2_nota: null,
  m2_por: null,
  m2_en: null,
  cajas: [
    { caja_codigo: 'L2-C01', posicion: 1, cero_codigo: 'CERO-015', piezas: 101, m2: 72.72, perdida: 0, obstruido_s: 2.4, horas: 10, ah: 50 },
    { caja_codigo: 'L2-C02', posicion: 2, cero_codigo: 'CERO-017', piezas: 99, m2: 71.28, perdida: 2, obstruido_s: 2.42, horas: 10, ah: 50 },
  ],
};
const DETALLE = {
  lote: { ...LOTE, creado_en: '', creado_por: 'dir.produccion', cancelado_en: null, cancelado_por: null, cancelado_nota: null, atraso_inicio_min: 48, atraso_fin_min: null, en_proceso_linea: null, anteriores: null },
  tramos: [TRAMO],
  movimientos: [],
  recuadros: { m2_programados: 4300.5, piezas: 100, m2_sensor: 72, m2_primera: null, m2_segunda: null, m2_rotura: null, horas: 20, ah: 100 },
};

let llamadas: { url: URL; init?: RequestInit }[] = [];

function simular(extra: (url: URL, init?: RequestInit) => unknown = () => undefined) {
  llamadas = [];
  vi.stubGlobal(
    'fetch',
    vi.fn(async (entrada: string, init?: RequestInit) => {
      const url = new URL(entrada);
      llamadas.push({ url, init });
      const r = extra(url, init);
      if (r !== undefined) return respuesta(r);
      if (url.pathname === '/api/produccion/lotes') return respuesta({ lotes: [LOTE], recuadros: RECUADROS });
      if (url.pathname === '/api/produccion/lotes/2') return respuesta(DETALLE);
      return respuesta({ error: 'no' }, 404);
    }),
  );
}

async function montar() {
  const { ProduccionPage } = await import('./ProduccionPage');
  render(<ProduccionPage />);
  await screen.findByText('LT-00002');
}

beforeEach(() => {
  sessionStorage.clear();
  sessionStorage.setItem('vx_token', tokenAdmin());
  vi.resetModules();
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

describe('Programa de producción', () => {
  it('muestra la tabla y los 8 recuadros vacíos con «Sin seleccionar»', async () => {
    simular();
    await montar();
    expect(screen.getAllByText('EN PROCESO').length).toBe(2); // la fila y la opción del filtro
    expect(screen.getByText('· pendiente')).toBeTruthy();
    expect(screen.getByText('Corriente (A·h)')).toBeTruthy();
    expect(document.querySelectorAll('[class^="_card_"]').length).toBe(8);
    expect(screen.getAllByText('Sin seleccionar').length).toBe(8);
    expect(screen.queryByText('4.301')).toBeNull(); // los totales generales ya no se muestran
    expect(screen.queryByRole('button', { name: 'Trazabilidad del lote' })).toBeNull();
  });

  it('un clic selecciona el lote: fila en gris, casillas con sus valores y la flecha; la flecha abre el detalle', async () => {
    simular();
    await montar();
    const fila = screen.getByText('LT-00002').closest('tr')!;
    fireEvent.click(fila);
    expect(fila.getAttribute('aria-selected')).toBe('true');
    expect(fila.className).toMatch(/selec/);
    expect(await screen.findByText('4.301')).toBeTruthy(); // m² programados del lote
    expect(screen.queryByText('Sin seleccionar')).toBeNull();
    expect(screen.queryByRole('dialog', { name: 'Detalle del lote' })).toBeNull();
    const flecha = screen.getByRole('button', { name: 'Trazabilidad del lote' });
    expect(flecha.getAttribute('data-ayuda')).toBe('Trazabilidad del lote');
    fireEvent.click(flecha);
    expect(await screen.findByRole('dialog', { name: 'Detalle del lote' })).toBeTruthy();
    // Cerrar el detalle conserva la selección
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar ✕' }));
    expect(screen.queryByRole('dialog', { name: 'Detalle del lote' })).toBeNull();
    expect(fila.getAttribute('aria-selected')).toBe('true');
  });

  it('el filtro de estado viaja a la API', async () => {
    simular();
    await montar();
    fireEvent.click(screen.getByRole('button', { name: 'SUSPENDIDO' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.searchParams.get('estado') === 'DETENIDO')).toBe(true));
    expect(screen.getByRole('button', { name: 'SUSPENDIDO' }).getAttribute('aria-current')).toBe('true');
    fireEvent.click(screen.getByRole('button', { name: 'Todos los estados' }));
    await waitFor(() => expect(llamadas[llamadas.length - 1].url.searchParams.get('estado')).toBeNull());
  });

  it('el árbol ofrece los 6 estados, sin Detenido ni Terminado', async () => {
    simular();
    await montar();
    for (const n of ['PROGRAMADO', 'EN PROCESO', 'SUSPENDIDO', 'EN TRANSICIÓN', 'CERRADO', 'CANCELADO']) expect(screen.getByRole('button', { name: n })).toBeTruthy();
    expect(screen.queryByText(/detenido|terminado/i)).toBeNull();
  });

  it('un lote en transición muestra su insignia propia; el mes elegido viaja como mes', async () => {
    simular((url) =>
      url.pathname === '/api/produccion/lotes'
        ? { lotes: [{ ...LOTE, condicion: 'EN_TRANSICION', estado_codigo: 'EN_TRANSICION', estado_mostrado: 'En transición' }], recuadros: RECUADROS }
        : undefined,
    );
    await montar();
    expect(document.querySelector('[class*="tEN_TRANSICION"]')?.textContent).toBe('EN TRANSICIÓN');
    fireEvent.change(screen.getByLabelText('Mes que se ve'), { target: { value: '2026-08' } });
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes' && l.url.searchParams.get('mes') === '2026-08')).toBe(true));
    fireEvent.click(screen.getByText('LT-00002').closest('tr')!);
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2' && l.url.searchParams.get('mes') === '2026-08')).toBe(true));
  });

  it('la columna: Pegar programa, Líneas y Estados como árbol que se pliega, y el filtro de línea viaja a la API', async () => {
    simular();
    await montar();
    const col = screen.getByRole('complementary', { name: 'Programa de producción' });
    expect(within(col).getByRole('button', { name: 'Pegar programa' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Cargar Excel' })).toBeNull();
    expect(within(col).getByRole('button', { name: 'Todas las líneas' })).toBeTruthy();
    expect(within(col).getByRole('button', { name: 'Todos los estados' })).toBeTruthy();
    // La flecha pliega «Estados» y la deja cerrada
    fireEvent.click(within(col).getByRole('button', { name: 'Cerrar Estados' }));
    expect(within(col).queryByRole('button', { name: 'Todos los estados' })).toBeNull();
    fireEvent.click(within(col).getByRole('button', { name: 'Línea 3' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.searchParams.get('linea') === '3')).toBe(true));
    expect(within(col).getByRole('button', { name: 'Línea 3' }).getAttribute('aria-current')).toBe('true');
    expect(within(col).getByRole('button', { name: 'Cerrar sesión' })).toBeTruthy();
  });

  it('abre el detalle: atraso, tramo con su tabla de CEROS y pérdida', async () => {
    simular();
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    await within(panel).findByText('Tramo 1 · abierto');
    expect(within(panel).getByText(/inició 48 min tarde/)).toBeTruthy();
    expect(within(panel).getByText('CERO-017')).toBeTruthy();
    expect(within(panel).queryByText(/Faltan m²/)).toBeNull();
  });

  it('EN PROCESO: Suspender, Cancelar y Cerrar bajo el último tramo; Suspender pide m², clave y nota y los envía juntos', async () => {
    simular((url, init) => (url.pathname.endsWith('/accion') && init?.method === 'POST' ? { estado: 'DETENIDO', tramo_numero: 1 } : undefined));
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    const acts = await within(panel).findByLabelText('Acciones del tramo 1');
    expect(within(acts).getAllByRole('button').map((b) => b.textContent)).toEqual(['Suspender lote', 'Cancelar lote', 'Cerrar lote']);
    expect(within(panel).queryByLabelText('m² de primera')).toBeNull();
    expect(within(panel).queryByRole('button', { name: 'Guardar' })).toBeNull();

    // «Salir ✕» cierra la ventana sin grabar nada
    fireEvent.click(within(acts).getByRole('button', { name: 'Suspender lote' }));
    let dlg = await screen.findByRole('dialog', { name: 'Suspender lote · LT-00002' });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Salir sin grabar' }));
    expect(screen.queryByRole('dialog', { name: 'Suspender lote · LT-00002' })).toBeNull();
    expect(llamadas.some((l) => l.init?.method === 'POST')).toBe(false);

    fireEvent.click(within(acts).getByRole('button', { name: 'Suspender lote' }));
    dlg = await screen.findByRole('dialog', { name: 'Suspender lote · LT-00002' });
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'Falta insumo: esmalte blanco' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    expect(await within(dlg).findByRole('alert')).toHaveProperty('textContent', 'Digita los tres valores de m² (cero o más).');
    expect(llamadas.some((l) => l.url.pathname.endsWith('/accion'))).toBe(false);

    // Coherencia sin margen: 50 + 10 + 2 = 62 <= 72 medidos, sin aviso; 3.152 > 72, aviso rojo que no bloquea
    fireEvent.change(within(dlg).getByLabelText('m² de primera'), { target: { value: '50' } });
    fireEvent.change(within(dlg).getByLabelText('m² de segunda'), { target: { value: '10' } });
    fireEvent.change(within(dlg).getByLabelText('m² de rotura'), { target: { value: '2' } });
    expect(within(dlg).queryByText(/No coincide/)).toBeNull();
    fireEvent.change(within(dlg).getByLabelText('m² de primera'), { target: { value: '3050' } });
    fireEvent.change(within(dlg).getByLabelText('m² de segunda'), { target: { value: '60' } });
    fireEvent.change(within(dlg).getByLabelText('m² de rotura'), { target: { value: '42' } });
    expect(within(dlg).getByRole('status').textContent).toBe('No coincide: declaras 3.152,0 m² y la línea midió 72,0 m². Explica la diferencia en la nota.');
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2/accion')).toBe(true));
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/lotes/2/accion')!;
    expect(JSON.parse(String(envio.init?.body))).toEqual({
      accion: 'DETENER',
      nota: 'Falta insumo: esmalte blanco',
      password_actual: 'secreta',
      m2_primera: 3050,
      m2_segunda: 60,
      m2_rotura: 42,
    });
    expect(await screen.findByText(/Lote suspendido/)).toBeTruthy();
  });

  it('EN PROCESO: Cancelar lote envía CANCELAR con los m²', async () => {
    simular((url, init) => (url.pathname.endsWith('/accion') && init?.method === 'POST' ? { estado: 'CANCELADO', tramo_numero: 1 } : undefined));
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    const acts = await within(panel).findByLabelText('Acciones del tramo 1');
    fireEvent.click(within(acts).getByRole('button', { name: 'Cancelar lote' }));
    const dlg = await screen.findByRole('dialog', { name: 'Cancelar lote · LT-00002' });
    fireEvent.change(within(dlg).getByLabelText('m² de primera'), { target: { value: '300' } });
    fireEvent.change(within(dlg).getByLabelText('m² de segunda'), { target: { value: '15' } });
    fireEvent.change(within(dlg).getByLabelText('m² de rotura'), { target: { value: '0' } });
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'Rotura del molde de la prensa' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2/accion')).toBe(true));
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/lotes/2/accion')!;
    expect(JSON.parse(String(envio.init?.body))).toEqual({
      accion: 'CANCELAR',
      nota: 'Rotura del molde de la prensa',
      password_actual: 'secreta',
      m2_primera: 300,
      m2_segunda: 15,
      m2_rotura: 0,
    });
    expect(await screen.findByText(/Lote cancelado con los m² del tramo 1/)).toBeTruthy();
  });

  it('DETENIDO: Reanudar, Cancelar y Cerrar abajo; Reanudar muestra los m² llenos y bloqueados y no los envía', async () => {
    const cerrado = { ...TRAMO, cierre_tipo: 'DETENER', cierre_clic: '2026-11-28T08:19:00.000Z', m2_primera: 3050, m2_segunda: 60, m2_rotura: 42, m2_por: 'dir.produccion', m2_en: '2026-11-28T08:19:00.000Z' };
    const detenido = { ...LOTE, estado: 'DETENIDO', pendiente: false };
    simular((url, init) => {
      if (url.pathname === '/api/produccion/lotes') return { lotes: [detenido], recuadros: RECUADROS };
      if (url.pathname === '/api/produccion/lotes/2') return { ...DETALLE, lote: { ...DETALLE.lote, estado: 'DETENIDO' }, tramos: [cerrado] };
      if (url.pathname.endsWith('/accion') && init?.method === 'POST') return { estado: 'EN_PROCESO', tramo_numero: 2 };
      return undefined;
    });
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    const acts = await within(panel).findByLabelText('Acciones del tramo 1');
    expect(within(acts).getAllByRole('button').map((b) => b.textContent)).toEqual(['Reanudar lote', 'Cancelar lote', 'Cerrar lote']);
    // Línea de m² del tramo con el motivo de cierre; en rojo porque 3.152 declarados > 72 medidos
    const linea = within(panel).getByLabelText('m² del tramo 1');
    expect(linea.className).toMatch(/noco/);
    expect(linea.textContent).toContain('primera 3.050,0 · segunda 60,0 · rotura 42,0 · total 3.152,0');
    expect(linea.textContent).toContain('No coincide: declaras 3.152,0 m² y la línea midió 72,0 m².');
    expect(linea.textContent).toContain('Suspendido');
    fireEvent.click(within(acts).getByRole('button', { name: 'Reanudar lote' }));
    const dlg = await screen.findByRole('dialog', { name: 'Reanudar lote · LT-00002' });
    expect(within(dlg).getByLabelText('Acumulado del lote').textContent).toBe('Acumulado del lote (1 tramo): primera 3.050,0 · segunda 60,0 · rotura 42,0');
    const primera = within(dlg).getByLabelText('m² de primera') as HTMLInputElement;
    expect(primera.value).toBe('3050');
    expect(primera.disabled).toBe(true);
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'Llegó el esmalte, se reanuda' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2/accion')).toBe(true));
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/lotes/2/accion')!;
    expect(JSON.parse(String(envio.init?.body))).toEqual({ accion: 'REANUDAR', nota: 'Llegó el esmalte, se reanuda', password_actual: 'secreta' });
  });

  it('TERMINADO: solo consulta, sin «Guardar m²» aunque el tramo no tenga m²; formato sin m²/pieza', async () => {
    const cerrado = { ...TRAMO, cierre_tipo: 'FINALIZAR', cierre_clic: '2026-11-28T08:19:00.000Z' };
    const terminado = { ...LOTE, estado: 'TERMINADO', pendiente: false };
    simular((url) => {
      if (url.pathname === '/api/produccion/lotes') return { lotes: [terminado], recuadros: RECUADROS };
      if (url.pathname === '/api/produccion/lotes/2') return { ...DETALLE, lote: { ...DETALLE.lote, estado: 'TERMINADO' }, tramos: [cerrado] };
      return undefined;
    });
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    expect(await within(panel).findByText('Lote cerrado: solo consulta; sus datos y m² ya no se modifican.')).toBeTruthy();
    expect(within(panel).queryByRole('button', { name: /Guardar m²/ })).toBeNull();
    expect(within(panel).queryByLabelText('Acciones del tramo 1')).toBeNull();
    expect(within(panel).queryByText(/m²\/pieza/)).toBeNull();
  });

  it('fila de resumen del tramo y aumento anómalo de piezas', async () => {
    const cajas = [...TRAMO.cajas, { caja_codigo: 'L2-C03', posicion: 3, cero_codigo: 'CERO-019', piezas: 120, m2: 86.4, perdida: -21, obstruido_s: 2.4, horas: 10, ah: 50 }];
    simular((url) => (url.pathname === '/api/produccion/lotes/2' ? { ...DETALLE, tramos: [{ ...TRAMO, cajas }] } : undefined));
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    fireEvent.click(await screen.findByRole('button', { name: 'Trazabilidad del lote' }));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    const res = await within(panel).findByLabelText('Resumen del tramo 1');
    expect(res.textContent).toBe('Formato 60×120 · Obstruido 2,41 s/pieza · Piezas (sensor) 100 · m² según sensor 72 · Horas 20,0 · Corriente 100,0 A·h');
    const anom = within(panel).getByTitle('aumento anómalo');
    expect(anom.textContent).toContain('120');
    expect(within(panel).getAllByTitle('aumento anómalo').length).toBe(1);
  });

  it('un lote DETENIDO muestra Reanudar en su fila (clave + nota)', async () => {
    const detenido = { ...LOTE, estado: 'DETENIDO', pendiente: false };
    simular((url, init) => {
      if (url.pathname === '/api/produccion/lotes') return { lotes: [detenido], recuadros: RECUADROS };
      if (url.pathname.endsWith('/accion') && init?.method === 'POST') return { estado: 'EN_PROCESO', tramo_numero: 2 };
      return undefined;
    });
    await montar();
    fireEvent.click(screen.getByRole('button', { name: 'Reanudar' }));
    expect(screen.queryByRole('dialog', { name: 'Detalle del lote' })).toBeNull();
    const dlg = await screen.findByRole('dialog', { name: 'Reanudar lote LT-00002' });
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'Llegó el esmalte, se reanuda' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    await waitFor(() => expect(llamadas.some((l) => l.url.pathname === '/api/produccion/lotes/2/accion')).toBe(true));
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/lotes/2/accion')!;
    expect(JSON.parse(String(envio.init?.body))).toEqual({ accion: 'REANUDAR', nota: 'Llegó el esmalte, se reanuda', password_actual: 'secreta' });
  });

  it('Pegar programa: pega, ve la vista previa y confirma con la clave', async () => {
    const previa = {
      resumen: { filas: 2, validas: 1, con_aviso: 1, rechazadas: 1, codigo_desde: 'LT-00007', codigo_hasta: 'LT-00007', cargadas: 0 },
      filas: [
        { fila: 1, producto: 'Diamante', formato: '60×60', linea_txt: '3', inicio: '2026-12-10T11:00:00.000Z', fin: '2026-12-11T23:00:00.000Z', inicio_txt: '', fin_txt: '', m2: 3200, m2_txt: '3.200', estado: 'AVISO', mensaje: 'producto nuevo', codigo: 'LT-00007' },
        { fila: 2, producto: 'Malo', formato: 'abc', linea_txt: '9', inicio: null, fin: null, inicio_txt: 'x', fin_txt: 'y', m2: null, m2_txt: '-3', estado: 'RECHAZADA', mensaje: 'linea "9" no valida', codigo: null },
      ],
    };
    simular((url) => {
      if (url.pathname === '/api/produccion/programa/validar') return previa;
      if (url.pathname === '/api/produccion/programa') return { ...previa, resumen: { ...previa.resumen, cargadas: 1 } };
      return undefined;
    });
    await montar();
    fireEvent.click(screen.getByRole('button', { name: 'Pegar programa' }));
    fireEvent.change(screen.getByLabelText('Filas del programa pegadas'), { target: { value: 'Diamante\t60x60\t3\t10/12/2026 06:00\t11/12/2026 18:00\t3.200' } });
    fireEvent.click(screen.getByRole('button', { name: 'Vista previa' }));
    expect(await screen.findByText(/1 fila rechazada/)).toBeTruthy();
    expect(screen.getAllByText('LT-00007').length).toBeGreaterThan(0);
    fireEvent.click(screen.getByRole('button', { name: 'Confirmar carga' }));
    const dlg = await screen.findByRole('dialog', { name: 'Confirmar carga del programa' });
    expect(within(dlg).queryByLabelText(/Nota/)).toBeNull();
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar carga' }));
    expect(await screen.findByText(/1 lote nuevo PROGRAMADO \(LT-00007\)/)).toBeTruthy();
    const envio = llamadas.find((l) => l.url.pathname === '/api/produccion/programa')!;
    expect(JSON.parse(String(envio.init?.body)).password_actual).toBe('secreta');
  });
});
