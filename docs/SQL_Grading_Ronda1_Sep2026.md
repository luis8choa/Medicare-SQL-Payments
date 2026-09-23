# Grading SQL — Medicare Payments Analytics, Ronda 1

**Fecha:** 9 de septiembre de 2026
**Autor del código:** Luis Ochoa
**Resultado:** 2 correctas de 5
**Método de verificación:** las 5 queries se ejecutaron literalmente contra PostgreSQL 16, con el schema real del proyecto y el archivo `sample_10k.csv` cargado mediante el script `03_load_and_transform_sample.sql`. Ningún veredicto de este documento es por inspección visual: todos los números citados son resultados medidos.

---

## 1. Contexto necesario para entender el resto del documento

### Dataset

CMS Medicare Physician & Other Practitioners — by Provider and Service, año 2024.
El archivo crudo completo tiene **9.78 millones de filas y 28 columnas**. El trabajo de esta ronda se hizo sobre una muestra de **10,000 filas**.

Composición de la muestra, medida:

| Métrica | Valor |
|---|---|
| Filas | 10,000 |
| NPIs distintos (proveedores) | 973 |
| `provider_type` distintos (especialidades) | 71 |
| Estados distintos | 52 |
| Valores de `place_of_srvc` | solo `F` y `O`, cero nulos |

### La granularidad de la tabla — el punto más importante del documento

Cada fila de la tabla representa **un proveedor + un código de procedimiento**. No es una fila por servicio prestado, ni una fila por proveedor.

Esto significa que un radiólogo que factura 80 códigos distintos ocupa 80 filas, mientras que un médico general que factura 6 códigos ocupa 6 filas. La consecuencia directa: `COUNT(*)` **no mide proveedores y no mide servicios** — mide la amplitud del catálogo de códigos facturados. Las tres unidades de medida disponibles son distintas y dan respuestas distintas:

| Se quiere medir | Expresión correcta |
|---|---|
| Cuántos proveedores | `COUNT(DISTINCT rndrng_npi)` |
| Cuántos servicios prestados | `SUM(tot_srvcs)` |
| Cuántas combinaciones proveedor+código | `COUNT(*)` |

Los dos errores más graves de esta ronda son casos de haber usado `COUNT(*)` donde correspondía otra de las tres.

### Schema de la tabla analítica

La tabla `medicare_provider_service` tiene **18 columnas** (el staging previo tiene 28, espejo del CSV crudo).

```
rndrng_npi            BIGINT        provider_type         VARCHAR(100)
provider_credentials  VARCHAR(50)   entity_code           CHAR(1)
state_abbr            CHAR(2)       ruca_code             NUMERIC(3,1)
zip5                  CHAR(5)       hcpcs_cd              VARCHAR(5)
hcpcs_desc            TEXT          hcpcs_drug_ind        CHAR(1)
place_of_srvc         CHAR(1)       tot_benes             INTEGER
tot_srvcs             NUMERIC(10,1) tot_bene_day_srvcs    INTEGER
avg_sbmtd_chrg        NUMERIC(12,2) avg_mdcr_alowd_amt    NUMERIC(12,2)
avg_mdcr_pymt_amt     NUMERIC(12,2) avg_mdcr_stdzd_amt    NUMERIC(12,2)
```

Los tipos importan para el diagnóstico. Solo `tot_benes` y `tot_bene_day_srvcs` son `INTEGER`. Todas las columnas de dinero y `tot_srvcs` son `NUMERIC`. Consecuencia: **el bug de división entera solo puede ocurrir en divisiones entre `tot_benes` y `tot_bene_day_srvcs`**, o entre resultados de `COUNT()` y `SUM(...)` de enteros. Una división entre dos columnas de dinero nunca trunca.

### Los 7 gaps del test diagnóstico previo (julio 2026)

Estos ejercicios se diseñaron para cerrar estos gaps:

1. Bug de división entera — `INT / INT` trunca en PostgreSQL
2. Los alias no funcionan en `HAVING` en PostgreSQL — hay que repetir la agregación
3. Sintaxis precisa de `CASE WHEN` — `THEN`, `ELSE`, `END`, alias fuera del `END`
4. Elegir la dimensión correcta en `GROUP BY`
5. `LEFT JOIN` e inflado de filas en relaciones 1:muchos
6. `NULLIF` va pegado al denominador, dentro de la división
7. `AVG(a/b)` versus `SUM(a)/SUM(b)` — son preguntas distintas

