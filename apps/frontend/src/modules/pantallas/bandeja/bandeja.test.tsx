import { construirPermisos, ContextoPermisos } from '../../auth/permisos';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { ArbolData } from '../../../contracts/arbol';
import type { CasoBandeja, RespuestaBandeja, SerieCaso } from '../../../contracts/bandeja';
import { BandejaVista } from '../PantallaBandeja';
import { FranjaProvider, RanuraFranja } from '../franja';
import { etiquetaCorta, etiquetaHora } from './datosBandeja';

afterEach(cleanup);

const cz = (n: number, caja: string | null, estado: string | null = 'MARCHA') => ({
  codigo: `CERO-0${n}`, caja_codigo: caja, nodo_mac: caja ? `mac-${caja}` : null, estado, lote: null, rssi: -60, rssi_ts: '2026-07-31T15:00:00Z',
});
const ARBOL: ArbolData = {
  actualizado: '2026-07-31T15:00:00Z',
  lineas: [{ numero: 2, nombre: 'Línea 2', ceros: [cz(15, 'L2-C01'), cz(17, 'L2-C02', 'PARO')], tramos: [{ numero: 1, activo: true, caja_codigo: 'L2-C01', nodo_mac: 'mac-L2-C01' }] }],
  fuera: [{ clave: 'DISPONIBLES', nombre: 'Disponibles', ceros: [cz(60, null, null)] }],
};
const eqs = [{ codigo: 'CERO-015', nombre: 'x', sistema: '2', caja: 'L2-C01', toma: 1 }];

const caso = (o: Partial<CasoBandeja>): CasoBandeja => ({
  id: 'PA:1', origen: 'PARO', tipo: 'paro', grupo: 'paro', grafica: 'arranque', instante: '2026-07-10T15:05:00Z', fin: null,
  titulo: 'Paro sin causa: CERO-015', detalle: 'Falla oC · 23 min', cabecera: 'Sobrecorriente', linea: 2, caja: 'L2-C01', cero: 'CERO-015', posicion_en_caja: 1, punto: 1, inversor_num: 11, rol: 'BOMBA',
  resuelto: false, prioridad: null, minutosParo: 23, causaSugeridaId: 1, causaId: null, refuerzos: null, frecuencia: null, lote: null,
  costo: { m2Perdidos: null, precioM2: null, total: null }, ...o,
});
const CAUSAS = [{ id: 1, codigo: 'ATAS', nombre: 'Atascamiento de bomba' }, { id: 2, codigo: 'SEDI', nombre: 'Sedimentación' }, { id: 3, codigo: 'SOSP', nombre: 'Sospecha de defecto (retirado y reemplazado)' }];
const DATOS: RespuestaBandeja = {
  verCostos: true,
  periodo: { desde: null, hasta: null },
  causas: CAUSAS,
  casos: [
    caso({}),
    caso({ id: 'EV:2', origen: 'EVENTO_INVERSOR', tipo: 'adv', grupo: 'adv', grafica: 'temp', titulo: 'Temperatura alta en CERO-015', detalle: '78,4 °C', cabecera: 'Temperatura alta', minutosParo: null, refuerzos: 2 }),
    caso({ id: 'EV:3', origen: 'EVENTO_INVERSOR', tipo: 'frec', grupo: 'adv', grafica: 'frec', titulo: 'Cambio de frecuencia: CERO-015', detalle: '52,0 → 48,5 Hz', cabecera: 'Cambio de frecuencia', minutosParo: null,
      frecuencia: { antesHz: 52, despuesHz: 48.5, origen: 'DESCONOCIDO', motivo: null, caudalLh: null } }),
    caso({ id: 'PA:9', titulo: 'Paro resuelto CERO-015', cabecera: 'Atasco', resuelto: true, causaId: 2,
      cierre: { usuario: 'Ana Gómez', en: '2026-07-10T16:00:00Z', nota: 'Se limpió <b>filtro</b>', descartado: false, automatico: false } }),
  ],
  pareto: [{ causa: 'Atascamiento de bomba', minutos: 412 }, { causa: 'Sedimentación', minutos: 214 }],
};
const SERIE: SerieCaso = {
  casoId: 'PA:1', grafica: 'arranque', titulo: 'CORRIENTE AL ARRANCAR · CERO-015 · L2-C01', unidad: 'A', umbral: { valor: 8.2, texto: 'umbral 1,6 × típica' },
  puntos: [{ t: '2026-07-10T15:00:00Z', v: 0 }, { t: '2026-07-10T15:01:00Z', v: 6.6 }, { t: '2026-07-10T15:02:00Z', v: 5.1 }], marca: { t: '2026-07-10T15:01:00Z', texto: '6,6 A' },
};
const montar = (datos: RespuestaBandeja | null, extra: Partial<React.ComponentProps<typeof BandejaVista>> = {}) =>
  render(<FranjaProvider><RanuraFranja /><BandejaVista arbol={ARBOL} equipos={eqs} datos={datos} puedeGuardar {...extra} /></FranjaProvider>);

