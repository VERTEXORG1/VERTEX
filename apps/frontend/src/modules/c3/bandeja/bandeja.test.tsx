import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import type { ArbolData } from '../../../contracts/arbol';
import type { CasoBandeja, RespuestaBandeja, SerieCaso } from '../../../contracts/bandeja';
import { BandejaVista } from '../BandejaC3';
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
  periodo: { desde: null, hasta: null },
  causas: CAUSAS,
  casos: [
    caso({}),
    caso({ id: 'EV:2', origen: 'EVENTO_INVERSOR', tipo: 'adv', grupo: 'adv', grafica: 'temp', titulo: 'Temperatura alta en CERO-015', detalle: '78,4 °C', cabecera: 'Temperatura alta', minutosParo: null, refuerzos: 2 }),
    caso({ id: 'EV:3', origen: 'EVENTO_INVERSOR', tipo: 'frec', grupo: 'adv', grafica: 'frec', titulo: 'Cambio de frecuencia: CERO-015', detalle: '52,0 → 48,5 Hz', cabecera: 'Cambio de frecuencia', minutosParo: null,
      frecuencia: { antesHz: 52, despuesHz: 48.5, origen: 'DESCONOCIDO', motivo: null, caudalLh: null } }),
    caso({ id: 'PA:9', titulo: 'Paro resuelto CERO-015', cabecera: 'Atasco', resuelto: true, causaId: 2 }),
  ],
  pareto: [{ causa: 'Atascamiento de bomba', minutos: 412 }, { causa: 'Sedimentación', minutos: 214 }],
};
const SERIE: SerieCaso = {
  casoId: 'PA:1', grafica: 'arranque', titulo: 'CORRIENTE AL ARRANCAR · CERO-015 · L2-C01', unidad: 'A', umbral: { valor: 8.2, texto: 'umbral 1,6 × típica' },
  puntos: [{ t: '2026-07-10T15:00:00Z', v: 0 }, { t: '2026-07-10T15:01:00Z', v: 6.6 }, { t: '2026-07-10T15:02:00Z', v: 5.1 }], marca: { t: '2026-07-10T15:01:00Z', texto: '6,6 A' },
};
const montar = (datos: RespuestaBandeja | null, extra: Partial<React.ComponentProps<typeof BandejaVista>> = {}) =>
  render(<FranjaProvider><RanuraFranja /><BandejaVista arbol={ARBOL} equipos={eqs} datos={datos} {...extra} /></FranjaProvider>);

describe('Bandeja (reproducción del boceto con datos reales)', () => {
  it('lista los pendientes con su ícono y color por tipo; el historial va aparte', () => {
    const { container } = montar(DATOS, { serie: SERIE });
    const filas = container.querySelectorAll('.li');
    expect(filas).toHaveLength(3);
    expect((filas[0].querySelector('span') as HTMLElement).textContent).toBe('■');
    expect((filas[0].querySelector('span') as HTMLElement).style.color).toBe('rgb(255, 84, 104)');
    expect((filas[1].querySelector('span') as HTMLElement).textContent).toBe('▲');
    expect((filas[2].querySelector('span') as HTMLElement).textContent).toBe('≈');
    expect(container.querySelector('.caso .cab b')?.textContent).toBe('Sobrecorriente');
    fireEvent.click(screen.getByText('Historial'));
    expect(container.querySelectorAll('.li')).toHaveLength(1);
    expect(container.querySelector('.li b')?.textContent).toBe('Paro resuelto CERO-015');
    expect(container.querySelector('.acciones .chip.ok')?.textContent).toBe('Sedimentación');
  });
  it('filtra por tipo y elige otro caso', () => {
    const { container } = montar(DATOS);
    fireEvent.click(screen.getByText(/^Paros ·/));
    expect(container.querySelectorAll('.li')).toHaveLength(1);
    fireEvent.click(screen.getByText(/^Advertencias ·/));
    expect(container.querySelectorAll('.li')).toHaveLength(2);
    fireEvent.click(screen.getByText('Temperatura alta en CERO-015'));
    expect(container.querySelector('.caso .cab b')?.textContent).toBe('Temperatura alta');
    expect(container.textContent).not.toContain('Refuerzos cumplidos');
  });
  it('filtra por la línea elegida', () => {
    const { container } = montar(DATOS, { linea: 5 });
    expect(container.querySelectorAll('.li')).toHaveLength(0);
    expect(container.textContent).toContain('Nada pendiente en este filtro.');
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
  it('franja: pasos y subpestañas arriba; filtro por CERO con contadores solo de lo visible y texto vacío', () => {
    montar(DATOS);
    expect(screen.getByTestId('franja-ranura').textContent).toMatch(/\d+ ?anomalías?/);
    expect(screen.getByTestId('franja-ranura').textContent).not.toContain('Lectura cada segundo');
    // total de todos los tipos (pendientes e historial), sin importar el filtro de tipo
    expect(screen.getByTestId('franja-ranura').querySelector('.bjAnom b')?.textContent).toContain(String(DATOS.casos.length));
    cleanup();
    const { container } = montar(DATOS, { cero: 'CERO-015' });
    expect(container.querySelectorAll('.li')).toHaveLength(3);
    expect(container.querySelector('.lcol .seg')).toBeTruthy();
    expect(container.textContent).toContain('Paros · 1');
    cleanup();
    const v = montar(DATOS, { cero: 'CERO-099' });
    expect(v.container.querySelectorAll('.li')).toHaveLength(0);
    expect(v.container.textContent).toContain('Sin eventos hasta el momento');
    expect(v.container.querySelector('.seg')).toBeTruthy();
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
  it('la causa elegida cambia la cadena y «Sospecha de defecto» muestra el desenlace; anotar solo avisa', () => {
    const { container } = montar(DATOS);
    expect(container.querySelector('#cadCausa')?.textContent).toBe('Atascamiento de bomba');
    expect((container.querySelector('#sospABC') as HTMLElement).style.display).toBe('none');
    fireEvent.change(container.querySelector('#selCausa') as Element, { target: { value: '3' } });
    expect(container.querySelector('#cadCausa')?.textContent).toMatch(/^Sospecha de defecto/);
    expect((container.querySelector('#sospABC') as HTMLElement).style.display).toBe('');
    fireEvent.click(screen.getByText('Anotar causa'));
    expect(screen.getByRole('status').textContent).toContain('Solo lectura');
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

  it('con fechas parciales el selector de mes muestra las fechas (no «—») y el pareto nombra ese rango', () => {
    montar(DATOS, { ym: null, texto: '01/08 a 15/08' });
    const sel = screen.getByRole('button', { name: /Mes: en 01\/08 a 15\/08/ });
    expect(sel.textContent).not.toContain('—');
    expect(document.body.textContent).not.toMatch(/null|undefined/);
  });
});