---

## 2. Grading query por query

### Query 1 — Dominancia de especialidades — **PARCIAL**

**Código entregado:**

```sql
SELECT provider_type, COUNT(*) AS n_records
FROM medicare_provider_service
GROUP BY provider_type
ORDER BY COUNT(*) DESC
LIMIT 15;
```

**Error: unidad de medida equivocada.**

La query corre sin fallar y devuelve un resultado, pero ese resultado no responde la pregunta "qué especialidad domina". Comparación medida entre la versión entregada y la versión por proveedores distintos:

| Por `COUNT(*)` (entregado) | | Por `COUNT(DISTINCT rndrng_npi)` | |
|---|---|---|---|
| Diagnostic Radiology | 2293 | Internal Medicine | 68 |
| Family Practice | 660 | Family Practice | 63 |
| Internal Medicine | 558 | Physician Assistant | 57 |
| Cardiology | 412 | Nurse Practitioner | 57 |
| Physician Assistant | 335 | Emergency Medicine | 54 |

Diagnostic Radiology sale primero por amplio margen en la versión entregada, y **no aparece en el top 5** cuando se cuentan proveedores. La razón es la granularidad explicada arriba: son aproximadamente 30 radiólogos que facturan una enorme cantidad de códigos distintos cada uno. La query no midió dominancia de especialidad, midió diversidad de códigos facturados.

**Versión correcta**, que expone las tres unidades para que la elección sea explícita:

```sql
SELECT provider_type,
       COUNT(DISTINCT rndrng_npi) AS n_providers,
       SUM(tot_srvcs)             AS total_services,
       COUNT(*)                   AS n_rows
FROM medicare_provider_service
GROUP BY provider_type
ORDER BY n_providers DESC
LIMIT 15;
```

**Observación secundaria — frontera mal memorizada.** La query usa `ORDER BY COUNT(*) DESC` repitiendo la agregación. Eso funciona, pero es innecesario: **PostgreSQL sí acepta alias del `SELECT` en `ORDER BY`**. El que no los acepta es `HAVING`. Repetir la agregación en `ORDER BY` sugiere haber memorizado la regla "no usar alias" sin la frontera de dónde aplica.

La regla completa, por cláusula:

| Cláusula | ¿Acepta alias del SELECT? | Motivo |
|---|---|---|
| `WHERE` | No | Se evalúa antes que el `SELECT` |
| `GROUP BY` | Sí, en PostgreSQL | Extensión del estándar |
| `HAVING` | **No** | Se evalúa antes que el `SELECT` |
| `ORDER BY` | **Sí** | Se evalúa después del `SELECT` |

**Gap ejercitado:** ninguno. Falló el gap 4.

---

### Query 2 — Procedimientos de alto volumen — **CORRECTO**

**Código entregado:**

```sql
SELECT hcpcs_cd, MAX(hcpcs_desc) AS hcpcs_desc, SUM(tot_srvcs) AS total_services
FROM medicare_provider_service
GROUP BY hcpcs_cd
HAVING SUM(tot_srvcs) > 5000
ORDER BY total_services DESC;
```

**Resultado medido (top 3):**

| hcpcs_cd | descripción | total_services |
|---|---|---|
| J0585 | Injection, onabotulinumtoxina, 1 unit | 264,469.0 |
| Q0138 | Injection, ferumoxytol, iron deficiency anemia, 1 mg | 124,440.0 |
| 99214 | Established patient office visit, moderate complexity | 93,632.0 |

Sin objeciones. Tres decisiones correctas y conscientes:

- **`SUM(tot_srvcs)` en vez de `COUNT(*)`.** Es exactamente la corrección de unidad de medida que Query 1 y Query 4 no hicieron.
- **`GROUP BY` solo por `hcpcs_cd`, no por `hcpcs_cd, hcpcs_desc`.** Agrupar por la descripción además del código habría producido filas duplicadas si el mismo código aparece con variantes de texto. `MAX(hcpcs_desc)` recupera una descripción representativa sin afectar el agrupamiento.
- **`HAVING SUM(tot_srvcs) > 5000` repitiendo la agregación.** Obligatorio en PostgreSQL — un alias ahí falla.

**Gaps ejercitados:** 2 y 4, ambos correctamente.

---

### Query 3 — Ratio de compresión por especialidad — **PARCIAL**