/** Abre la ventana flotante de un caso (clic en su «por revisar») */
const abrir = (container: HTMLElement, id = 'PA:1') => fireEvent.click(container.querySelector(`[data-bjflot="${id}"]`) as Element);

describe('Bandeja (reproducción del boceto con datos reales)', () => {
  it('Anomalías: solo lo pendiente, con su etiqueta; lo cerrado va al historial «De la señal al costo»', () => {
    const { container } = montar(DATOS, { serie: SERIE });
    const filas = container.querySelectorAll('.li');
    expect(filas).toHaveLength(3);
    expect((filas[0].querySelector('span') as HTMLElement).textContent).toBe('■');
    expect((filas[0].querySelector('span') as HTMLElement).style.color).toBe('rgb(255, 84, 104)');
    expect((filas[1].querySelector('span') as HTMLElement).textContent).toBe('▲');
    expect((filas[2].querySelector('span') as HTMLElement).textContent).toBe('≈');
    expect(Array.from(filas).map((f) => f.querySelector('.chip')?.textContent)).toEqual(['por revisar', 'por revisar', 'por revisar']);
    expect(container.querySelector('#blist')?.textContent).not.toContain('Paro resuelto CERO-015');
    const h = container.querySelectorAll('.hist1 .hfila');
    expect(h).toHaveLength(1);
    expect(h[0].textContent).toContain('Paro resuelto CERO-015');
    expect(h[0].textContent).toContain('por sedimentación');
    expect(h[0].textContent).toContain('cerró: Ana Gómez, ');
  });
  it('en revisión en la lista; en el historial «descartada», «por <causa>» y «Carga automática»', () => {
    const d = { ...DATOS, casos: [
      caso({ id: 'PA:1', enRevision: true }),
      caso({ id: 'PA:2', titulo: 'Desc', resuelto: true, cierre: { usuario: 'x', en: '2026-07-10T16:00:00Z', nota: 'No era un paro', descartado: true, automatico: false } }),
      caso({ id: 'PA:3', titulo: 'Auto', resuelto: true, causaId: 1, cierre: { usuario: null, en: '2026-07-10T16:00:00Z', nota: null, descartado: false, automatico: true } }),
    ] };
    const { container } = montar(d);
    expect(Array.from(container.querySelectorAll('.li')).map((f) => f.querySelector('.chip')?.textContent)).toEqual(['en revisión']);
    const h = Array.from(container.querySelectorAll('.hist1 .hfila')).map((f) => f.textContent ?? '');
    expect(h).toHaveLength(2);
    const auto = h.find((t) => t.startsWith('Auto'))!;
    expect(auto).toContain('por atascamiento de bomba');
    expect(auto).toContain('cerró: Carga automática, ');
    const desc = h.find((t) => t.startsWith('Desc'))!;
    expect(desc).toContain('descartada');
    expect(desc).toContain('cerró: x, ');
  });
  it('un cerrado sin causa ni descarte dice «en revisión» en el historial; sin cerradas, un texto', () => {
    const a = montar({ ...DATOS, casos: [caso({}), caso({ id: 'PA:5', resuelto: true, causaId: null, cierre: { usuario: 'Luis', en: '2026-07-10T16:00:00Z', nota: null, descartado: false, automatico: false } })] });
    expect(a.container.querySelector('.hist1 .hfila')?.textContent).toContain('en revisión · cerró: Luis');
    cleanup();
    const b = montar({ ...DATOS, casos: [caso({})] });
    expect(b.container.querySelector('.hist1')?.textContent).toBe('Sin alarmas cerradas en este período');
  });
  it('números de los filtros = lo que muestra la lista', () => {
    const { container } = montar(DATOS);
    const n = () => container.querySelectorAll('.li').length;
    const botones = () => Array.from(container.querySelectorAll('button.bjFil')).map((b) => b.textContent);
    expect(botones()).toEqual(['Todos · 3', 'Advertencias · 2', 'Paros · 1']);
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(n()).toBe(1);
    fireEvent.click(screen.getByText(/^Advertencias ·/));
    expect(n()).toBe(2);
    fireEvent.click(screen.getByText(/^Todos ·/));
    expect(n()).toBe(3);
  });
  it('elegir otro caso lo marca en la lista', () => {
    const { container } = montar(DATOS);
    fireEvent.click(screen.getByText('Temperatura alta en CERO-015'));
    expect(container.querySelector('.li.on b')?.textContent).toBe('Temperatura alta en CERO-015');
    expect(container.textContent).not.toContain('Refuerzos cumplidos');
  });
  it('filtro en 0: un texto en lugar de lista y detalle, nunca el dibujo del CERO', () => {
    const v = montar(DATOS, { linea: 5 });
    expect(v.container.querySelectorAll('.li')).toHaveLength(0);
    expect(v.container.textContent).toContain('No hay anomalías de la línea 5 en este período');
    cleanup();
    const w = montar(DATOS, { cero: 'CERO-099' });
    expect(w.container.textContent).toContain('No hay anomalías de CERO-099 en este período');
    expect(w.container.querySelector('.bjFil')).toBeTruthy();
    expect(w.container.querySelector('.caso')).toBeNull();
    expect(w.container.querySelector('svg.esc')).toBeNull();
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(w.container.textContent).toContain('No hay paros de CERO-099 en este período');
  });
  it('error de lectura: muestra el mensaje en lugar de «No hay anomalías»', () => {
    const { container } = montar(null, { error: 'No se pudo leer la Bandeja' });
    expect(screen.getByRole('alert').textContent).toBe('No se pudo leer la Bandeja');
    expect(container.textContent).not.toContain('No hay anomalías');
  });
  it('gráfica con la serie real; sin lecturas dice «Sin lecturas para este caso»', () => {
    const { container, rerender } = montar(DATOS, { serie: SERIE });
    expect(container.querySelector('.casod svg.sheet')).toBeTruthy();
    expect(container.querySelector('.casod')?.textContent).toContain('CORRIENTE AL ARRANCAR');
    expect(container.querySelector('.casod')?.textContent).toContain('umbral 1,6 × típica');
    rerender(<FranjaProvider><RanuraFranja /><BandejaVista arbol={ARBOL} equipos={eqs} datos={DATOS} serie={{ ...SERIE, puntos: [] }} /></FranjaProvider>);
    expect(container.querySelector('.casod svg.sheet')).toBeNull();
    expect(screen.getByText('Sin lecturas para este caso')).toBeTruthy();
  });
  it('lo que el contrato trae en null: la frase sin CERO y la causa sugerida «—»; se puede asignar CERO', () => {
    const { container } = montar({ ...DATOS, casos: [caso({ causaSugeridaId: null, lote: null, cero: null, caja: 'L2-C01', tipo: 'huerf', grafica: 'huerf', cabecera: 'Sesión huérfana', minutosParo: null })] });
    abrir(container);
    expect(container.querySelector('.bjFrase')?.textContent).toMatch(/^Paro sin causa · línea 2 · L2-C01 · /);
    expect(container.querySelector('#selCausa option')?.textContent).toBe('—');
    expect(screen.getByText('Asignar CERO')).toBeTruthy();
  });
  it('franja: el contenedor de fechas › línea › equipo y la subpestaña; con un CERO elegido los contadores son de ese CERO', () => {
    montar(DATOS, { caja: <div data-testid="caja-prueba">fechas › línea › equipo</div> });
    const fr = screen.getByTestId('franja-ranura');
    expect(fr.querySelector('.bjCaja [data-testid="caja-prueba"]')).toBeTruthy();
    expect(fr.querySelector('.bjAnom')).toBeNull();
    expect(Array.from(fr.querySelectorAll('.frSubs .frSub:not(.bjFil)')).map((b) => b.textContent)).toEqual(['Anomalías']);
    const fila = fr.querySelector('.frSubs')!;
    expect(fila.querySelector('.bjFilG')).toBeTruthy();
    expect(Array.from(fila.querySelectorAll('button.bjFil')).map((b) => (b.textContent ?? '').split(' · ')[0])).toEqual(['Todos', 'Advertencias', 'Paros']);
    expect(fr.querySelectorAll('.frSubs')).toHaveLength(1);
    cleanup();
    const { container } = montar(DATOS, { cero: 'CERO-015' });
    expect(container.querySelectorAll('.li')).toHaveLength(3);
    expect(container.querySelector('.lcol .seg')).toBeNull();
    expect(container.textContent).toContain('Paros · 1');
  });
  it('ventana flotante: no hay formulario bajo la figura; se abre con «por revisar» y trae la frase', () => {
    const { container } = montar(DATOS);
    expect(container.querySelector('.bjFlot')).toBeNull();
    expect(container.querySelector('#selCausa')).toBeNull();
    expect(container.querySelector('[data-bjg="anotar"]')).toBeNull();
    abrir(container);
    expect(container.querySelector('.bjFlot')).toBeTruthy();
    expect(container.querySelector('.bjFrase')?.textContent).toMatch(/^Paro sin causa en el CERO-015.* · línea 2 · L2-C01 · 10 jul 10:05$/);
    expect(container.querySelector('#selCausa')).toBeTruthy();
    expect(container.querySelector('[data-bjg="revision"]')).toBeTruthy();
    // la alarma es el título sin «: CERO…» ni « en CERO-…»
    cleanup();
    const o = montar({ ...DATOS, casos: [caso({ titulo: 'Sobretemperatura externa (oH2): CERO-015' })] });
    abrir(o.container);
    expect(o.container.querySelector('.bjFrase')?.textContent).toMatch(/^Sobretemperatura externa \(oH2\) en el CERO-015/);
    cleanup();
    const t = montar({ ...DATOS, casos: [caso({ titulo: 'Corriente alta en MT-056', cero: 'MT-056' })] });
    abrir(t.container);
    expect(t.container.querySelector('.bjFrase')?.textContent).toMatch(/^Corriente alta en el MT-056/);
  });
  it('la ventana flotante se cierra con ✕, Esc y mousedown fuera; no se abre en cerrados ni sin permiso', () => {
    const { container } = montar(DATOS);
    abrir(container);
    fireEvent.click(container.querySelector('[data-bjflotx]') as Element);
    expect(container.querySelector('.bjFlot')).toBeNull();
    abrir(container);
    fireEvent.keyDown(document, { key: 'Escape' });
    expect(container.querySelector('.bjFlot')).toBeNull();
    abrir(container);
    fireEvent.mouseDown(container.querySelector('.hist1') as Element);
    expect(container.querySelector('.bjFlot')).toBeNull();
    abrir(container);
    fireEvent.mouseDown(container.querySelector('.bjFlot') as Element);
    expect(container.querySelector('.bjFlot')).toBeTruthy();
    cleanup();
    const s = montar(DATOS, { puedeGuardar: false });
    expect(s.container.querySelector('[data-bjflot]')).toBeNull();
  });
  it('causas de FRECUENCIA solo salen en el selector si el caso tiene frecuencia', () => {
    const d = { ...DATOS, causas: [...CAUSAS, { id: 4, codigo: 'AJUS', nombre: 'Ajuste operativo', ambito: 'FRECUENCIA' }] };
    const { container } = montar(d);
    const ops = () => Array.from(container.querySelectorAll('#selCausa option')).map((o) => o.textContent);
    abrir(container, 'PA:1');
    expect(ops()).not.toContain('Ajuste operativo');
    abrir(container, 'EV:3');
    expect(ops()).toContain('Ajuste operativo');
  });
  it('elegir una causa habilita el disquete y la guarda; sin elegir el disquete está apagado; sin rol no hay selector', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'CERRADO', causaId: 3, nota: null });
    const onGuardado = vi.fn();
    const d = { ...DATOS, casos: [caso({ ultimaLectura: '2026-07-10T15:30:00Z' }), ...DATOS.casos.slice(1)] };
    const { container } = montar(d, { guardar, onGuardado });
    abrir(container);
    const disq = () => container.querySelector('[data-bjg="anotar"]') as HTMLButtonElement;
    expect(disq().disabled).toBe(true);
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: '3' } });
    expect(disq().disabled).toBe(false);
    fireEvent.click(disq());
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'ANOTAR', causaId: 3, hasta: '2026-07-10T15:30:00Z' });
    await waitFor(() => expect(onGuardado).toHaveBeenCalled());
    expect(screen.getByRole('status').textContent).toBe('Guardado');
    expect(container.querySelector('.bjFlot')).toBeNull();
    cleanup();
    const { container: c2 } = montar(DATOS, { puedeGuardar: false });
    expect(c2.querySelector('#selCausa')).toBeNull();
    for (const t of ['Crear revisión', 'Asignar CERO']) expect(screen.queryByText(t)).toBeNull();
  });
  it('«Descartar» es una opción del selector: se guarda con el disquete', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'DESCARTADO', causaId: null, nota: null });
    const { container } = montar(DATOS, { guardar });
    abrir(container);
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: 'descartar' } });
    fireEvent.click(container.querySelector('[data-bjg="anotar"]') as Element);
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'DESCARTAR', nota: 'Descartada desde la Bandeja' });
    await waitFor(() => expect(container.querySelector('.bjFlot')).toBeNull());
  });
  it('Crear revisión: nota opcional, en un formulario dentro de la ventana flotante', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'REVISION', causaId: null, nota: null });
    const { container } = montar(DATOS, { guardar });
    abrir(container);
    fireEvent.click(container.querySelector('[data-bjg="revision"]') as Element);
    expect(container.querySelector('.bjFlot #bjForm')).toBeTruthy();
    fireEvent.input(container.querySelector('#bjNota') as Element, { target: { value: 'revisar bomba' } });
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'REVISION', nota: 'revisar bomba' });
    await waitFor(() => expect(container.querySelector('#bjForm')).toBeNull());
    expect(container.querySelector('.bjFlot')).toBeNull();
  });
  it('Asignar CERO: solo en casos sin equipo; pide destino', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'ABIERTO', causaId: null, nota: null });
    const { container } = montar({ ...DATOS, casos: [caso({ cero: null }), ...DATOS.casos.slice(1)] }, { guardar });
    abrir(container);
    fireEvent.click(screen.getByText('Asignar CERO'));
    const opciones = Array.from(container.querySelectorAll('.bjFlot #bjDestino option')).map((o) => (o as HTMLOptionElement).value);
    expect(opciones).toContain('CERO-017');
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toBe('Elige el CERO destino');
    fireEvent.change(container.querySelector('#bjDestino') as Element, { target: { value: 'CERO-017' } });
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'ASIGNAR', ceroDestino: 'CERO-017' });
    await waitFor(() => expect(container.querySelector('#bjForm')).toBeNull());
  });
  it('un caso con CERO medido no ofrece «Asignar CERO»', () => {
    const { container } = montar(DATOS);
    abrir(container);
    expect(container.querySelector('[data-bjg="anotar"]')).toBeTruthy();
    expect(screen.queryByText('Asignar CERO')).toBeNull();
  });
  it('error del servidor: muestra su mensaje y no pierde lo escrito; no hay doble envío', async () => {
    let falla!: (e: Error) => void;
    const guardar = vi.fn().mockImplementation(() => new Promise((_, rej) => { falla = rej; }));
    const { container } = montar(DATOS, { guardar });
    abrir(container);
    fireEvent.click(container.querySelector('[data-bjg="revision"]') as Element);
    fireEvent.input(container.querySelector('#bjNota') as Element, { target: { value: 'revisar bomba' } });
    fireEvent.click(screen.getByText('Guardar'));
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledTimes(1);
    expect((screen.getByText('Guardar') as HTMLButtonElement).disabled).toBe(true);
    falla(new Error('El caso cambió, vuelve a cargar'));
    await waitFor(() => expect(screen.getByRole('alert').textContent).toBe('El caso cambió, vuelve a cargar'));
    expect((container.querySelector('#bjNota') as HTMLInputElement).value).toBe('revisar bomba');
    expect((screen.getByText('Guardar') as HTMLButtonElement).disabled).toBe(false);
  });
  it('historial: texto escapado y botón ampliar que alterna .ampliado', () => {
    const d = { ...DATOS, casos: [caso({}), caso({ id: 'PA:8', titulo: 'Paro <b>x</b>', resuelto: true, causaId: 2, cierre: { usuario: 'Ana', en: '2026-07-10T16:00:00Z', nota: null, descartado: false, automatico: false } })] };
    const { container } = montar(d);
    const f = container.querySelector('.hist1 .hfila') as HTMLElement;
    expect(f.textContent).toContain('Paro <b>x</b>');
    expect(f.querySelector('b')).toBeNull();
    expect(container.querySelector('.caso.ampliado')).toBeNull();
    fireEvent.click(container.querySelector('[data-bjamp]') as Element);
    expect(container.querySelector('.caso.ampliado')).toBeTruthy();
    fireEvent.click(container.querySelector('[data-bjamp]') as Element);
    expect(container.querySelector('.caso.ampliado')).toBeNull();
  });
  it('el CERO asignado a mano se dice en el detalle', () => {
    const { container } = montar({ ...DATOS, casos: [caso({ ceroAsignado: true })] });
    expect(container.querySelector('.caso')?.textContent).toContain('CERO asignado a mano');
  });
  it('horas en Colombia: relativas, «hoy», «ayer» y fecha', () => {
    const ahora = Date.parse('2026-07-10T20:00:00Z'); // 15:00 en Colombia
    expect(etiquetaCorta('2026-07-10T19:54:00Z', ahora)).toBe('hace 6 min');
    expect(etiquetaCorta('2026-07-10T17:00:00Z', ahora)).toBe('hace 3 h');
    expect(etiquetaCorta('2026-07-10T12:00:00Z', ahora)).toBe('hoy 07:00');
    expect(etiquetaCorta('2026-07-09T21:40:00Z', ahora)).toBe('ayer');
    expect(etiquetaHora('2026-07-10T15:05:00Z', ahora)).toBe('hoy 10:05');
    expect(etiquetaHora('2026-07-09T21:40:00Z', ahora)).toBe('ayer 16:40');
    expect(etiquetaHora('2026-07-01T15:05:00Z', ahora)).toBe('01/07 10:05');
    expect(etiquetaHora(null, ahora)).toBe('—');
  });

  it('clic en el fondo vacío quita el equipo; en una tarjeta, no; con formulario abierto, tampoco', () => {
    const onQuitarEquipo = vi.fn();
    const { container } = montar(DATOS, { cero: 'CERO-015', onQuitarEquipo });
    fireEvent.click(container.querySelector('.vxBandeja .li') as HTMLElement);
    fireEvent.click(container.querySelector('.caso') as HTMLElement);
    expect(onQuitarEquipo).not.toHaveBeenCalled();
    fireEvent.click(container.querySelector('.bjCuerpo') as HTMLElement);
    fireEvent.click(container.querySelector('.vxBandeja') as HTMLElement);
    expect(onQuitarEquipo).toHaveBeenCalledTimes(2);
    abrir(container);
    fireEvent.click(container.querySelector('[data-bjg="revision"]') as Element);
    fireEvent.click(container.querySelector('.bjCuerpo') as HTMLElement);
    expect(onQuitarEquipo).toHaveBeenCalledTimes(2);
  });
  it('tramo: el texto del filtro vacío dice «Tramo 3», no CERO', () => {
    const { container } = montar(DATOS, { cero: 'MT-003', nombreEq: 'Tramo 3' });
    expect(container.textContent).toContain('No hay anomalías de Tramo 3 en este período');
  });
});

describe('Bandeja según permisos', () => {
  const sinProp = (nivel: 'VER' | 'EDITAR', verCostos = true) =>
    render(<ContextoPermisos.Provider value={construirPermisos({ esAdmin: false, verCostos, niveles: { BANDEJA: nivel } })}><FranjaProvider><RanuraFranja /><BandejaVista arbol={ARBOL} equipos={eqs} datos={{ ...DATOS, verCostos }} /></FranjaProvider></ContextoPermisos.Provider>);

  it('con solo «Ver» no hay botones que guarden ni «por revisar» que abra la ventana', () => {
    const { container } = sinProp('VER');
    expect(container.querySelector('#bDescartar, [data-form], .btn.pri[data-accion], [data-bjflot]')).toBeNull();
    expect(container.textContent).not.toMatch(/Descartar caso|Crear revisión|Asignar CERO/);
  });

  it('con «Editar» el «por revisar» abre la ventana de causa', () => {
    const { container } = sinProp('EDITAR');
    abrir(container);
    expect(container.querySelector('.bjFlot #selCausa')).toBeTruthy();
  });
});
