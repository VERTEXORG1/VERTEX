import { useEffect, useState } from 'react';
import { fetchEquipos } from '../dashboard/equipos.service';

/**
 * Códigos de los CEROS disponibles (sin punto: el banco de mecánicos), de GET /api/equipos.
 * Se vuelve a leer cuando cambia `version`; si falla, la lista queda vacía y la Distribución sigue igual.
 */
export function useDisponibles(version: number): string[] {
  const [codigos, setCodigos] = useState<string[]>([]);

  useEffect(() => {
    const control = new AbortController();
    fetchEquipos(control.signal).then(
      (equipos) => setCodigos(equipos.filter((e) => e.disponible ?? e.sistema === null).map((e) => e.codigo).sort()),
      () => {},
    );
    return () => control.abort();
  }, [version]);

  return codigos;
}
