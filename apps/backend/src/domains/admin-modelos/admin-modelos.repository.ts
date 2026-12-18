import { ejecutarConsulta } from '../admin-planta/admin-planta.db';

/*
 * Modelos de inversor y su mapa de registros Modbus (esquema v2, solo lectura).
 * Columnas reales: ModelosInversor(modelo_inversor_id, marca, modelo, protocolo,
 * funciones_modbus, baudios, paridad, notas, activo) y MapaRegistrosInversor(mapa_id,
 * modelo_inversor_id, variable_num, registro, registro_alto, tipo_dato, escala,
 * columna_lectura, confirmado, vigente_desde, vigente_hasta).
 */

type Fila = Record<string, unknown>;

export const leerModelos = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT m.modelo_inversor_id, m.marca, m.modelo, m.protocolo, m.funciones_modbus, m.baudios, m.paridad, m.notas, m.activo,
           (SELECT COUNT(*) FROM red.Inversores i WHERE i.modelo_inversor_id = m.modelo_inversor_id) AS inversores
    FROM red.ModelosInversor m
    ORDER BY m.marca, m.modelo`);

/** Solo el mapa vigente (vigente_hasta IS NULL), con el código y la unidad de la variable */
export const leerMapa = (): Promise<Fila[]> =>
  ejecutarConsulta(`
    SELECT r.mapa_id, r.modelo_inversor_id, v.codigo AS variable_codigo, v.nombre AS variable_nombre, v.unidad,
           r.registro, r.registro_alto, r.tipo_dato, r.escala, r.columna_lectura, r.confirmado, r.vigente_desde
    FROM red.MapaRegistrosInversor r
    JOIN red.Variables v ON v.variable_num = r.variable_num
    WHERE r.vigente_hasta IS NULL
    ORDER BY r.modelo_inversor_id, v.codigo`);
