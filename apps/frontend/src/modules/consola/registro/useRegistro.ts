import { useCallback, useEffect, useRef, useState } from 'react';
import { leerRegistro, TAM_PAGINA } from './registro.service';
import type { AreaRegistro, ContadoresRegistro, FilaRegistro, PorAreaRegistro } from './registro.service';

const CERO: ContadoresRegistro = { cambios: 0, manuales: 0, automaticos: 0, fallos: 0 };
const CERO_AREA: PorAreaRegistro = { todo: 0, SEG: 0, PLA: 0, AJU: 0, PRO: 0, MAN: 0 };

/** Registro de cambios con filtros (área y días); al cambiar un filtro vuelve a pedir desde el principio */
export function useRegistro() {
  const [area, setArea] = useState<AreaRegistro | ''>('');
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
    const mia = ++version.current;
    let vigente = true;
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
  }, [area, desde, hasta, vuelta]);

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

  const limpiar = useCallback(() => {
    setArea('');
    setDesde('');
    setHasta('');
  }, []);

  const recargar = useCallback(() => setVuelta((v) => v + 1), []);

  return { area, setArea, desde, setDesde, hasta, setHasta, filas, contadores, porArea, cargando, cargandoMas, error, masFilas, limpiar, recargar };
}
