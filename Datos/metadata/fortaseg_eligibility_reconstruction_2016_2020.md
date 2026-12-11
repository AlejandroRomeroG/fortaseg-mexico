# Reconstrucción de elegibilidad FORTASEG, 2016-2020

## Objetivo y regla de validación

Este ejercicio codifica primero las reglas publicadas y sólo después compara la selección reconstruida con los padrones observados. La lista de beneficiarios no se usa para calibrar ponderadores, umbrales ni transformaciones. Se distinguen tres niveles de evidencia:

1. `independently_reconstructed`: cálculo desde un insumo histórico del universo completo.
2. `official_complete_component_roster`: unión de subconjuntos completos publicados por el SESNSP, con verificación de los valores mostrados, pero sin recalcular el universo crudo completo.
3. `blocked`: la regla está documentada, pero faltan insumos administrativos o archivos de trabajo y no se imputa una selección.

Fuentes jurídicas oficiales: [2016](https://sidof.segob.gob.mx/notas/docFuente/5423083), [2017](https://sidof.segob.gob.mx/notas/docFuente/5469803), [2018](https://sidof.segob.gob.mx/notas/docFuente/5511476), [2019](https://sidof.segob.gob.mx/notas/docFuente/5550497) y [2020](https://sidof.segob.gob.mx/notas/docFuente/5584605).

## Reglas anuales

### 2016

La elegibilidad principal ordena a todos los municipios por

```text
IE = A + B + C + D
```

donde población pesa 20%, incidencia y combate a la delincuencia 40%, características municipales 20% y estado de fuerza 20%. Dentro de incidencia, el nivel vigente pesa 30% del criterio y la disminución interanual 70%. Las características municipales usan: destino turístico 25%, frontera 30%, conurbación 15% y proximidad a alta incidencia 30%. Se eligen los primeros 300.

Existe además una elegibilidad complementaria separada: 84 registros que habían cumplido los requisitos de la segunda ministración SUBSEMUN 2015 sin recibirla. En el padrón observado, 76 se superponen con la lista principal y 8 son adicionales, para 308 receptores únicos.

La reproducción del ranking está bloqueada por el RNPSP al 30 de noviembre de 2015, la policía estatal destacamentada, los extractos históricos de incidencia y los padrones anuales de características municipales.

### 2017

Se conserva `IE = A + B + C + D` y se seleccionan los primeros 300, excluyendo municipios que declinaron totalmente FORTASEG 2016. Los pesos generales siguen en 20% población, 40% incidencia, 20% características y 20% estado de fuerza.

La mitad del criterio de características corresponde a crecimiento económico. La otra mitad se reparte entre destino turístico, frontera, conurbación y proximidad geográfica. El estado de fuerza estatal se asigna al municipio con 30% por población y 70% por incidencia.

El ranking no puede reproducirse exactamente sin el RNPSP al 30 de noviembre de 2016, la policía estatal destacamentada, el archivo municipal de PIB, los extractos históricos de incidencia y el archivo de declinaciones.

### 2018

Se seleccionan los primeros 300 por `IE = A + B + C + D`. Los pesos cambian a población 30%, incidencia 20%, capacidad de operación policial 30% y características municipales 20%.

La capacidad policial combina en partes iguales: policías activos aprobados en control de confianza y capacidad respecto al estándar mínimo de 1.3 policías por cada mil habitantes. Las características se dividen en 15% económico-turísticas y 5% geográficas.

Se excluyen municipios que declinaron FORTASEG 2017 y los que registraban al menos 40% de recursos disponibles al 31 de diciembre de 2017 en RISS, salvo la excepción por declaratorias de desastre de los sismos de septiembre de 2017.

La reproducción exacta está bloqueada por RNPSP/CNCA, policía estatal destacamentada, RISS, PIB municipal, oferta hotelera y los archivos históricos de turismo, frontera, conurbación y proximidad.

### 2019

No existe un índice escalar ni ranking general. La lista es la unión:

```text
M252 = MP ∪ MF ∪ MPto ∪ MET
```

- `MP`: población proyectada en 2018 mayor o igual a 100 mil.
- `MF`: población mayor o igual a 50 mil, municipio fronterizo o en franja de 20 km y conductas antisociales mayores a 89.15%.
- `MPto`: población mayor o igual a 50 mil, puerto y conductas antisociales mayores a 89.15%.
- `MET`: población mayor o igual a 50 mil, índice de especialización turística mayor a 1.1 y conductas antisociales mayores a 89.15%.

La presentación oficial `PRESENTACION_FASP_FORTASEG_2019.pdf`, páginas 39-41, publica los resultados completos de los tres subconjuntos especiales: 2 `MF`, 3 `MPto` y 13 `MET`, junto con sus valores. La transcripción auditable está en `Datos/metadata/fortaseg_2019_special_criterion_roster.csv`.

Con la proyección histórica CONAPO se recuperan independientemente 234 municipios `MP`. La unión con los 18 registros especiales produce 252 municipios y coincide exactamente con los 252 beneficiarios observados: 252 verdaderos positivos, cero falsos positivos y cero falsos negativos.

Esta es una reproducción exacta de la unión publicada, pero no una recalculación independiente de DENUE, ENVIPE, puertos y frontera sobre los 2,457 municipios. Para esa prueba más exigente sigue haciendo falta el archivo crudo completo usado por el SESNSP.

### 2020

Tampoco existe ranking general. La lista de 286 es la unión de seis subconjuntos:

- `MP`: población proyectada en 2019 mayor o igual a 100 mil.
- `MPIDC`: población mayor o igual a 50 mil y cuatro indicadores por encima de sus promedios nacionales: policías por mil habitantes, disminución delictiva, avance CUP y aprobación en control de confianza.
- `MPTID`: población mayor o igual a 50 mil, destino turístico e incidencia de alto impacto mayor o igual al promedio nacional.
- `MPFID`: población mayor o igual a 50 mil, frontera o franja fronteriza e incidencia mayor o igual al promedio nacional.
- `MPCPG`: población mayor o igual a 50 mil, conurbación, proximidad a un municipio por encima de la desviación estándar nacional y la condición publicada de incidencia propia.
- `MCAP`: cabecera municipal considerada capital estatal.

El criterio `MP` recupera 238 de los 286 beneficiarios y no genera ningún falso positivo. Su precisión es 100% y su cobertura de la lista final es 83.2%. Los 48 beneficiarios restantes están todos entre 50 mil y 100 mil habitantes y se guardan en `fortaseg_2020_unresolved_special_beneficiaries`.

La unión completa está bloqueada principalmente por los archivos municipales de RNPSP, policía estatal destacamentada, CUP y control de confianza, además de los padrones exactos de turismo, frontera, conurbación, capitalidad, la matriz de colindancias y el extracto de incidencia con corte al 30 de septiembre de 2019.

## Prioridad para la consulta en papel

1. Buscar primero los libros de Excel, memorias de cálculo o impresiones que contengan una fila por municipio y las columnas `IE`, componentes, ranking y exclusiones de 2016-2018.
2. Para 2020, fotografiar o escanear las páginas que asignen a cada uno de los 48 municipios pendientes a `MPIDC`, `MPTID`, `MPFID`, `MPCPG` o `MCAP`.
3. Capturar encabezados, notas al pie, fecha de corte, unidades y promedios nacionales, no sólo los valores de beneficiarios.
4. Incluir siempre las primeras filas no seleccionadas de 2016-2018 y todos los municipios no beneficiarios que cumplieran parcialmente criterios en 2019-2020; son necesarios para detectar empates, exclusiones y falsos positivos.
5. Registrar nombre de expediente, caja, carpeta, folio y orden de las hojas para mantener trazabilidad documental.

## Productos reproducibles

- `Codigo/02_clean/24_fortaseg_eligibility_reconstruction.R`
- `Datos/processed/fortaseg/fortaseg_eligibility_formula_inventory.{csv,parquet}`
- `Datos/processed/fortaseg/fortaseg_2019_special_criterion_roster.{csv,parquet}`
- `Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_municipality_year.{csv,parquet}`
- `Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_validation.{csv,parquet}`
- `Datos/processed/fortaseg/fortaseg_2020_unresolved_special_beneficiaries.{csv,parquet}`
- `Codigo/tests/05_validate_fortaseg_eligibility_reconstruction.R`
