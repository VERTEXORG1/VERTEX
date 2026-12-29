import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { anotarSitio, paqueteDe, vigilarVersion } from './version';

const MIN = 60_000;
let publicado = '/assets/index-VIEJO.js';
let tipo = 'text/javascript';
let recargar: ReturnType<typeof vi.fn<() => void>>;
let parar = () => {};
const pagina = (p: string) => `<script type="module" src="${p}"></script>`;

beforeEach(() => {
  vi.useFakeTimers();
  sessionStorage.clear();
  publicado = '/assets/index-VIEJO.js';
  tipo = 'text/javascript';
  document.head.innerHTML = '';
  document.body.innerHTML = '';
  const s = document.createElement('script');
  s.type = 'text/plain';
  s.src = '/assets/index-VIEJO.js';
  document.head.append(s);
  vi.stubGlobal('fetch', vi.fn(async (u: string) => (u === '/' ? new Response(pagina(publicado)) : new Response(null, { headers: { 'content-type': tipo } }))));
  recargar = vi.fn<() => void>();
  parar = vigilarVersion(recargar);
});
afterEach(() => {
  parar();
  vi.unstubAllGlobals();
  vi.useRealTimers();
});
const pasa = (ms: number) => vi.advanceTimersByTimeAsync(ms);

test('con la misma versión no recarga; con una nueva, una vez y guardando el sitio', async () => {
  await pasa(20 * MIN);
  expect(recargar).not.toHaveBeenCalled();
  anotarSitio({ pestana: 'red', gas: true });
  publicado = '/assets/index-NUEVO.js';
  await pasa(6 * MIN);
  expect(recargar).toHaveBeenCalledTimes(1);
  expect(JSON.parse(sessionStorage.getItem('vx_recarga')!)).toEqual({ paquete: '/assets/index-NUEVO.js', sitio: { pestana: 'red', gas: true } });
  await pasa(60 * MIN);
  expect(recargar).toHaveBeenCalledTimes(1); // no entra en bucle
});

test('mientras se usa no recarga; al quedar quieta un minuto, sí', async () => {
  publicado = '/assets/index-NUEVO.js';
  for (let i = 0; i < 20; i++) {
    await pasa(30_000);
    document.dispatchEvent(new Event('pointermove', { bubbles: true }));
  }
  expect(recargar).not.toHaveBeenCalled();
  await pasa(90_000);
  expect(recargar).toHaveBeenCalledTimes(1);
});

test('con algo a medio escribir espera; al cerrar el formulario, recarga', async () => {
  document.body.innerHTML = '<input id="x">';
  const x = document.querySelector('input')!;
  x.value = '84';
  x.dispatchEvent(new Event('input', { bubbles: true }));
  publicado = '/assets/index-NUEVO.js';
  await pasa(20 * MIN);
  expect(recargar).not.toHaveBeenCalled();
  x.remove();
  await pasa(MIN);
  expect(recargar).toHaveBeenCalledTimes(1);
});

test('el cursor en una casilla con texto también espera', async () => {
  document.body.innerHTML = '<input value="84">';
  document.querySelector('input')!.focus();
  publicado = '/assets/index-NUEVO.js';
  await pasa(20 * MIN);
  expect(recargar).not.toHaveBeenCalled();
  document.querySelector('input')!.blur();
  await pasa(MIN);
  expect(recargar).toHaveBeenCalledTimes(1);
});

test('una ventana abierta también espera, hasta 30 minutos', async () => {
  document.body.innerHTML = '<div role="dialog" aria-modal="true"></div>';
  publicado = '/assets/index-NUEVO.js';
  await pasa(29 * MIN);
  expect(recargar).not.toHaveBeenCalled();
  await pasa(2 * MIN);
  expect(recargar).toHaveBeenCalledTimes(1);
});

test('si el paquete nuevo aún no está en el servidor, no recarga', async () => {
  publicado = '/assets/index-NUEVO.js';
  tipo = 'text/html';
  await pasa(12 * MIN);
  expect(recargar).not.toHaveBeenCalled();
  tipo = 'text/javascript';
  await pasa(6 * MIN);
  expect(recargar).toHaveBeenCalledTimes(1);
});

test('la página de desarrollo no nombra ningún paquete', () => {
  expect(paqueteDe('<script type="module" src="/src/main.tsx"></script>')).toBeNull();
});
