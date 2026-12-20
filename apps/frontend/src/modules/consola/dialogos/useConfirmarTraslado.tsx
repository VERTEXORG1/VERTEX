import { useCallback, useState } from 'react';
import type { ReactNode } from 'react';
import { ErrorAdmin } from '../adminApi';
import type { Confirmacion } from '../adminApi';
import { ConfirmarTraslado } from './ConfirmarTraslado';
import { OperacionCancelada } from './OperacionCancelada';

interface Pendiente {
  explicacion: string;
  reintentar: (c: Confirmacion) => Promise<unknown>;
  resolver: (valor: unknown) => void;
  rechazar: (motivo: unknown) => void;
}

/**
 * Ejecuta una operación y, si el backend responde 409 de confirmación (traslado, reemplazo o CERO en otro punto),
 * abre `ConfirmarTraslado` y la reintenta con `password_actual`. Devuelve el resultado, o rechaza con
 * `OperacionCancelada` si la persona cierra el diálogo. Pon `dialogo` en el árbol del componente.
 */
export function useConfirmarTraslado(): {
  ejecutar: <T>(operacion: (confirmacion?: Confirmacion) => Promise<T>) => Promise<T>;
  dialogo: ReactNode;
} {
  const [pendiente, setPendiente] = useState<Pendiente | null>(null);

  const ejecutar = useCallback(async <T,>(operacion: (confirmacion?: Confirmacion) => Promise<T>): Promise<T> => {
    try {
      return await operacion();
    } catch (err) {
      if (!(err instanceof ErrorAdmin) || !err.pideConfirmacion) throw err;
      const explicacion = err.message;
      return new Promise<T>((resolver, rechazar) => {
        const p: Pendiente = { explicacion, reintentar: operacion, resolver: resolver as (v: unknown) => void, rechazar };
        setPendiente(p);
      });
    }
  }, []);

  const dialogo = pendiente && (
    <ConfirmarTraslado
      explicacion={pendiente.explicacion}
      onConfirmar={async (password) => {
        pendiente.resolver(await pendiente.reintentar({ password_actual: password }));
        setPendiente(null);
      }}
      onCancelar={() => {
        pendiente.rechazar(new OperacionCancelada());
        setPendiente(null);
      }}
    />
  );

  return { ejecutar, dialogo };
}