**Código entregado:**

```sql
SELECT provider_type,
  COUNT(*) AS provider_count,
  ROUND(AVG(avg_mdcr_alowd_amt / NULLIF(avg_sbmtd_chrg,0)) * 100.00, 2) AS compression_ratio
FROM medicare_provider_service
WHERE avg_sbmtd_chrg > 0
GROUP BY provider_type
HAVING COUNT(*) >= 100
ORDER BY compression_ratio ASC;
```

**Resultado medido (top 3, 25 filas en total):**

| provider_type | provider_count | compression_ratio |
|---|---|---|
| Anesthesiology | 287 | 17.72 |
| Emergency Medicine | 220 | 22.38 |
| Pathology | 242 | 22.56 |

Los números son plausibles y la lógica del ratio es correcta. Tres problemas.

**Problema 1 — el `NULLIF` es código muerto.**

Medido sobre la tabla: filas con `avg_sbmtd_chrg = 0` → **0**. Filas con `avg_sbmtd_chrg IS NULL` → **0**. Además, el `WHERE avg_sbmtd_chrg > 0` ya elimina ambos casos antes de que la división se evalúe (`NULL > 0` es `NULL`, que no pasa el filtro, y `0 > 0` es falso).

El `NULLIF` está **escrito correctamente** — pegado al denominador, dentro de la división, que es exactamente lo que pide el gap 6. Pero no puede dispararse nunca. La consecuencia real no es de rendimiento: es que **el gap 6 no quedó ejercitado**. La protección nunca se puso a prueba, así que la query no demuestra dominio de ese punto.

**Problema 2 — el enunciado pedía `HAVING` doble y hay uno solo.**

El requerimiento original especificaba dos condiciones en `HAVING`. La query entregada tiene únicamente `COUNT(*) >= 100`. Falta la segunda condición. El resultado es incompleto respecto al enunciado, no incorrecto en sí mismo.

**Problema 3 — `provider_count` es un nombre engañoso.**

`COUNT(*)` no cuenta proveedores, cuenta filas proveedor+código. Es la misma confusión de Query 1, aquí en la etiqueta más que en la lógica: el filtro "al menos 100" probablemente pretendía decir "especialidades con suficientes proveedores", y está diciendo "especialidades con suficientes combinaciones proveedor+código".

**Lo que sí está bien y merece registrarse:** la elección deliberada del método `AVG(a/b)` sobre `SUM(a)/SUM(b)`, documentada en un comentario del archivo. Son preguntas distintas:

- `AVG(allowed / submitted)` — el ratio típico de una línea de facturación. Cada fila pesa igual, sin importar su volumen.
- `SUM(allowed) / SUM(submitted)` — el ratio agregado en dólares. Las líneas de alto volumen dominan el resultado.

Haber elegido una y escrito por qué es la parte más sólida de esta query.

**Gap ejercitado:** el 7, correctamente. El 6 quedó escrito pero no ejercitado. El 1 no era alcanzable con columnas `NUMERIC`.

---

### Query 4 — Facility versus non-facility por estado — **FALLA**

**Código entregado:**

```sql
SELECT state_abbr,
COUNT(*) AS total_services,
SUM(CASE WHEN place_of_srvc = 'F' THEN 1 ELSE 0 END) AS facility_services,
SUM(CASE WHEN place_of_srvc = 'O' THEN 1 ELSE 0 END) AS non_facility_services,
ROUND(SUM(CASE WHEN place_of_srvc = 'F' THEN 1 ELSE 0 END)*100.00/NULLIF(COUNT(*),0),2) AS facility_ratio
FROM medicare_provider_service
WHERE place_of_srvc IS NOT NULL
GROUP BY state_abbr
HAVING COUNT(*) > 200
ORDER BY 5 DESC;
```

**Error principal: `COUNT(*) AS total_services` no son servicios, son filas.** Y `facility_services` tampoco cuenta servicios — cuenta registros marcados con `F`, dándole el mismo peso a una línea de 3 servicios que a una de 5,000.

Este es el error que ya se había identificado y corregido en Query 2, cometido de nuevo dos queries después.

**Impacto medido — no es un problema de nombre, cambia la respuesta:**

| state_abbr | ratio por filas (entregado) | ratio por servicios (correcto) |
|---|---|---|
| IN | 71.01 % | 53.09 % |
| IL | 65.82 % | 41.63 % |
| VA | 53.82 % | 48.40 % |
| OH | 47.31 % | 51.70 % |
| OK | 52.38 % | 45.62 % |

