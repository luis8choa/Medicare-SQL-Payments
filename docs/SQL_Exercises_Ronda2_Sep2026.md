# Requerimientos — Ronda 2, Ejercicios 6-8

**Fecha:** 9 de septiembre de 2026
**Basado en:** `docs/SQL_Grading_Ronda1_Sep2026.md`, sección 5.
**Dataset:** mismo `sample_10k.csv` de la Ronda 1, tabla `medicare_provider_service`. No escalar al dataset completo todavía.
**Entregables esperados:** `sql/04_queries/query_6.sql`, `query_7.sql`, `query_8.sql`.

Esta ronda no introduce sintaxis nueva. Ataca los tres patrones detectados en la Ronda 1: A (unidad de medida), B (guardas muertas), C (entregar sin releer el enunciado completo). Cada ejercicio abajo tiene una sección "Qué patrón ataca" — léela antes de escribir la query, no después.

Antes de dar por cerrada cualquiera de las tres: convertir esta lista en checklist y marcar cada punto contra el SQL escrito (es la contramedida al Patrón C, no un formalismo).

---

## Ejercicio 6 — Unidad de medida explícita

**Qué patrón ataca:** A. Ya falló en Query 1 y Query 4 de la Ronda 1.

**Requerimiento:**
Una sola query, un solo `GROUP BY provider_type`. Debe devolver, en la misma fila por especialidad:

| Columna | Definición |
|---|---|
| `provider_type` | dimensión de agrupación |
| `n_providers` | proveedores distintos — `COUNT(DISTINCT rndrng_npi)` |
| `n_rows` | filas proveedor+código — `COUNT(*)` |
| `total_services` | servicios totales — `SUM(tot_srvcs)` |
| `total_beneficiaries` | beneficiarios totales — `SUM(tot_benes)` |

**Orden:** descendente por `total_services`. Sin `LIMIT` — se quieren las 71 especialidades completas para poder comparar las cuatro columnas entre sí.

**Sin filtros de `WHERE`/`HAVING`** — este ejercicio es puramente sobre elegir la métrica, no sobre filtrar.

**Entregable adicional (obligatorio, no opcional):** un comentario en el archivo, después de correr la query, respondiendo por escrito: de las cuatro columnas de volumen, ¿cuál responde realmente "qué especialidad domina Medicare"? ¿Por qué las otras tres no, aunque también sean números válidos? Usar el resultado medido (no una supuesto) para justificarlo — por ejemplo, señalar si el orden por `n_providers` y por `total_services` coincide o diverge, y para qué especialidad diverge más.

**Criterio de aceptación:** 71 filas (una por `provider_type` distinto en la muestra). Las cuatro columnas de volumen deben ser todas no nulas y positivas.

---

## Ejercicio 7 — Una guarda que sí se dispara

**Qué patrón ataca:** B. El `NULLIF` de Query 3 en la Ronda 1 estaba bien escrito pero nunca podía activarse porque el `WHERE` ya eliminaba el caso que protegía.

**Requerimiento:**
Ratio de `avg_mdcr_pymt_amt` sobre `avg_mdcr_alowd_amt`, agrupado por `state_abbr`.

| Columna | Definición |
|---|---|
| `state_abbr` | dimensión de agrupación |
| `payment_ratio` | `ROUND(AVG(avg_mdcr_pymt_amt / NULLIF(avg_mdcr_alowd_amt, 0)) * 100.00, 2)` |

**Restricción dura, no negociable:** prohibido usar `WHERE` para filtrar filas donde el denominador (`avg_mdcr_alowd_amt`) sea cero o nulo. El `NULLIF` pegado al denominador debe ser la única protección contra división por cero/nulo. Si se agrega un `WHERE avg_mdcr_alowd_amt > 0` (o similar) el ejercicio no cumple el requerimiento, aunque el resultado numérico sea correcto — el punto es ejercitar la guarda, no evitar necesitarla.

**Orden:** ascendente por `payment_ratio`.

