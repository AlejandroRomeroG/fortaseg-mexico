Muestras comparables VEB/FORTASEG — 26 de octubre de 2026

Selección exclusivamente mediante características de 2015; este script no lee resultados VEB.
Original: 258 asignados en 2020 y 1712 nunca asignados en 2016–2020.
Soporte marginal común: 36 asignados y 86 controles.
Principal emparejada: 17 pares, 34 municipios, 9 estados.
Reglas: estado exacto, razón de poblaciones de 2015 ≤1.25, sin reemplazo y brechas medias absolutas ≤0.10 SD fijas de soporte en las tres covariables.
Se maximiza el número de pares y luego se minimiza la suma de distancias Mahalanobis al cuadrado. HiGHS corrobora ambos óptimos de lpSolve.
Las SD se fijan antes de emparejar. covariate_balance.csv también entrega SMD con SD recalculada, varianzas, cuantiles y distancia KS; balance de medias no garantiza igualdad de distribuciones.
La muestra marginal se conserva como sensibilidad y no se declara equilibrada.
sample_membership.csv contiene únicamente incluidos y repite un municipio si pertenece a varias muestras. Llave: sample_id+cvegeo. weight=1. pair_id sólo se aplica a matched_state.
municipality_selection_audit.csv conserva todos los municipios del archivo fuente y registra razones de exclusión; eligible_edges.csv conserva todos los pares admisibles.
El emparejamiento cambia la población objetivo: municipios beneficiarios de menor población con comparación factible. No extrapolar a los 258 receptores originales ni al efecto nacional.
Las covariables de 2015 y el balance no eliminan selección por violencia ni verifican tendencias paralelas. La historia de subvenciones y el cambio de captura requieren evaluación separada.
No se modifica el RD ni se elimina a receptores bajo el umbral para construir un diseño sharp.
Reproducción: Rscript Codigo/03_build_panel/83_veb_comparable_samples.R

Balance de la muestra principal (brecha = media tratada − media control):
               variable mean_treated mean_control mean_difference
                 <char>        <num>        <num>           <num>
1:  log_population_2015    11.110441   11.0920659     0.018375003
2: marginalization_2015     0.874109    0.8697358     0.004373181
3:  log_revenue_pc_2015     8.317159    8.2865385     0.030620608
   smd_fixed_support smd_within_sample_pooled variance_ratio ks_distance
               <num>                    <num>          <num>       <num>
1:        0.09924559               0.09276058      1.3109194   0.1764706
2:        0.09973495               0.11579330      2.4131567   0.2941176
3:        0.08875690               0.07706214      0.7450052   0.1764706

Pares: asignado en 2020 / nunca asignado en 2016–2020; claves municipales entre paréntesis.
pair_001 | Aguascalientes | San Francisco de los Romo (01011) / Rincón de Romos (01007)
pair_002 | Chiapas | Tonalá (07097) / Cintalapa de Figueroa (07017)
pair_003 | Durango | Pueblo Nuevo (10023) / Santiago Papasquiaro (10032)
pair_004 | Hidalgo | Actopan (13003) / Tezontepec de Aldama (13067)
pair_005 | Jalisco | Chapala (14030) / Atotonilco el Alto (14013)
pair_006 | Jalisco | San Juan de los Lagos (14073) / Ameca (14006)
pair_007 | Jalisco | Tala (14083) / Zapotlanejo (14124)
pair_008 | México | Amecameca (15009) / Xonacatlán (15115)
pair_009 | México | Jilotepec (15045) / Otzolotepec (15067)
pair_010 | México | Teoloyucan (15091) / Jiquipilco (15047)
pair_011 | México | Teotihuacán (15092) / Jocotitlán (15048)
pair_012 | México | Valle de Bravo (15110) / Temascalcingo (15085)
pair_013 | Querétaro | Pedro Escobedo (22012) / Colón (22005)
pair_014 | Tabasco | Tenosique (27017) / Tacotalpa (27015)
pair_015 | Veracruz de Ignacio de la Llave | Acayucan (30003) / Emiliano Zapata (30065)
pair_016 | Veracruz de Ignacio de la Llave | Las Choapas (30061) / Perote (30128)
pair_017 | Veracruz de Ignacio de la Llave | Fortín (30068) / Medellín de Bravo (30105)