Illinois cae de 65.82 % a 41.63 % y **pierde el segundo puesto del ranking**. Ohio, que en la versión entregada aparece por debajo de varios, sube al segundo lugar real. El orden de salida es distinto: la query no está mal etiquetada, está respondiendo otra pregunta.

**Versión correcta:**

```sql
SELECT state_abbr,
       SUM(tot_srvcs) AS total_services,
       SUM(CASE WHEN place_of_srvc = 'F' THEN tot_srvcs ELSE 0 END) AS facility_services,
       SUM(CASE WHEN place_of_srvc = 'O' THEN tot_srvcs ELSE 0 END) AS non_facility_services,
       ROUND(SUM(CASE WHEN place_of_srvc = 'F' THEN tot_srvcs ELSE 0 END) * 100.00
             / NULLIF(SUM(tot_srvcs), 0), 2) AS facility_ratio
FROM medicare_provider_service
WHERE place_of_srvc IN ('F','O')
GROUP BY state_abbr
HAVING SUM(tot_srvcs) > 200
ORDER BY facility_ratio DESC;
```

**Problema secundario — dos guardas muertas más.**

- `WHERE place_of_srvc IS NOT NULL` no filtra nada: medido, la columna solo contiene `F` (4,636 filas) y `O` (5,364 filas), cero nulos.
- `NULLIF(COUNT(*), 0)` no puede dispararse: `COUNT(*)` nunca vale 0 dentro de un grupo — un grupo existe porque tiene al menos una fila. Y el `HAVING COUNT(*) > 200` lo garantiza doblemente.

Sumadas al `NULLIF` muerto de Query 3, son tres protecciones en dos queries que no pueden ejecutarse nunca.

**Problema terciario — `ORDER BY 5` posicional.** Funciona, pero se rompe en silencio si se inserta una columna antes de la quinta. Conviene usar el alias.

**Lo que sí está bien, y es el mejor detalle técnico de la ronda:** `SUM(CASE ...) * 100.00 / NULLIF(...)`. La multiplicación por `100.00` ocurre **antes** de la división, porque `*` y `/` tienen la misma precedencia y se evalúan de izquierda a derecha. Eso convierte el numerador a `NUMERIC` antes de dividir, y evita el truncamiento.

Si se hubiera escrito `SUM(CASE ...) / COUNT(*) * 100.00`, el resultado habría sido `0` en todos los estados donde el ratio es menor a 100 %, porque `bigint / bigint` trunca a cero. **Este es el único lugar de las cinco queries donde el gap 1 se ejercitó de verdad, y quedó resuelto.**

**Gaps ejercitados:** 1 (correctamente) y 3 (sintaxis de `CASE WHEN`, correcta). Falló el gap 4 por segunda vez.

---

### Query 5 — Top-3 procedimientos por especialidad — **CORRECTO**

**Código entregado:**

```sql
WITH ranked AS (
  SELECT provider_type,
    hcpcs_cd,
    MAX(hcpcs_desc) AS hcpcs_desc,
    ROUND(SUM(tot_srvcs * avg_mdcr_pymt_amt), 2) AS total_paid,
    ROW_NUMBER() OVER (
      PARTITION BY provider_type
      ORDER BY SUM(tot_srvcs * avg_mdcr_pymt_amt) DESC
    ) AS ranking
  FROM medicare_provider_service
  GROUP BY provider_type, hcpcs_cd
)
SELECT provider_type, ranking, hcpcs_cd, hcpcs_desc, total_paid
FROM ranked
WHERE ranking <= 3
ORDER BY provider_type, ranking;
```

**Resultado medido (primeras filas):**

| provider_type | ranking | hcpcs_cd | total_paid |
|---|---|---|---|
| Advanced Heart Failure and Transplant Cardiology | 1 | 99215 | 36,559.80 |
| Advanced Heart Failure and Transplant Cardiology | 2 | 99291 | 14,480.40 |
| Advanced Heart Failure and Transplant Cardiology | 3 | 99232 | 10,868.88 |
| Allergy/ Immunology | 1 | J2357 | 44,773.18 |
| Allergy/ Immunology | 2 | 95004 | 29,890.06 |

