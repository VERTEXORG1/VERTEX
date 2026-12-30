import { ipDe } from '../identity/responder';
import { pedirCalculo } from './calculo.service';
import * as repo from './descargues.repository';
import { claveDe, cuerpoDe, decimalDe, equipoDe, exigir, idDe, instanteMsDe, malo, ruta, type Cuerpo } from './entrada';

/*
 * Rutas de descargues de cisterna. Aquí solo se valida la forma; cruces, rangos y horas de cada tanque los decide el
 * procedimiento. Al corregir, fin, galones y propano van siempre; sin «destinos» se conservan los tanques anotados.
 */

const MAX_INT = 2_147_483_647;
const MAX_DESTINOS = 50;
const CAMPOS_DESTINO = ['equipo', 'inicio', 'fin', 'caudalGalH'];

const horaOpcional = (v: unknown, nombre: string) => (v === undefined || v === null ? null : instanteMsDe(v, nombre));

/** Lista de tanques como JSON para el procedimiento, con las horas reconstruidas en ISO con segundos */
function destinosDe(v: unknown): string | null {
  if (v === undefined || v === null) return null;
  if (!Array.isArray(v) || v.length > MAX_DESTINOS) throw malo('«destinos» debe ser una lista de tanques.');
  return JSON.stringify(
    v.map((x: unknown) => {
      // Un campo mal escrito se perdería sin aviso
      if (typeof x !== 'object' || x === null || Array.isArray(x) || Object.keys(x).some((k) => !CAMPOS_DESTINO.includes(k)))
        throw malo(`Cada tanque de «destinos» admite solo: ${CAMPOS_DESTINO.join(', ')}.`);
      const d = x as Cuerpo;
      return {
        equipo: equipoDe(d.equipo),
        inicio: horaOpcional(d.inicio, 'destinos.inicio')?.toISOString(),
        fin: horaOpcional(d.fin, 'destinos.fin')?.toISOString(),
        caudal_gal_h: decimalDe(d, 'caudalGalH', 999_999) ?? undefined,
      };
    }),
  );
}

function descargueDe(c: Cuerpo): repo.Descargue {
  return {
    clave: claveDe(c.clave),
    inicio: instanteMsDe(c.inicio, 'inicio'),
    fin: horaOpcional(c.fin, 'fin'),
    galones: decimalDe(c, 'galones', 999_999),
    propanoPct: decimalDe(c, 'propanoPct'),
    destinos: destinosDe(c.destinos),
  };
}

const descargueIdDe = (c: Cuerpo) => idDe(c, 'descargueId', MAX_INT);

export const postDescargue = ruta('registrar descargue de GLP', async (req, res) => {
  const d = descargueDe(cuerpoDe(req));
  const r = await repo.registrarDescargue(req.usuario!.userId, ipDe(req), d);
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postCorregirDescargue = ruta('corregir descargue de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const descargueId = descargueIdDe(c);
  exigir(c, ['fin', 'galones', 'propanoPct']);
  const r = await repo.corregirDescargue(req.usuario!.userId, ipDe(req), descargueId, descargueDe(c));
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postAnularDescargue = ruta('anular descargue de GLP', async (req, res) => {
  const descargueId = descargueIdDe(cuerpoDe(req));
  const descargue = await repo.anularDescargue(req.usuario!.userId, ipDe(req), descargueId);
  pedirCalculo();
  res.json({ descargue });
});
