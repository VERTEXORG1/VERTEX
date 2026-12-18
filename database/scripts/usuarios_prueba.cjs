/*
 * Siete usuarios de prueba, uno por rol (decisión del usuario, 16/12/2026). SOLO base local VERTEX_V2 (localhost, cuenta de Windows).
 * Uso, desde 06_PROYECTO/database, con V088 aplicada:  node scripts/usuarios_prueba.cjs
 * Crea con seguridad.crear_usuario; si ya existen, solo les pone clave nueva. Las claves quedan en respaldos/usuarios_prueba.txt (fuera de git).
 */
const { randomInt } = require('node:crypto');
const { execFileSync } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const bcrypt = createRequire(path.join(__dirname, '../../apps/backend/package.json'))('bcrypt');

const USUARIOS = [
  ['operativo', 'Operativo de prueba', 'TECNICO_OPERATIVO'],
  ['tec.mecanico', 'Técnico mecánico de prueba', 'TECNICO_MECANICO'],
  ['tec.electrico', 'Técnico eléctrico de prueba', 'TECNICO_ELECTRICO'],
  ['ing.mecanico', 'Ingeniero mecánico de prueba', 'ING_MANT_MECANICO'],
  ['ing.electrico', 'Ingeniero eléctrico de prueba', 'ING_MANT_ELECTRICO'],
  ['produccion', 'Director de producción de prueba', 'DIRECTOR_PRODUCCION'],
  ['gerente', 'Gerente de prueba', 'GERENTE'],
];
const PALABRAS = ['cascada', 'ventana', 'naranja', 'montana', 'guitarra', 'caracol', 'semilla', 'linterna', 'pelicano', 'tortuga'];
const clave = () => `${PALABRAS[randomInt(PALABRAS.length)]}-${randomInt(1000, 10000)}`;

const filas = USUARIOS.map(([u, n, r]) => ({ u, n, r, c: clave() }));
const sql = [
  "SET NOCOUNT ON; SET XACT_ABORT ON; SET QUOTED_IDENTIFIER ON;",
  "IF DB_NAME() <> N'VERTEX_V2' THROW 50000, N'Solo en VERTEX_V2 local.', 1;",
  "DECLARE @adm UNIQUEIDENTIFIER = (SELECT usuario_id FROM seguridad.Usuarios WHERE username = 'admin');",
  ...filas.map(({ u, n, r, c }) => {
    const h = bcrypt.hashSync(c, 12);
    return `IF NOT EXISTS (SELECT 1 FROM seguridad.Usuarios WHERE username = '${u}')
  EXEC seguridad.crear_usuario @actor_id = @adm, @username = '${u}', @nombre = N'${n}', @rol_codigo = '${r}', @password_hash = N'${h}';
UPDATE seguridad.Usuarios SET password_hash = N'${h}', debe_cambiar_password = 0, intentos_fallidos = 0, bloqueado_hasta = NULL, password_cambiada_en = SYSUTCDATETIME() WHERE username = '${u}';`;
  }),
  `SELECT u.username, r.codigo FROM seguridad.Usuarios u JOIN seguridad.UsuarioRoles ur ON ur.usuario_id = u.usuario_id JOIN seguridad.Roles r ON r.rol_id = ur.rol_id WHERE u.username IN (${filas.map((f) => `'${f.u}'`).join(',')});`,
].join('\n');

const tmp = path.join(require('node:os').tmpdir(), `vx_usuarios_${process.pid}.sql`);
fs.writeFileSync(tmp, '﻿' + sql);
try {
  process.stdout.write(execFileSync('sqlcmd', ['-S', 'localhost', '-E', '-C', '-d', 'VERTEX_V2', '-I', '-b', '-W', '-f', '65001', '-i', tmp]).toString());
} finally {
  fs.unlinkSync(tmp);
}
const destino = path.join(__dirname, '../respaldos/usuarios_prueba.txt');
fs.writeFileSync(destino, ['VERTEX local · usuarios de prueba (usuario / clave / rol)', ...filas.map((f) => `${f.u}  /  ${f.c}  /  ${f.r}`), ''].join('\r\n'));
console.log(`Claves en ${destino}`);