Corre limpio. Verificado además: cero filas con `provider_type` nulo y cero filas con `tot_srvcs` o `avg_mdcr_pymt_amt` nulos, así que no hay grupos fantasma ni `total_paid` nulos.

Tres decisiones correctas, las tres documentadas en comentarios del archivo:

**Decisión 1 — `SUM(a * b)` y no `SUM(a) * AVG(b)`.** Cada grupo `(provider_type, hcpcs_cd)` agrupa hasta 62 NPIs distintos, cada uno con su propio `avg_mdcr_pymt_amt`. El monto pagado debe calcularse fila por fila y sumarse después. `SUM(tot_srvcs) * AVG(avg_mdcr_pymt_amt)` habría multiplicado el total de servicios de todos los proveedores por un promedio simple de tarifas — un número sin significado. Es una variante del gap 7.

**Decisión 2 — `ROW_NUMBER()` en vez de `DENSE_RANK()`.** Con un empate en el tercer puesto, `DENSE_RANK()` devuelve más de 3 filas para esa especialidad; `ROW_NUMBER()` garantiza exactamente 3 siempre. Vale registrar que **ninguna de las dos es objetivamente correcta**: `DENSE_RANK()` es más fiel a "los top 3 incluyendo empates", `ROW_NUMBER()` es más fiel a "exactamente 3 filas". Es una decisión de producto, y estar documentada es lo que la hace defendible.

**Decisión 3 — quitar el `SELECT DISTINCT` del CTE.** Era redundante: el `GROUP BY provider_type, hcpcs_cd` ya garantiza unicidad de esa combinación.

**Punto técnico que conviene tener claro para una entrevista:** aplicar una window function sobre una agregación —`ROW_NUMBER() OVER (... ORDER BY SUM(x) DESC)` en una query con `GROUP BY`— es válido en PostgreSQL porque **las window functions se evalúan después del `GROUP BY`**. El orden real de evaluación es:

```
FROM → WHERE → GROUP BY → HAVING → WINDOW FUNCTIONS → SELECT → DISTINCT → ORDER BY → LIMIT
```

Ese orden explica de una sola vez por qué `HAVING` no acepta alias (corre antes del `SELECT`), por qué `ORDER BY` sí (corre después), y por qué una window function puede recibir un `SUM()` como argumento.

**Supuesto que conviene documentar en el README:** `tot_srvcs * avg_mdcr_pymt_amt` es una estimación del monto pagado, no una cifra exacta. CMS publica el promedio por servicio, no el total. Es la aproximación estándar para este dataset, pero es una aproximación.

---

## 3. Tabla resumen

| Query | Veredicto | Error principal | Gaps del diagnóstico realmente ejercitados |
|---|---|---|---|
| 1 | PARCIAL | `COUNT(*)` mide filas, no proveedores | ninguno — falló el 4 |
| 2 | CORRECTO | — | 2, 4 |
| 3 | PARCIAL | `NULLIF` muerto; falta el segundo `HAVING` | 7 sí; 6 escrito pero no ejercitado |
| 4 | FALLA | `COUNT(*)` etiquetado como servicios; cambia el ranking | 1 sí y bien; 3 sí; falló el 4 otra vez |
| 5 | CORRECTO | — | window functions (fuera de la lista de 7) |

**Total: 2 correctas de 5.**

Gaps del diagnóstico original que **quedaron cerrados** con evidencia: el 1 (en Query 4), el 2 (Query 2), el 3 (Query 4), el 7 (Queries 3 y 5).
Gaps que **siguen abiertos**: el 4 (falló dos veces), el 6 (escrito pero nunca puesto a prueba), el 5 (`LEFT JOIN` — ninguna de las 5 queries usó joins, no se tocó).

---

## 4. Los tres patrones de error que hay que estudiar

Los 7 gaps del diagnóstico de julio ya no son el problema principal. El problema son tres patrones nuevos que aparecen por encima de la sintaxis.

### Patrón A — No fijar la unidad de medida antes de escribir el `SELECT`

Apareció en Query 1 y en Query 4. Ya se había corregido en Query 2, lo que confirma que el conocimiento existe pero no se aplica de forma sistemática: se arregló la instancia, no el hábito.

La causa raíz es escribir `COUNT(*)` por reflejo cuando la pregunta dice "cuántos". "Cuántos" es ambiguo en una tabla cuya fila no es la unidad que se quiere contar.

