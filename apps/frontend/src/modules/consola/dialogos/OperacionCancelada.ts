/** La persona cerró el diálogo de confirmación: no es un error que mostrar */
export class OperacionCancelada extends Error {
  constructor() {
    super('Operación cancelada');
    this.name = 'OperacionCancelada';
  }
}
