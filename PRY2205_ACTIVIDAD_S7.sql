-- PRY2205 - Semana 7: Optimizando consultas SQL
-- SpaceLive Producciones
-- Ejecutar como PRY2205_S7, despues del esquema poblado oficial.
-- La secuencia SEQ_DET_BONIF ya existe en dicho esquema.

-- CASO 1: Bonificaciones de trabajadores
CREATE OR REPLACE SYNONYM syn_trabajador FOR trabajador;
CREATE OR REPLACE SYNONYM syn_bono_antiguedad FOR bono_antiguedad;
CREATE OR REPLACE SYNONYM syn_tickets_concierto FOR tickets_concierto;

-- Regenerar exclusivamente la tabla de resultados de la simulacion.
DELETE FROM detalle_bonificaciones_trabajador;

INSERT INTO detalle_bonificaciones_trabajador (
    num, rut, nombre_trabajador, sueldo_base, num_ticket, direccion,
    sistema_salud, monto, bonif_x_ticket, simulacion_x_ticket, simulacion_antiguedad
)
SELECT seq_det_bonif.NEXTVAL AS num,
    t.numrut || '-' || t.dvrut AS rut,
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) AS nombre_trabajador,
    TO_CHAR(t.sueldo_base, 'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS sueldo_base,
    NVL(TO_CHAR(tc.nro_ticket), 'No hay info') AS num_ticket,
    INITCAP(t.direccion) AS direccion,
    i.nombre_isapre AS sistema_salud,
    TO_CHAR(NVL(tc.monto_ticket, 0), 'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS monto,
    TO_CHAR(CASE WHEN tc.monto_ticket IS NULL THEN 0
                 WHEN tc.monto_ticket <= 50000 THEN 0
                 WHEN tc.monto_ticket <= 100000 THEN ROUND(tc.monto_ticket * 0.05)
                 ELSE ROUND(tc.monto_ticket * 0.07) END,
            'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS bonif_x_ticket,
    TO_CHAR(t.sueldo_base + CASE WHEN tc.monto_ticket IS NULL THEN 0
                 WHEN tc.monto_ticket <= 50000 THEN 0
                 WHEN tc.monto_ticket <= 100000 THEN ROUND(tc.monto_ticket * 0.05)
                 ELSE ROUND(tc.monto_ticket * 0.07) END,
            'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS simulacion_x_ticket,
    TO_CHAR(ROUND(t.sueldo_base * (1 + NVL(b.porcentaje, 0))),
            'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS simulacion_antiguedad
FROM syn_trabajador t
LEFT JOIN syn_tickets_concierto tc ON t.numrut = tc.numrut_t
LEFT JOIN syn_bono_antiguedad b
    ON TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecing)/12)
       BETWEEN b.limite_inferior AND b.limite_superior
INNER JOIN isapre i ON t.cod_isapre = i.cod_isapre
WHERE i.porc_descto_isapre > 4
  AND TRUNC(MONTHS_BETWEEN(SYSDATE, t.fecnac)/12) < 50;
COMMIT;
-- Si no existe tramo de antiguedad aplicable, se conserva el sueldo base.
SELECT * FROM detalle_bonificaciones_trabajador
ORDER BY TO_NUMBER(REPLACE(REPLACE(monto, '$', ''), '.', '')) DESC,
         nombre_trabajador ASC;

-- CASO 2, etapa 1: Vista de solo lectura
CREATE OR REPLACE SYNONYM syn_bono_escolar FOR bono_escolar;
CREATE OR REPLACE SYNONYM syn_asignacion_familiar FOR asignacion_familiar;
CREATE OR REPLACE VIEW V_AUMENTOS_ESTUDIOS AS
SELECT TO_CHAR(t.numrut, 'FM99G999G999',
        'NLS_NUMERIC_CHARACTERS='',.''') AS RUT_TRABAJADOR,
    INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno) AS TRABAJADOR,
    b.descrip AS DESCRIP,
    TO_CHAR(NVL(b.porc_bono, 0), 'FM00000000') AS PCT_ESTUDIOS,
    t.sueldo_base AS SUELDO_ACTUAL,
    ROUND(t.sueldo_base * NVL(b.porc_bono, 0)/100) AS AUMENTO,
    TO_CHAR(ROUND(t.sueldo_base * (1 + NVL(b.porc_bono, 0)/100)),
        'FM$999G999G990','NLS_NUMERIC_CHARACTERS='',.''') AS SUELDO_AUMENTADO
FROM syn_trabajador t
INNER JOIN syn_bono_escolar b ON t.id_escolaridad_t = b.id_escolar
LEFT JOIN tipo_trabajador tt ON t.id_categoria_t = tt.id_categoria
WHERE tt.desc_categoria = 'CAJERO'
   OR t.numrut IN (SELECT numrut_t FROM syn_asignacion_familiar
                   GROUP BY numrut_t HAVING COUNT(*) BETWEEN 1 AND 2)
WITH READ ONLY;
SELECT * FROM V_AUMENTOS_ESTUDIOS ORDER BY PCT_ESTUDIOS ASC, TRABAJADOR ASC;

-- CASO 2, etapa 2: Comparacion de planes de ejecucion
-- Retirar solo los indices de esta actividad si ya existen.
BEGIN
    FOR r IN (SELECT index_name FROM user_indexes WHERE index_name IN
        ('IDX_TRAB_APMATERNO','IDX_TRAB_UPPER_APMATERNO')) LOOP
        EXECUTE IMMEDIATE 'DROP INDEX ' || r.index_name;
    END LOOP;
END;
/

-- ANTES: consulta 1
EXPLAIN PLAN FOR
SELECT numrut, fecnac, t.nombre, appaterno, t.apmaterno
FROM trabajador t JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- ANTES: consulta 2
EXPLAIN PLAN FOR
SELECT numrut, fecnac, t.nombre, appaterno, t.apmaterno
FROM trabajador t JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

CREATE INDEX IDX_TRAB_APMATERNO ON trabajador(apmaterno);
CREATE INDEX IDX_TRAB_UPPER_APMATERNO ON trabajador(UPPER(apmaterno));
BEGIN
    DBMS_STATS.GATHER_TABLE_STATS(ownname => 'PRY2205_S7',
        tabname => 'TRABAJADOR', cascade => TRUE);
END;
/

-- DESPUES: consulta 1
EXPLAIN PLAN FOR
SELECT numrut, fecnac, t.nombre, appaterno, t.apmaterno
FROM trabajador t JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY 3;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- DESPUES: consulta 2
EXPLAIN PLAN FOR
SELECT numrut, fecnac, t.nombre, appaterno, t.apmaterno
FROM trabajador t JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY 3;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

-- Resultados observados el 07-12-2026:
-- Ambas consultas: TABLE ACCESS FULL (costo 4) antes de los indices.
-- Ambas consultas: INDEX RANGE SCAN (costo 3) despues de los indices.
-- Reduccion del costo estimado: 25%; no equivale a tiempo real medido.
-- El plan puede variar segun estadisticas y version de Oracle.