**Contramedida:** antes de escribir cualquier agregación, responder por escrito la pregunta *¿una fila de esta tabla es una unidad de lo que quiero contar?* Si la respuesta es no, `COUNT(*)` está descartado de entrada.

### Patrón B — Guardas defensivas que no pueden dispararse

Tres instancias en dos queries: el `NULLIF` de Query 3, el `WHERE ... IS NOT NULL` de Query 4, el `NULLIF(COUNT(*), 0)` de Query 4.

El riesgo real no es el rendimiento, es epistemológico: **una protección que nunca se ejecuta da la sensación de haber cubierto un caso que en realidad nunca se probó.** Query 3 parece cerrar el gap 6 y no lo cierra.

**Contramedida:** cada vez que se escriba un `NULLIF`, un `COALESCE` o un `WHERE ... IS NOT NULL`, correr aparte la query que cuenta cuántas filas activan esa guarda. Si el conteo da cero, hay que decidir conscientemente entre borrar la guarda o dejarla documentada como defensa a futuro — pero sabiendo que no está ejercitada.

### Patrón C — Entregar sin releer el enunciado completo

Query 3 pedía dos condiciones en `HAVING` y se entregó con una.

**Contramedida:** antes de dar por cerrada una query, convertir el enunciado en una lista de verificación y marcar cada punto contra el SQL escrito.

### Sobre el método de construcción

Las dos queries correctas (2 y 5) son las que tienen comentarios de razonamiento en el archivo. Las dos que fallaron (1 y 4) no tienen ninguno. La correlación es demasiado limpia para ignorarla: **escribir el porqué antes del SQL es lo que separó lo correcto de lo incorrecto en esta ronda.**

El método a sostener es construir en capas, corriendo la query en cada paso:

```
SELECT + FROM + WHERE   → correr y mirar las filas crudas
+ GROUP BY              → correr y verificar la granularidad
+ agregaciones          → correr y verificar las unidades
+ HAVING                → correr y verificar cuántos grupos sobreviven
+ ORDER BY / LIMIT
```

---

## 5. Decisión sobre el siguiente paso

Con 2 de 5, **no corresponde escalar de la muestra de 10K al dataset completo de 9.78M**. Escalar ahora multiplicaría por mil el volumen de una pregunta mal formulada, y los tiempos de ejecución largos harían más caro cada ciclo de corrección. La optimización de índices y las visualizaciones quedan para después de que las queries midan lo correcto.

Corresponde una ronda focalizada de 3 queries nuevas sobre la misma muestra de 10K, atacando los patrones A, B y C.

### Ejercicio 6 — Unidad de medida explícita (ataca A)

Una sola query, con un solo `GROUP BY` por `provider_type`. Debe devolver cuatro columnas de volumen en la misma fila: proveedores distintos, filas, servicios totales y beneficiarios totales. Ordenada por servicios.

Después de correrla, escribir en un comentario del archivo cuál de las cuatro columnas responde la pregunta "¿qué especialidad domina Medicare?" y por qué las otras tres no.

### Ejercicio 7 — Una guarda que sí se dispara (ataca B)

Ratio de `avg_mdcr_pymt_amt` sobre `avg_mdcr_alowd_amt` por estado.

Restricción dura: **prohibido usar `WHERE` para filtrar el denominador.** El `NULLIF` debe ser la única protección.

Se entregan dos queries: la del ratio, y una segunda que demuestre con un conteo que existe al menos una fila donde el `NULLIF` se dispara. Si en la muestra de 10K no existe ninguna, la segunda query debe demostrar esa ausencia, y entonces hay que elegir otro denominador que sí tenga ceros o nulos.

### Ejercicio 8 — Enunciado completo, sin atajos (ataca C y A)

Agrupar por `provider_type` **y** `place_of_srvc` — dos dimensiones en un solo `GROUP BY`. Devolver servicios totales, pago total y pago promedio por servicio.

Filtrar con **dos** condiciones en `HAVING`: un mínimo de servicios y un mínimo de pago total. Ordenar por pago promedio por servicio descendente, top 20.

El pago promedio por servicio debe ser una razón de sumas, no un promedio de razones. En un comentario, explicar qué pregunta distinta respondería la otra forma.

---

## 6. Corrección pendiente en la documentación del proyecto

Las instrucciones del proyecto dicen "schema slim 12 columnas". El número real es **18**. El staging sí tiene 28, que coincide con lo documentado. Hay que corregir el 12 por 18.
