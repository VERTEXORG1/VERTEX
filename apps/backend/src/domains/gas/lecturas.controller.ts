import { ipDe } from '../identity/responder';
import { pedirCalculo } from './calculo.service';
import { booleanoDe, claveDe, cuerpoDe, decimalDe, equipoDe, idDe, instanteDe, malo, rangoDe, ruta, type Cuerpo } from './entrada';
import * as repo from './lecturas.repository';

/*
 * Rutas de lecturas de GLP. Aquí solo se valida la forma (400 sin llegar a la base); los rangos de cada medición, la
 * fecha futura y «al menos una medición» los decide el procedimiento. El actor sale siempre de la sesión.
 */

const marcaDe = (c: Cuerpo, nombre: string) => (c[nombre] === undefined ? null : booleanoDe(c[nombre], nombre));

function medidasDe(c: Cuerpo): repo.Medidas {
  const { origen = 'PAGINA', estimado = false } = c;
  const clave = claveDe(c.clave);
  if (origen !== 'PAGINA' && origen !== 'CHAT') throw malo('El origen debe ser PAGINA o CHAT.');
  return {
    clave,
    origen,
    estimado: booleanoDe(estimado, 'estimado'),
    // null = no enviado: al corregir, el procedimiento conserva el de la lectura anterior
    soloCompara: marcaDe(c, 'soloCompara'),
    delOperario: marcaDe(c, 'delOperario'),
    instante: instanteDe(c.instante, 'instante'),
    nivelIzq: decimalDe(c, 'nivelIzq'),
    nivelDer: decimalDe(c, 'nivelDer'),
    magnatel: decimalDe(c, 'magnatel'),
    presionPsi: decimalDe(c, 'presionPsi'),
    temperaturaC: decimalDe(c, 'temperaturaC'),
  };
}

const lecturaIdDe = (c: Cuerpo) => idDe(c, 'lecturaId');

export const getLecturas = ruta('listar lecturas de GLP', async (req, res) => {
  const { desde, hasta } = rangoDe(req);
  const equipo = req.query.equipo === undefined ? null : equipoDe(req.query.equipo);
  res.json({ lecturas: await repo.listarLecturas(req.usuario!.userId, desde, hasta, equipo, req.query.anuladas === '1') });
});

export const postLectura = ruta('registrar lectura de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const r = await repo.registrarLectura(req.usuario!.userId, ipDe(req), equipoDe(c.equipo), medidasDe(c));
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postCorregirLectura = ruta('corregir lectura de GLP', async (req, res) => {
  const c = cuerpoDe(req);
  const r = await repo.corregirLectura(req.usuario!.userId, ipDe(req), lecturaIdDe(c), medidasDe(c));
  pedirCalculo();
  res.status(r.repetida ? 200 : 201).json(r);
});

export const postAnularLectura = ruta('anular lectura de GLP', async (req, res) => {
  const lecturaId = lecturaIdDe(cuerpoDe(req));
  const lectura = await repo.anularLectura(req.usuario!.userId, ipDe(req), lecturaId);
  pedirCalculo();
  res.json({ lectura });
});
