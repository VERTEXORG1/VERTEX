# Investigación web: energía y precio del m² — síntesis de 3 agentes (03/12/2026)

Informes de los 3 agentes: notas de trabajo de la sesión, fuera del repositorio (no se versionan). **Fuente pública:** todos
los datos (nombre de la empresa, su dominio, precios y prensa) son públicos; ninguna cifra viene de la empresa. El usuario
autorizó el 03/12/2026 que el nombre de la empresa y su dominio estén en el repositorio.

## Coinciden 3 de 3
| Dato | Valor | Fuente | Confianza |
|---|---|---|---|
| Dominio real | `www.ceramicaitalia.com` (no "ceramicitalia.com") | sitio oficial | alta |
| Tarifa regulada CENS, comercial/industrial, NT1, III trim. 2025 | **1.078,80 COP/kWh** con contribución del 20 % (≈ 899 sin ella; CU NT1 868,95–899) | Superservicios, boletín III‑2025 (SUI) | alta |
| CU por nivel de tensión, mercado CENS, sep 2025 | NT1 **817** · NT2 **650** · NT3 **537** COP/kWh | pliego de Transacciones Energéticas (no de CENS) | media |
| Tarifa CENS 2026 | no publicada / no encontrada | — | — |
| Contratos de energía en mercado mayorista 2025–2026 | ~**290–330** COP/kWh (solo energía, sin redes) | XM vía prensa | media |
| Bolsa XM 2026 | de ~120–224 (feb–mar) a **946,6** (ago); ~839–1.105 (sep) | XM vía prensa | media |
| Consumo energético público de la empresa | **no existe** dato público (electricidad ni gas) | — | — |
| Producción pública | 1,1 M m²/mes; «el negocio es 40 % energía y logística» | Forbes 2023 | media |
| Precio del m² (catálogo propio, IVA incluido inferido) | mínimo **33.150–35.256**, máximo **79.900** COP/m² | tienda oficial, leído 03/12/2026 | alta |

## Coinciden 2 de 3
- Precio del m², referencias propias (149–162 productos): **promedio ≈ 59.300–59.500, mediana 55.700** COP/m² (el agente con 59 productos dio 61.178 / 65.900: muestra menor).
- Por formato (promedio o mediana): 30×60 ≈ **46.200–46.700**; 60×60 ≈ **47.400–48.700**; 31×101 ≈ **65.100–65.900**; 58,4×118,4 ≈ **70.500–71.300**; 19,3/29×118,4 ≈ **77.700–79.700** COP/m².
- Porcelanato y piedra sinterizada importados (112.000–704.000 COP/m²) **se excluyen**: no salen de las líneas de esmaltado.
- Referencia del sector: ~**3,8–4 kWh eléctricos/m²** (ASCER España 2025 / TERI India); el resto es gas. Aplicado: ~4,2–4,4 GWh/mes (solo orden de magnitud, estimado). Con ese tamaño la planta casi seguro es **usuario no regulado** (NT2/NT3).

## Valor inicial para VERTEX (parámetro editable con vigencia, a reemplazar por la factura)
- **kWh:** 650 COP/kWh (NT2, rango 550–700). Alternativa conservadora NT1 sin contribución: ~870–900.
- **m² primera:** 55.700 COP (mediana); **segunda:** −5 % ≈ 52.900 COP (regla del usuario). Por formato: tabla anterior.
- Distribuidores (p. ej. Homecenter) pueden vender por debajo de la tienda oficial: el precio de lista no es el precio de fábrica.

## Pendiente de la planta (ingenieros)
Factura real (nivel de tensión, comercializador, COP/kWh y demanda), contadores por línea y precio interno del m² por producto.
