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
  it('muestra la tabla, el estado legible y los 8 recuadros', async () => {
    simular();
    await montar();
    expect(screen.getAllByText('EN PROCESO').length).toBe(2); // la fila y la opción del filtro
    expect(screen.getByText('· pendiente')).toBeTruthy();
    expect(screen.getByText('4.301')).toBeTruthy(); // 4300,5 redondeado
    expect(screen.getByText('Corriente (A·h)')).toBeTruthy();
    expect(document.querySelectorAll('[class^="_card_"]').length).toBe(8);
  });

  it('el filtro de estado viaja a la API', async () => {
    simular();
    await montar();
    fireEvent.change(screen.getByLabelText('Estado'), { target: { value: 'DETENIDO' } });
    await waitFor(() => expect(llamadas.some((l) => l.url.searchParams.get('estado') === 'DETENIDO')).toBe(true));
  });

  it('abre el detalle: atraso, tramo con su tabla de CEROS y pérdida', async () => {
    simular();
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    await within(panel).findByText('Tramo 1 · abierto');
    expect(within(panel).getByText(/inició 48 min tarde/)).toBeTruthy();
    expect(within(panel).getByText('CERO-017')).toBeTruthy();
    expect(within(panel).getByText('Faltan m² de primera, segunda y rotura en el tramo 1.')).toBeTruthy();
  });

  it('m² + Pausar: Guardar ofrece opciones, pide clave y nota y envía m² y acción juntos', async () => {
    simular((url, init) => (url.pathname.endsWith('/accion') && init?.method === 'POST' ? { estado: 'DETENIDO', tramo_numero: 1 } : undefined));
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
    const panel = await screen.findByRole('dialog', { name: 'Detalle del lote' });
    await within(panel).findByText('Tramo 1 · abierto');
    expect(within(panel).queryByRole('button', { name: 'Detener' })).toBeNull();
    fireEvent.change(within(panel).getByLabelText('m² de primera'), { target: { value: '3050' } });
    fireEvent.change(within(panel).getByLabelText('m² de segunda'), { target: { value: '60' } });
    fireEvent.change(within(panel).getByLabelText('m² de rotura'), { target: { value: '42' } });
    fireEvent.click(within(panel).getByRole('button', { name: 'Guardar' }));

    // Cancelar cierra la ventana sin grabar nada (no cancela el lote)
    let op = await screen.findByRole('dialog', { name: '¿Qué hacer con el lote?' });
    fireEvent.click(within(op).getByRole('button', { name: 'Cancelar' }));
    expect(screen.queryByRole('dialog', { name: '¿Qué hacer con el lote?' })).toBeNull();
    expect(llamadas.some((l) => l.init?.method === 'POST')).toBe(false);

    fireEvent.click(within(panel).getByRole('button', { name: 'Guardar' }));
    op = await screen.findByRole('dialog', { name: '¿Qué hacer con el lote?' });
    expect(within(op).getByRole('button', { name: 'Cerrar lote' })).toBeTruthy();
    fireEvent.click(within(op).getByRole('button', { name: 'Pausar lote' }));
    const dlg = await screen.findByRole('dialog', { name: 'Pausar lote · LT-00002' });
    fireEvent.change(within(dlg).getByLabelText('Clave'), { target: { value: 'secreta' } });
    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'corta' } });
    fireEvent.click(within(dlg).getByRole('button', { name: 'Confirmar' }));
    expect(await within(dlg).findByRole('alert')).toHaveProperty('textContent', 'La nota es obligatoria (mínimo 10 caracteres).');
    expect(llamadas.some((l) => l.url.pathname.endsWith('/accion'))).toBe(false);

    fireEvent.change(within(dlg).getByLabelText(/Nota/), { target: { value: 'Falta insumo: esmalte blanco' } });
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
    expect(llamadas.some((l) => l.url.pathname.includes('/tramos/'))).toBe(false);
    expect(await screen.findByText(/Lote pausado \(DETENIDO\)/)).toBeTruthy();
  });

  it('fila de resumen del tramo y aumento anómalo de piezas', async () => {
    const cajas = [...TRAMO.cajas, { caja_codigo: 'L2-C03', posicion: 3, cero_codigo: 'CERO-019', piezas: 120, m2: 86.4, perdida: -21, obstruido_s: 2.4, horas: 10, ah: 50 }];
    simular((url) => (url.pathname === '/api/produccion/lotes/2' ? { ...DETALLE, tramos: [{ ...TRAMO, cajas }] } : undefined));
    await montar();
    fireEvent.click(screen.getByText('LT-00002'));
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

  it('Cargar Excel: pega, ve la vista previa y confirma con la clave', async () => {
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
    fireEvent.click(screen.getByRole('button', { name: 'Cargar Excel' }));
    fireEvent.change(screen.getByLabelText('Filas pegadas desde Excel'), { target: { value: 'Diamante\t60x60\t3\t10/12/2026 06:00\t11/12/2026 18:00\t3.200' } });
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
