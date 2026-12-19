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
  titulo: 'Paro sin causa: CERO-015', detalle: 'Falla oC · 23 min', cabecera: 'Sobrecorriente', linea: 2, caja: 'L2-C01', cero: 'CERO-015', posicion_en_caja: 1, inversor_num: 11, rol: 'BOMBA',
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

describe('Bandeja (reproducción del boceto con datos reales)', () => {
  it('Anomalías: pendientes primero y luego lo cerrado, con su etiqueta; el historial dice causa, quién y cuándo', () => {
    const { container } = montar(DATOS, { serie: SERIE });
    const filas = container.querySelectorAll('.li');
    expect(filas).toHaveLength(4);
    expect((filas[0].querySelector('span') as HTMLElement).textContent).toBe('■');
    expect((filas[0].querySelector('span') as HTMLElement).style.color).toBe('rgb(255, 84, 104)');
    expect((filas[1].querySelector('span') as HTMLElement).textContent).toBe('▲');
    expect((filas[2].querySelector('span') as HTMLElement).textContent).toBe('≈');
    expect(Array.from(filas).map((f) => f.querySelector('.chip')?.textContent)).toEqual(['por revisar', 'por revisar', 'por revisar', 'cerrado']);
    expect(filas[3].textContent).toContain('Paro resuelto CERO-015');
    expect(container.querySelector('.caso .cab b')?.textContent).toBe('Sobrecorriente');
    fireEvent.click(screen.getByText('Historial'));
    expect(container.querySelectorAll('.li')).toHaveLength(1);
    expect(container.querySelector('.li b')?.textContent).toBe('Paro resuelto CERO-015');
    expect(container.querySelector('.li small')?.textContent).toMatch(/^Sedimentación · Ana Gómez · /);
    expect(container.querySelector('.acciones .chip.ok')?.textContent).toBe('Sedimentación');
  });
  it('etiquetas «en revisión», «descartado» y «Carga automática»', () => {
    const d = { ...DATOS, casos: [
      caso({ id: 'PA:1', enRevision: true }),
      caso({ id: 'PA:2', titulo: 'Desc', resuelto: true, cierre: { usuario: 'x', en: '2026-07-10T16:00:00Z', nota: 'No era un paro', descartado: true, automatico: false } }),
      caso({ id: 'PA:3', titulo: 'Auto', resuelto: true, causaId: 1, cierre: { usuario: null, en: '2026-07-10T16:00:00Z', nota: null, descartado: false, automatico: true } }),
    ] };
    const { container } = montar(d);
    expect(Array.from(container.querySelectorAll('.li')).map((f) => f.querySelector('.chip')?.textContent)).toEqual(['en revisión', 'descartado', 'cerrado']);
    fireEvent.click(screen.getByText('Historial'));
    expect(container.textContent).toContain('Atascamiento de bomba · Carga automática');
    expect(container.textContent).toContain('Descartado · x');
    fireEvent.click(screen.getByText('Auto'));
    expect(screen.queryByText('Corregir')).toBeTruthy();
    fireEvent.click(screen.getByText('Desc'));
    expect(screen.queryByText('Corregir')).toBeNull();
  });
  it('números de los filtros = lo que muestra la lista', () => {
    const { container } = montar(DATOS);
    const n = () => container.querySelectorAll('.li').length;
    const botones = () => Array.from(container.querySelectorAll('.seg button')).map((b) => b.textContent);
    expect(botones()).toEqual(['Todos · 4', 'Advertencias · 2', 'Paros · 2']);
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(n()).toBe(2);
    fireEvent.click(screen.getByText(/^Advertencias ·/));
    expect(n()).toBe(2);
    fireEvent.click(screen.getByText(/^Todos ·/));
    expect(n()).toBe(4);
    fireEvent.click(screen.getByText('Historial'));
    expect(botones()).toEqual(['Todos · 1', 'Advertencias · 0', 'Paros · 1']);
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(n()).toBe(1);
  });
  it('filtro elegido: elige otro caso', () => {
    const { container } = montar(DATOS);
    fireEvent.click(screen.getByText('Temperatura alta en CERO-015'));
    expect(container.querySelector('.caso .cab b')?.textContent).toBe('Temperatura alta');
    expect(container.textContent).not.toContain('Refuerzos cumplidos');
  });
  it('filtro en 0: un texto en lugar de lista y detalle, nunca el dibujo del CERO', () => {
    const v = montar(DATOS, { linea: 5 });
    expect(v.container.querySelectorAll('.li')).toHaveLength(0);
    expect(v.container.textContent).toContain('No hay anomalías de la línea 5 en este período');
    cleanup();
    const w = montar(DATOS, { cero: 'CERO-099' });
    expect(w.container.textContent).toContain('No hay anomalías de CERO-099 en este período');
    expect(w.container.querySelector('.seg')).toBeTruthy();
    expect(w.container.querySelector('.caso')).toBeNull();
    expect(w.container.querySelector('svg.esc')).toBeNull();
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(w.container.textContent).toContain('No hay paros de CERO-099 en este período');
    cleanup();
    const x = montar({ ...DATOS, casos: [DATOS.casos[0]] }, { cero: 'CERO-015' });
    fireEvent.click(screen.getByText('Historial'));
    expect(x.container.textContent).toContain('No hay casos cerrados de CERO-015 en este período');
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
  it('lo que el contrato trae en null es «—» (causa, costo) y el precio queda oculto', () => {
    const { container } = montar({ ...DATOS, casos: [caso({ causaSugeridaId: null, lote: null, cero: null, caja: 'L2-C01', tipo: 'huerf', grafica: 'huerf', cabecera: 'Sesión huérfana', minutosParo: null })] });
    const t = container.querySelector('.cad1')?.textContent || '';
    expect(t).toContain('sin equipo asignado');
    expect(t).toContain('sin lote');
    expect(container.querySelector('#cadCausa')?.textContent).toBe('—');
    expect(container.querySelector('.cad1 .cal div')?.textContent).toBe('sin paro → 0 m² · $ 0');
    expect(container.querySelector('[data-caja]')?.textContent).toBe('Ver caja →');
  });
  it('franja: el contenedor de fechas › línea › equipo y las subpestañas; con un CERO elegido los contadores son de ese CERO', () => {
    montar(DATOS, { caja: <div data-testid="caja-prueba">fechas › línea › equipo</div> });
    const fr = screen.getByTestId('franja-ranura');
    expect(fr.querySelector('.bjCaja [data-testid="caja-prueba"]')).toBeTruthy();
    expect(fr.querySelector('.bjAnom')).toBeNull();
    expect(Array.from(fr.querySelectorAll('.frSub')).map((b) => b.textContent)).toEqual(['Anomalías', 'Historial', 'Pareto']);
    cleanup();
    const { container } = montar(DATOS, { cero: 'CERO-015' });
    expect(container.querySelectorAll('.li')).toHaveLength(4);
    expect(container.querySelector('.lcol .seg')).toBeTruthy();
    expect(container.textContent).toContain('Paros · 2');
  });
  it('cambio de frecuencia: motivo, origen y caudal reales; «— no adquirido» si es null', () => {
    const { container } = montar(DATOS);
    fireEvent.click(screen.getByText('Cambio de frecuencia: CERO-015'));
    const p = container.querySelector('.plano') as HTMLElement;
    expect(p.textContent).toContain('52,0 → 48,5 Hz');
    const inputs = p.querySelectorAll('input.inp') as NodeListOf<HTMLInputElement>;
    expect(inputs[0].value).toBe('DESCONOCIDO');
    expect(inputs[1].value).toBe('— no adquirido');
    fireEvent.click(screen.getByText('Guardar motivo'));
    expect(screen.getByRole('status').textContent).toMatch(/Guardar|motivo/);
  });
  it('la causa elegida cambia la cadena y «Sospecha de defecto» muestra el desenlace', () => {
    const { container } = montar(DATOS);
    expect(container.querySelector('#cadCausa')?.textContent).toBe('Atascamiento de bomba');
    expect((container.querySelector('#sospABC') as HTMLElement).style.display).toBe('none');
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: '3' } });
    expect(container.querySelector('#cadCausa')?.textContent).toMatch(/^Sospecha de defecto/);
    expect((container.querySelector('#sospABC') as HTMLElement).style.display).toBe('');
  });
  it('sin rol para guardar no hay botones de guardar', () => {
    const { container } = montar(DATOS, { puedeGuardar: false });
    expect(container.querySelector('#selCausa')).toBeNull();
    for (const t of ['Anotar causa', 'Crear revisión', 'Descartar', 'Asignar CERO']) expect(screen.queryByText(t)).toBeNull();
    expect(screen.getByText('Ver equipo →')).toBeTruthy();
  });
  it('Anotar causa: la elegida, o la sugerida, con nota y «hasta»; avisa, y vuelve a consultar', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'CERRADO', causaId: 3, nota: null });
    const onGuardado = vi.fn();
    const d = { ...DATOS, casos: [caso({ ultimaLectura: '2026-07-10T15:30:00Z' }), ...DATOS.casos.slice(1)] };
    const { container } = montar(d, { guardar, onGuardado });
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: '3' } });
    fireEvent.input(container.querySelector('#bjNotaAnot') as Element, { target: { value: ' ok ' } });
    fireEvent.click(screen.getByText('Anotar causa'));
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'ANOTAR', causaId: 3, nota: 'ok', hasta: '2026-07-10T15:30:00Z' });
    await waitFor(() => expect(onGuardado).toHaveBeenCalled());
    expect(screen.getByRole('status').textContent).toBe('Guardado');
    fireEvent.click(screen.getByText('Anotar causa'));
    expect(guardar).toHaveBeenLastCalledWith('PA:1', { accion: 'ANOTAR', causaId: 1, hasta: '2026-07-10T15:30:00Z' });
  });
  it('Anotar sin causa elegida ni sugerida avisa «Elige una causa»', () => {
    const guardar = vi.fn();
    montar({ ...DATOS, casos: [caso({ causaSugeridaId: null })] }, { guardar });
    fireEvent.click(screen.getByText('Anotar causa'));
    expect(guardar).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toBe('Elige una causa');
  });
  it('Descartar: pide motivo de 10 caracteres; Escape cancela', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'DESCARTADO', causaId: null, nota: null });
    const { container } = montar(DATOS, { guardar });
    fireEvent.click(screen.getByText('Descartar'));
    expect(container.querySelector('#bjForm')).toBeTruthy();
    fireEvent.keyDown(container.querySelector('.vxBandeja') ?? container.firstElementChild as Element, { key: 'Escape' });
    expect(container.querySelector('#bjForm')).toBeNull();
    fireEvent.click(screen.getByText('Descartar'));
    fireEvent.input(container.querySelector('#bjMotivo') as Element, { target: { value: 'corto' } });
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).not.toHaveBeenCalled();
    expect(screen.getByRole('status').textContent).toContain('10 caracteres');
    fireEvent.input(container.querySelector('#bjMotivo') as Element, { target: { value: 'No era un paro real' } });
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'DESCARTAR', nota: 'No era un paro real' });
    await waitFor(() => expect(container.querySelector('#bjForm')).toBeNull());
  });
  it('Crear revisión: nota opcional', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'REVISION', causaId: null, nota: null });
    const { container } = montar(DATOS, { guardar });
    fireEvent.click(screen.getByText('Crear revisión'));
    fireEvent.input(container.querySelector('#bjNota') as Element, { target: { value: 'revisar bomba' } });
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledWith('PA:1', { accion: 'REVISION', nota: 'revisar bomba' });
    await waitFor(() => expect(container.querySelector('#bjForm')).toBeNull());
  });
  it('Asignar CERO: solo en casos sin equipo; pide destino', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:1', estado: 'ABIERTO', causaId: null, nota: null });
    const { container } = montar({ ...DATOS, casos: [caso({ cero: null }), ...DATOS.casos.slice(1)] }, { guardar });
    fireEvent.click(screen.getByText('Asignar CERO'));
    const opciones = Array.from(container.querySelectorAll('#bjDestino option')).map((o) => (o as HTMLOptionElement).value);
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
    montar(DATOS);
    expect(screen.getByText('Anotar causa')).toBeTruthy();
    expect(screen.queryByText('Asignar CERO')).toBeNull();
  });
  it('error del servidor: muestra su mensaje y no pierde lo escrito; no hay doble envío', async () => {
    let falla!: (e: Error) => void;
    const guardar = vi.fn().mockImplementation(() => new Promise((_, rej) => { falla = rej; }));
    const { container } = montar(DATOS, { guardar });
    fireEvent.click(screen.getByText('Descartar'));
    fireEvent.input(container.querySelector('#bjMotivo') as Element, { target: { value: 'No era un paro real' } });
    fireEvent.click(screen.getByText('Guardar'));
    fireEvent.click(screen.getByText('Guardar'));
    expect(guardar).toHaveBeenCalledTimes(1);
    expect((screen.getByText('Guardar') as HTMLButtonElement).disabled).toBe(true);
    falla(new Error('El caso cambió, vuelve a cargar'));
    await waitFor(() => expect(screen.getByRole('alert').textContent).toBe('El caso cambió, vuelve a cargar'));
    expect((container.querySelector('#bjMotivo') as HTMLInputElement).value).toBe('No era un paro real');
    expect((screen.getByText('Guardar') as HTMLButtonElement).disabled).toBe(false);
  });
  it('caso cerrado: causa, autor, fecha y nota (escapada) y «Corregir» vuelve a anotar', async () => {
    const guardar = vi.fn().mockResolvedValue({ id: 'PA:9', estado: 'CERRADO', causaId: 1, nota: null });
    const { container } = montar(DATOS, { guardar });
    fireEvent.click(screen.getByText('Paro resuelto CERO-015'));
    const ac = container.querySelector('.acciones') as HTMLElement;
    expect(ac.textContent).toContain('Sedimentación');
    expect(ac.textContent).toContain('Ana Gómez');
    expect(ac.textContent).toContain('Se limpió <b>filtro</b>');
    expect(ac.querySelector('b')).toBeNull();
    expect(screen.queryByText('Descartar')).toBeNull();
    fireEvent.click(screen.getByText('Corregir'));
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: '1' } });
    fireEvent.click(screen.getByText('Anotar causa'));
    expect(guardar).toHaveBeenCalledWith('PA:9', { accion: 'ANOTAR', causaId: 1 });
    await waitFor(() => expect(screen.queryByText('Anotar causa')).toBeNull());
  });
  it('el CERO asignado a mano se dice en el detalle', () => {
    const { container } = montar({ ...DATOS, casos: [caso({ ceroAsignado: true })] });
    expect(container.querySelector('.caso')?.textContent).toContain('CERO asignado a mano');
  });
  it('«Ver equipo →» navega con el CERO y la línea del caso', () => {
    const onIr = vi.fn();
    montar(DATOS, { onIr });
    fireEvent.click(screen.getByText('Ver equipo →'));
    expect(onIr).toHaveBeenCalledWith('equipos', { cero: 'CERO-015', linea: 2 });
  });
  it('Pareto con datos y vacío', () => {
    const { container, unmount } = montar(DATOS);
    fireEvent.click(screen.getByText('Pareto'));
    expect(container.textContent).toContain('Atascamiento de bomba');
    expect(container.textContent).toContain('412 min');
    expect(container.textContent).toContain('100 % acumulado');
    unmount();
    montar({ ...DATOS, pareto: [] });
    fireEvent.click(screen.getByText('Pareto'));
    expect(screen.getByText('Sin paros minados en el período')).toBeTruthy();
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

  it('con fechas parciales el pareto nombra ese rango', () => {
    montar(DATOS, { texto: '01/08 a 15/08' });
    fireEvent.click(screen.getByText('Pareto'));
    expect(document.body.textContent).toContain('de las fechas 01/08 a 15/08');
    expect(document.body.textContent).not.toMatch(/null|undefined/);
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
    fireEvent.click(screen.getByText('Descartar'));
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

  it('con solo «Ver» no hay botones que guarden', () => {
    const { container } = sinProp('VER');
    expect(container.querySelector('#bDescartar, [data-form], .btn.pri[data-accion]')).toBeNull();
    expect(container.textContent).not.toMatch(/Descartar caso|Crear revisión|Asignar CERO/);
  });

  it('sin permiso de pesos el costo se ve como 🔒 y nunca «$ 0»', () => {
    const { container } = sinProp('VER', false);
    const t = container.querySelector('.cad1 .cal div')?.textContent ?? '';
    expect(t).toContain('🔒');
    expect(t).not.toMatch(/\$ 0/);
    expect(container.querySelector('.cad1 .cal')?.textContent).toContain('Tu rol no tiene los permisos necesarios');
  });
});