**Segunda query, obligatoria, en el mismo archivo:** una query separada que cuente cuántas filas de `medicare_provider_service` tienen `avg_mdcr_alowd_amt = 0` o `avg_mdcr_alowd_amt IS NULL`. Esto es la prueba de que el `NULLIF` de la primera query realmente tiene algo que proteger.

- Si el conteo da mayor que cero: el ejercicio queda cerrado, y conviene anotar en un comentario cuántas filas activaron la guarda y en qué estado(s) cayeron, si es fácil verlo.
- Si el conteo da cero (como pasó con `avg_sbmtd_chrg` en la Ronda 1): **no cerrar el ejercicio con esa columna**. Elegir otro par numerador/denominador de la tabla que sí tenga ceros o nulos en la muestra (por ejemplo, explorar `tot_bene_day_srvcs` o `avg_mdcr_stdzd_amt`), repetir el conteo, y recién ahí escribir la query del ratio sobre el denominador elegido.

**Criterio de aceptación:** la segunda query debe devolver un número mayor que cero antes de que el ejercicio se considere terminado.

---

## Ejercicio 8 — Enunciado completo, dos dimensiones

**Qué patrón ataca:** C (releer el enunciado completo) y A (unidad de medida), combinados.

**Requerimiento:**
Agrupar por **dos** dimensiones a la vez: `provider_type` y `place_of_srvc`.

| Columna | Definición |
|---|---|
| `provider_type` | primera dimensión de agrupación |
| `place_of_srvc` | segunda dimensión de agrupación |
| `total_services` | `SUM(tot_srvcs)` |
| `total_paid` | `SUM(tot_srvcs * avg_mdcr_pymt_amt)` — monto pagado, no `SUM(a) * AVG(b)` (mismo error que Query 5 de la Ronda 1 evitó correctamente) |
| `avg_paid_per_service` | pago promedio por servicio — debe ser **razón de sumas**: `total_paid / NULLIF(total_services, 0)`, no un promedio de razones fila a fila |

**Filtros — exactamente dos condiciones en `HAVING`, ambas obligatorias:**
1. `SUM(tot_srvcs)` mayor a un mínimo (elegir un umbral razonable para la muestra de 10K, ej. > 200, y justificarlo en un comentario con el conteo de grupos que sobreviven).
2. `SUM(tot_srvcs * avg_mdcr_pymt_amt)` (pago total) mayor a un mínimo propio, elegido y justificado igual que el anterior.

No repetir la misma condición dos veces con distinta redacción — tienen que ser dos filtros genuinamente independientes (volumen y monto).

**Orden:** descendente por `avg_paid_per_service`. `LIMIT 20`.

**Entregable adicional (obligatorio):** un comentario explicando qué pregunta distinta respondería `AVG(tot_srvcs * avg_mdcr_pymt_amt / tot_srvcs)` (promedio de razones por fila) en vez de la razón de sumas pedida arriba, y por qué en este dataset (grupos con hasta decenas de NPIs distintos por combinación `provider_type` + `place_of_srvc`) esa alternativa le daría igual peso a una fila de bajo volumen que a una de alto volumen.

**Criterio de aceptación:** el `SELECT` final debe tener exactamente 5 columnas y como máximo 20 filas. Verificar aparte (query auxiliar, no hace falta dejarla en el archivo) que ningún grupo tenga `place_of_srvc` fuera de `{'F','O'}` antes de confiar en el resultado.

---

## Nota sobre método (aplica a los tres ejercicios)

La Ronda 1 mostró una correlación exacta: las dos queries con comentario de razonamiento antes del SQL pasaron; las dos sin comentario fallaron. Escribir, antes de escribir el `SELECT`:

1. Qué pregunta de negocio responde la query.
2. Qué columna de la tabla es la unidad correcta para esa pregunta (Patrón A).
3. Si hay alguna guarda (`NULLIF`, `WHERE`, `COALESCE`), qué caso protege exactamente y cómo se va a comprobar que ese caso existe en los datos (Patrón B).

Construir en capas, corriendo en cada paso — `SELECT+FROM+WHERE` → `+GROUP BY` → `+agregaciones` → `+HAVING` → `+ORDER BY/LIMIT` — en vez de escribir la query completa de una vez.
