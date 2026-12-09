import { useCallback, useEffect, useRef, useState } from 'react';
import { leerRegistro, TAM_PAGINA } from './registro.service';
import { accionDeArbol, coincideAccion } from './textos';
import type { AreaRegistro, ContadoresRegistro, FilaRegistro, PorAreaRegistro } from './registro.service';

const CERO: ContadoresRegistro = { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 };
const CERO_AREA: PorAreaRegistro = { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 };

/** Registro de cambios con filtros (área y días); al cambiar un filtro vuelve a pedir desde el principio */
export function useRegistro(activo = true) {
  const [area, setArea] = useState<AreaRegistro | ''>('');
  /** Acción elegida en el árbol (id de `ACCIONES_POR_AREA`): el servidor filtra por su área y aquí se afinan las filas */
  const [accionId, setAccionId] = useState('');
  const [desde, setDesde] = useState('');
  const [hasta, setHasta] = useState('');
  const [filas, setFilas] = useState<FilaRegistro[]>([]);
  const [contadores, setContadores] = useState(CERO);
  const [porArea, setPorArea] = useState(CERO_AREA);
  const [cargadoClave, setCargadoClave] = useState('');
  const [cargandoMas, setCargandoMas] = useState(false);
  const [error, setError] = useState('');
  const [vuelta, setVuelta] = useState(0);
  const version = useRef(0);
  const clave = `${area}|${desde}|${hasta}|${vuelta}`;
  const cargando = cargadoClave !== clave;

  useEffect(() => {
    if (!activo) return;
    const mia = ++version.current;
    let vigente = true;
    setCargandoMas(false);
    leerRegistro({ area, desde, hasta, desplazar: 0, tam: TAM_PAGINA }).then(
      (r) => {
        if (!vigente || mia !== version.current) return;
        setFilas(r.filas);
        setContadores(r.contadores);
        setPorArea(r.porArea);
        setError('');
        setCargadoClave(`${area}|${desde}|${hasta}|${vuelta}`);
      },
      (err: unknown) => {
        if (!vigente || mia !== version.current) return;
        setFilas([]);
        setError(err instanceof Error ? err.message : 'No se pudo cargar el registro.');
        setCargadoClave(`${area}|${desde}|${hasta}|${vuelta}`);
      },
    );
    return () => {
      vigente = false;
    };
  }, [area, desde, hasta, vuelta, activo]);

  const masFilas = useCallback(() => {
    const mia = version.current;
    setCargandoMas(true);
    leerRegistro({ area, desde, hasta, desplazar: filas.length, tam: TAM_PAGINA }).then(
      (r) => {
        if (mia !== version.current) return;
        setFilas((f) => [...f, ...r.filas]);
        setContadores(r.contadores);
        setPorArea(r.porArea);
        setError('');
        setCargandoMas(false);
      },
      (err: unknown) => {
        if (mia !== version.current) return;
        setError(err instanceof Error ? err.message : 'No se pudo cargar el registro.');
        setCargandoMas(false);
      },
    );
  }, [area, desde, hasta, filas.length]);

  const elegirArea = useCallback((a: AreaRegistro | '') => {
    setAccionId('');
    setArea(a);
  }, []);
  const elegirAccion = useCallback((id: string) => {
    const x = accionDeArbol(id);
    if (!x) return;
    setAccionId(id);
    setArea(x.area);
  }, []);

  const limpiar = useCallback(() => {
    setAccionId('');
    setArea('');
    setDesde('');
    setHasta('');
  }, []);

  const recargar = useCallback(() => setVuelta((v) => v + 1), []);

  const accion = accionId ? accionDeArbol(accionId)?.accion : undefined;
  const visibles = accion ? filas.filter((f) => coincideAccion(f.accion, accion)) : filas;

  return { area, setArea: elegirArea, accionId, elegirAccion, desde, setDesde, hasta, setHasta, filas, visibles, contadores, porArea, cargando, cargandoMas, error, masFilas, limpiar, recargar };
}
