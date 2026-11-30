import type { AsignacionSonda, Caja, DetalleCaja, LineaPlanta, Toma } from './planta.types';
import type { Sonda } from './consola.service';

/** Datos de ejemplo: 6 líneas × 10 cajas; cajas activas por línea (decisión del 29/11/2026). Los usa la vista previa de desarrollo y la demo. */
const ACTIVAS_POR_LINEA: Record<number, number> = { 1: 5, 2: 7, 3: 3, 4: 6, 5: 8, 6: 4 };

const dos = (n: number) => String(n).padStart(2, '0');
const hex4 = (n: number) => (n % 65536).toString(16).toUpperCase().padStart(4, '0');

/** Variedad de la demo (por caja y toma): tomas sin CERO ni inversor, sin sonda, y sondas con datos irregulares (el campo solo existe aquí) */
const SIN_CERO = new Set(['L1-C04#2', 'L3-C03#1', 'L3-C03#2', 'L5-C02#1', 'L6-C04#2']);
const SIN_SONDA = new Set(['L1-C02#2', 'L2-C03#2', 'L4-C02#1', 'L5-C05#2']);
const IRREGULAR = new Set(['L1-C03#2', 'L2-C03#1']);

let contadorCero = 0;

function construirCaja(linea: number, posicion: number): Caja {
  const codigo = `L${linea}-C${dos(posicion)}`;
  const activa = posicion <= ACTIVAS_POR_LINEA[linea];
  if (!activa) {
    return { linea, posicion, caja: codigo, estado: 'APAGADA', activa: false, ubicacion: null, observaciones: null, nodo: null, tomas_activas: 0, tomas: [] };
  }
  const sinNodo = linea === 2 && posicion === 7;
  const tomas: Toma[] = [1, 2].map((t) => {
    contadorCero += 1;
    const n = contadorCero;
    const clave = `${codigo}#${t}`;
    const sinCero = SIN_CERO.has(clave);
    const sinSonda = sinCero || SIN_SONDA.has(clave);
    return {
      toma: t,
      conectada: !sinCero,
      // L3-C03 T1 conserva su inversor: solo le falta el CERO y la sonda
      inversor: sinCero && clave !== 'L3-C03#1' ? null : { serie: `YA-${String(n).padStart(4, '0')}`, modelo: 'GA500', perfil: 'GA500', desde: `2026-10-${dos(1 + (n % 27))}T14:00:00Z` },
      cero: sinCero ? null : `CERO-${String(n).padStart(3, '0')}`,
      sonda: sinSonda ? null : { rom: `28FF${hex4(n)}1E8C${hex4(n * 2654)}`, alias: null },
      ...(IRREGULAR.has(clave) ? { sonda_irregular: true } : {}),
    };
  });
  return {
    linea,
    posicion,
    caja: codigo,
    estado: sinNodo ? 'ACTIVA_SIN_NODO' : 'ACTIVA_CON_NODO',
    activa: true,
    ubicacion: `Línea ${linea}, tablero ${posicion}`,
    observaciones: posicion === 1 ? 'Caja de ejemplo con datos ficticios' : null,
    nodo: sinNodo ? null : { mac: `246F280${linea}${dos(posicion)}A1`, nombre: `ESP32-${codigo}`, desde: '2026-10-05T14:00:00Z', firmware_version: '0.4.2', intervalo_envio_min: 5 },
    tomas_activas: 2,
    tomas,
  };
}

export const CAJAS_DEMO: Caja[] = [1, 2, 3, 4, 5, 6].flatMap((l) => Array.from({ length: 10 }, (_, i) => construirCaja(l, i + 1)));

export const plantaDemo = (): LineaPlanta[] => [1, 2, 3, 4, 5, 6].map((l) => ({ linea: l, cajas: CAJAS_DEMO.filter((c) => c.linea === l) }));

export function sondasDemo(): Sonda[] {
  return CAJAS_DEMO.flatMap((c) =>
    c.tomas.filter((t) => t.sonda).map((t): Sonda => ({ rom: t.sonda!.rom, alias: null, estado: 'activa', cero: t.cero, desde: t.inversor?.desde ?? null })),
  );
}

export function historialSondaDemo(rom: string): AsignacionSonda[] {
  const s = sondasDemo().find((x) => x.rom === rom);
  if (!s?.cero) return [];
  return [
    { rom, cero: s.cero, desde: s.desde ?? '2026-10-05T14:00:00Z', hasta: null, motivo: 'Instalación', usuario: 'admin' },
    { rom, cero: 'CERO-099', desde: '2026-08-14T14:00:00Z', hasta: s.desde ?? '2026-10-05T14:00:00Z', motivo: 'Sonda movida', usuario: 'admin' },
  ];
}

export function detalleDemo(codigo: string): DetalleCaja | null {
  const c = CAJAS_DEMO.find((x) => x.caja === codigo);
  if (!c) return null;
  return {
    caja: {
      linea: c.linea,
      posicion: c.posicion,
      caja: c.caja,
      estado: c.estado,
      activa: c.activa,
      ubicacion: c.ubicacion,
      observaciones: c.observaciones,
      creada_en: '2026-09-01T15:00:00Z',
      activada_en: c.activa ? '2026-10-05T14:00:00Z' : null,
      actualizada_en: c.activa ? '2026-10-05T14:00:00Z' : null,
    },
    nodo: c.nodo && {
      mac: c.nodo.mac,
      nombre: c.nodo.nombre,
      fecha_instalacion: '2026-10-05',
      intervalo_envio_min: c.nodo.intervalo_envio_min,
      firmware_version: c.nodo.firmware_version,
      dispositivo: null,
      desde: c.nodo.desde,
    },
    tomas: c.tomas,
    historial: c.nodo ? [{ mac: c.nodo.mac, nombre: c.nodo.nombre, desde: c.nodo.desde, hasta: null, motivo: 'Instalación inicial', usuario: 'demo' }] : [],
  };
}
