import { afterEach, describe, expect, it } from 'vitest';
import { cleanup, render } from '@testing-library/react';
import type { ArbolData } from '../../contracts/arbol';
import type { CicloCero, RespuestaMantenimiento } from '../../contracts/mantenimiento';
import { EquiposVista } from './PantallaEquipos';
import { MantenimientoVista } from './PantallaMantenimiento';
import { PlantaVista } from './PantallaPlanta';
import { FranjaProvider, RanuraFranja } from './franja';
import { publicarMotores } from './motores';
import { SIN_SELECCION, SeleccionProvider } from './seleccion';

const VACIO: ArbolData = { actualizado: '2026-07-31T15:00:00Z', lineas: [], fuera: [] };
const ce = (codigo: string, motores: number) => ({ codigo, caja_codigo: null, nodo_mac: null, estado: null, lote: null, rssi: null, rssi_ts: null, motores });
const ARBOL: ArbolData = {
  actualizado: '2026-07-31T15:00:00Z',
  lineas: [{ numero: 2, nombre: 'Línea 2', ceros: [{ ...ce('CERO-015', 2), caja_codigo: 'L2-C01' }], tramos: [{ numero: 1, activo: true, caja_codigo: 'L2-C01', nodo_mac: 'mac' }] }],
  fuera: [{ clave: 'BANCO_1', nombre: 'Banco 1', ceros: [ce('CERO-041', 1)] }],
};

afterEach(() => { cleanup(); publicarMotores(VACIO); });

describe('Marca 1M / 2M junto al código del CERO (Planta, Equipos, Mantenimiento)', () => {
  it('Planta: banco y tabla muestran «CERO-041 1M»', () => {
    publicarMotores(ARBOL);
    const { container } = render(<SeleccionProvider inicial={{ ...SIN_SELECCION, banco: 'BANCO_1' }}><FranjaProvider><RanuraFranja /><PlantaVista arbol={ARBOL} planta={null} /></FranjaProvider></SeleccionProvider>);
    expect(container.textContent).toContain('CERO-041 1M');
  });
  it('Equipos: el letrero de la pieza va arriba, sin el de despiece', () => {
    publicarMotores(ARBOL);
    const { container } = render(<FranjaProvider><RanuraFranja /><EquiposVista arbol={ARBOL} cero="CERO-015" equipos={[{ codigo: 'CERO-015', nombre: 'x', sistema: '2', caja: 'L2-C01', punto: 1 }]} /></FranjaProvider>);
    expect(container.querySelector('.eqizq .marco')!.firstElementChild!.textContent).toBe('Clic en una pieza para ver su serie y su historial');
    expect(container.textContent).not.toContain('Despiece');
    expect(container.querySelector('.eqgrid.fit')).not.toBeNull();
  });
  it('Mantenimiento: el mapa marca 2M y sin dato no marca nada', () => {
    const cc = { cero: 'CERO-001', equipoNum: 1, grupo: 'L1', linea: 1, caja: null, rol: null, cicloNumero: 2, cicloRomano: 'II', cicloInicio: '2026-07-01T05:00:00Z', diasCiclo: 30, horasCalendario: null, cadaDias: 90, horasCiclo: 300, cadaHoras: 2160, ritmoHorasDia: 10, fechaSap: '2026-09-29T05:00:00Z', fechaHoras: '2026-12-05T05:00:00Z', horasAlSap: 900 } as CicloCero;
    const datos: RespuestaMantenimiento = { corte: '2026-07-31T15:00:00Z', mesCerrado: true, ceros: [cc], ordenes: [], repuestos: [], personal: [] };
    const sin = render(<MantenimientoVista datos={datos} />);
    expect(sin.container.querySelector('svg[aria-label="Mapa de desgaste"]')!.textContent).not.toContain('M');
    sin.unmount();
    publicarMotores({ ...VACIO, lineas: [{ numero: 1, nombre: 'Línea 1', ceros: [ce('CERO-001', 2)], tramos: [] }] });
    const { container } = render(<MantenimientoVista datos={datos} />);
    expect(container.querySelector('svg[aria-label="Mapa de desgaste"]')!.textContent).toContain('2M');
  });
});
