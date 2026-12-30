import { ipDe } from '../identity/responder';
import { pedirCalculo } from './calculo.service';
import { claveDe, cuerpoDe, decimalDe, equipoDe, exigir, idDe, instanteMsDe, malo, rangoDe, ruta, type Cuerpo } from './entrada';
import * as repo from './estados.repository';

/*
 * Rutas de estados y eventos de GLP (1 Activo, 2 Inactivo, 3 Evento, 4 Mantenimiento). Aquí solo se valida la forma;
 * solapes, rangos y reglas los decide el procedimiento. Al corregir van todos los datos nuevos.
 */

const MAX_INT = 2_147_483_647;
const COMPLETOS = ['fin', 'tipoEvento', 'contraparte', 'consumoM3h', 'porcentaje', 'caudalGalH'];

function textoDe(c: Cuerpo, nombre: string, largo: number): string | null {
  const v = c[nombre];
  if (v === undefined || v === null) return null;
  if (typeof v !== 'string' || v.trim().length > largo) throw malo(`«${nombre}» debe ser un texto de hasta ${largo} caracteres.`);
  return v.trim() || null;
}

function estadoDe(c: Cuerpo): repo.Estado {
  const { estado } = c;
  if (estado !== 1 && estado !== 2 && estado !== 3 && estado !== 4) throw malo('El estado debe ser 1, 2, 3 o 4.');
  return {
    estado,
    clave: claveDe(c.clave),
    inicio: instanteMsDe(c.inicio, 'inicio'),
    fin: c.fin === undefined || c.fin === null ? null : instanteMsDe(c.fin, 'fin'),
    tipoEvento: textoDe(c, 'tipoEvento', 80),
    contraparte: textoDe(c, 'contraparte', 30),
    consumoM3h: decimalDe(c, 'consumoM3h'),
    porcentaje: decimalDe(c, 'porcentaje'),
    caudalGalH: decimalDe(c, 'caudalGalH', 999_999),
  };
}

const estadoIdDe = (c: Cuerpo) => idDe(c, 'estadoId', MAX_INT);

export const getEstados = ruta('listar estados de GLP', async (req, res) => {
  const { desde, hasta } = rangoDe(req);
  const equipo = req.query.equipo === undefined ? null : equipoDe(req.query.equipo);
  res.json({ estados: await repo.listarEstados(req.usuario!.userId, desde, hasta, equipo, req.query.anuladas === '1') });
});

export const postEstado = ruta('registrar estado de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const r = await repo.registrarEstado(req.usuario!.userId, ipDe(req), equipoDe(c.equipo), estadoDe(c));
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postCorregirEstado = ruta('corregir estado de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const estadoId = estadoIdDe(c);
  exigir(c, COMPLETOS);
  const r = await repo.corregirEstado(req.usuario!.userId, ipDe(req), estadoId, estadoDe(c));
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postAnularEstado = ruta('anular estado de GLP', async (req, res) => {
  const estadoId = estadoIdDe(cuerpoDe(req));
  const registro = await repo.anularEstado(req.usuario!.userId, ipDe(req), estadoId);
  pedirCalculo();
  res.json({ registro });
});
