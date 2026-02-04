-- Creación de base de datos

DROP DATABASE IF EXISTS transporte;

CREATE DATABASE transporte WITH ENCODING = 'UTF8';

\c transporte


-- Creación de tablas

-- Dimensión tiempo

CREATE TABLE año(
    año SMALLINT
);

CREATE TABLE mes(
    id_mes INT,
    desc_mes VARCHAR(100) NOT NULL,
    año SMALLINT NOT NULL
);

CREATE TABLE dia(
    fecha DATE,
    id_mes INT NOT NULL
);

CREATE TABLE hora(
    id_hora BIGINT,
    desc_hora TIME NOT NULL,
    fecha DATE NOT NULL
);


-- Dimensión flota

CREATE TABLE tipo_transporte(
    id_tipo_transporte CHAR(2),
    desc_transporte VARCHAR(100) NOT NULL
);

CREATE TABLE linea(
    id_linea CHAR(5),
    id_tipo_transporte CHAR(2) NOT NULL
);

CREATE TABLE ruta(
    id_ruta CHAR(8),
    id_linea CHAR(5) NOT NULL
);

CREATE TABLE unidad(
    id_unidad CHAR(4),
    capacidad INT NOT NULL,
    id_ruta CHAR(8) NOT NULL
);


-- Dimensión servicio

CREATE TABLE servicio(
    id_servicio CHAR(2),
    desc_servicio VARCHAR(100) NOT NULL
);


-- Dimensión conductor
CREATE TABLE conductor(
    rfc CHAR(13),
    nombre VARCHAR(150) NOT NULL
);


-- Dimensión incidencia

CREATE TABLE incidencia(
    id_incidencia CHAR(5),
    desc_incidencia VARCHAR(100) NOT NULL
);


-- Tabla de hechos

CREATE TABLE hechos(
    id_hora_salida BIGINT,
    id_hora_llegada BIGINT NOT NULL,
    id_hora_llegada_est BIGINT NOT NULL,
    id_unidad CHAR(4),
    id_servicio CHAR(2),
    rfc CHAR(13),
    id_incidencia CHAR(5),
    pasajeros INT NOT NULL,
    retraso INT,
    tiempo_viaje INT
);


-- Llaves primarias y foráneas

-- Definición de llaves primarias

ALTER TABLE año ADD CONSTRAINT pk_año PRIMARY KEY (año);

ALTER TABLE mes ADD CONSTRAINT pk_mes PRIMARY KEY (id_mes);
ALTER TABLE dia ADD CONSTRAINT pk_dia PRIMARY KEY (fecha);
ALTER TABLE hora ADD CONSTRAINT pk_hora PRIMARY KEY (id_hora);

ALTER TABLE tipo_transporte ADD CONSTRAINT pk_tipo_transporte PRIMARY KEY (id_tipo_transporte);
ALTER TABLE linea ADD CONSTRAINT pk_linea PRIMARY KEY (id_linea);
ALTER TABLE ruta ADD CONSTRAINT pk_ruta PRIMARY KEY (id_ruta);
ALTER TABLE unidad ADD CONSTRAINT pk_unidad PRIMARY KEY (id_unidad);

ALTER TABLE servicio ADD CONSTRAINT pk_servicio PRIMARY KEY (id_servicio);

ALTER TABLE conductor ADD CONSTRAINT pk_conductor PRIMARY KEY (rfc);

ALTER TABLE incidencia ADD CONSTRAINT pk_incidencia PRIMARY KEY (id_incidencia);

ALTER TABLE hechos
ADD CONSTRAINT pk_hechos PRIMARY KEY (
    id_hora_salida,
    id_unidad,
    id_servicio,
    rfc
);


-- Definición de llaves foráneas

ALTER TABLE mes
ADD CONSTRAINT fk_mes_año FOREIGN KEY (año) REFERENCES año(año);

ALTER TABLE dia
ADD CONSTRAINT fk_dia_mes FOREIGN KEY (id_mes) REFERENCES mes(id_mes);

ALTER TABLE hora
ADD CONSTRAINT fk_hora_dia FOREIGN KEY (fecha) REFERENCES dia(fecha);

ALTER TABLE linea
ADD CONSTRAINT fk_linea_tipo FOREIGN KEY (id_tipo_transporte)
REFERENCES tipo_transporte(id_tipo_transporte);

ALTER TABLE ruta
ADD CONSTRAINT fk_ruta_linea FOREIGN KEY (id_linea)
REFERENCES linea(id_linea);

ALTER TABLE unidad
ADD CONSTRAINT fk_unidad_ruta FOREIGN KEY (id_ruta)
REFERENCES ruta(id_ruta);

ALTER TABLE hechos
ADD CONSTRAINT fk_hechos_hora_salida FOREIGN KEY (id_hora_salida) REFERENCES hora(id_hora),
ADD CONSTRAINT fk_hechos_hora_llegada FOREIGN KEY (id_hora_llegada) REFERENCES hora(id_hora),
ADD CONSTRAINT fk_hechos_hora_est FOREIGN KEY (id_hora_llegada_est) REFERENCES hora(id_hora),
ADD CONSTRAINT fk_hechos_unidad FOREIGN KEY (id_unidad) REFERENCES unidad(id_unidad),
ADD CONSTRAINT fk_hechos_servicio FOREIGN KEY (id_servicio) REFERENCES servicio(id_servicio),
ADD CONSTRAINT fk_hechos_conductor FOREIGN KEY (rfc) REFERENCES conductor(rfc),
ADD CONSTRAINT fk_hechos_incidencia FOREIGN KEY (id_incidencia) REFERENCES incidencia(id_incidencia);


-- Triggers

CREATE OR REPLACE FUNCTION calcular_retraso_trigger()
RETURNS TRIGGER AS $$
BEGIN
IF NEW.id_hora_llegada_est IS NOT NULL AND NEW.id_hora_llegada IS NOT NULL THEN
        NEW.retraso := (
            EXTRACT(EPOCH FROM (
                TO_TIMESTAMP(NEW.id_hora_llegada::text, 'YYYYMMDDHH24MI') -
                TO_TIMESTAMP(NEW.id_hora_llegada_est::text, 'YYYYMMDDHH24MI')
            )) / 60
        );
    ELSE
        NEW.retraso := NULL;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_calcular_retraso
BEFORE INSERT OR UPDATE ON hechos
FOR EACH ROW
EXECUTE FUNCTION calcular_retraso_trigger();

CREATE OR REPLACE FUNCTION calcular_tiempo_viaje_trigger()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.id_hora_llegada IS NOT NULL AND NEW.id_hora_salida IS NOT NULL THEN
        NEW.tiempo_viaje := (
            EXTRACT(EPOCH FROM (
                TO_TIMESTAMP(NEW.id_hora_llegada::text, 'YYYYMMDDHH24MI') -
                TO_TIMESTAMP(NEW.id_hora_salida::text, 'YYYYMMDDHH24MI')
            )) / 60
        );
    ELSE
        NEW.tiempo_viaje := NULL;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_calcular_tiempo_viaje
BEFORE INSERT OR UPDATE ON hechos
FOR EACH ROW
EXECUTE FUNCTION calcular_tiempo_viaje_trigger();


-- Creación de índices

CREATE INDEX idx_desc_hora ON hora (desc_hora);

CREATE INDEX idx_id_hora_salida ON hechos (id_hora_salida);


-- Consultas

-- Total de viajes realizados por línea y por día/mes
SELECT m.desc_mes, f.fecha, l.id_linea, COUNT(tiempo_viaje) AS Conteo_viajes
FROM hechos h 
JOIN hora ho ON h.id_hora_salida = ho.id_hora
JOIN dia f ON ho.fecha = f.fecha
JOIN mes m ON f.id_mes = m.id_mes
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN ruta r ON u.id_ruta = r.id_ruta
JOIN linea l ON r.id_linea = l.id_linea
GROUP BY GROUPING SETS (
(m.desc_mes, f.fecha, l.id_linea),
(m.desc_mes, f.fecha),
(m.desc_mes)
)
ORDER BY m.desc_mes, f.fecha, l.id_linea;

-- Nivel de ocupación promedio y máximo por hora y por línea
SELECT ho.desc_hora, l.id_linea, ROUND(AVG(pasajeros), 2) AS ocupacion_promedio, MAX(pasajeros) AS ocupacion_maxima
FROM hechos h 
JOIN hora ho ON h.id_hora_salida = ho.id_hora
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN ruta r ON u.id_ruta = r.id_ruta
JOIN linea l ON r.id_linea = l.id_linea
GROUP BY ho.desc_hora, l.id_linea
ORDER BY ho.desc_hora, l.id_linea;

-- Identificar rutas con retrasos sistemáticos o saturación de pasajeros
SELECT r.id_ruta, ROUND(AVG(h.retraso), 2) AS retraso_promedio, ROUND(AVG(h.pasajeros - u.capacidad), 2) AS saturacion_promedio
FROM hechos h 
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN ruta r ON u.id_ruta = r.id_ruta
WHERE h.retraso > 0 AND h.pasajeros - u.capacidad > 0 
GROUP BY r.id_ruta
ORDER BY r.id_ruta;

-- Comparar desempeño entre tipos de unidades (bus, metro, tranvía)
WITH estadistica AS (
SELECT t.desc_transporte, h.pasajeros, h.tiempo_viaje, h.retraso
FROM hechos h 
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN ruta r ON u.id_ruta = r.id_ruta
JOIN linea l ON r.id_linea = l.id_linea
JOIN tipo_transporte t ON l.id_tipo_transporte = t.id_tipo_transporte
)
SELECT 'viajes_totales' AS detalle,
SUM(CASE WHEN desc_transporte = 'Autobuses' THEN 1 ELSE 0 END) AS autobuses,
SUM(CASE WHEN desc_transporte = 'Trenes' THEN 1 ELSE 0 END) AS trenes,
SUM(CASE WHEN desc_transporte = 'Tranvías' THEN 1 ELSE 0 END) AS tranvias
FROM estadistica
UNION ALL
SELECT 'retraso_promedio' AS detalle,
ROUND(AVG(CASE WHEN desc_transporte = 'Autobuses' THEN retraso END), 2) AS autobuses,
ROUND(AVG(CASE WHEN desc_transporte = 'Trenes' THEN retraso END), 2) AS trenes,
ROUND(AVG(CASE WHEN desc_transporte = 'Tranvías' THEN retraso END), 2) AS tranvias
FROM estadistica
UNION ALL
SELECT 'tiempo_viaje_promedio' AS detalle,
ROUND(AVG(CASE WHEN desc_transporte = 'Autobuses' THEN tiempo_viaje END), 2) AS autobuses,
ROUND(AVG(CASE WHEN desc_transporte = 'Trenes' THEN tiempo_viaje END), 2) AS trenes,
ROUND(AVG(CASE WHEN desc_transporte = 'Tranvías' THEN tiempo_viaje END), 2) AS tranvias
FROM estadistica
UNION ALL
SELECT 'pasajeros_promedio' AS detalle,
ROUND(AVG(CASE WHEN desc_transporte = 'Autobuses' THEN pasajeros END), 2) AS autobuses,
ROUND(AVG(CASE WHEN desc_transporte = 'Trenes' THEN pasajeros END), 2) AS trenes,
ROUND(AVG(CASE WHEN desc_transporte = 'Tranvías' THEN pasajeros END), 2) AS tranvias
FROM estadistica
UNION ALL
SELECT 'pasajeros_totales' AS detalle,
SUM(CASE WHEN desc_transporte = 'Autobuses' THEN pasajeros END) AS autobuses,
SUM(CASE WHEN desc_transporte = 'Trenes' THEN pasajeros END) AS trenes,
SUM(CASE WHEN desc_transporte = 'Tranvías' THEN pasajeros END) AS tranvias
FROM estadistica;

-- Analizar incidencias reportadas y correlacionarlas con retrasos
WITH estadistica AS (
SELECT i.id_incidencia, i.desc_incidencia, h.retraso
FROM hechos h
JOIN incidencia i ON h.id_incidencia = i.id_incidencia
)
SELECT 'retraso_promedio' AS detalle,
ROUND(AVG(CASE WHEN id_incidencia = 'INC01' THEN retraso END), 2) AS "INC01",
ROUND(AVG(CASE WHEN id_incidencia = 'INC02' THEN retraso END), 2) AS "INC02",
ROUND(AVG(CASE WHEN id_incidencia = 'INC03' THEN retraso END), 2) AS "INC03"
FROM estadistica
UNION ALL
SELECT 'retraso_maximo' AS detalle,
MAX(CASE WHEN id_incidencia = 'INC01' THEN retraso END) AS "INC01",
MAX(CASE WHEN id_incidencia = 'INC02' THEN retraso END) AS "INC02",
MAX(CASE WHEN id_incidencia = 'INC03' THEN retraso END) AS "INC03"
FROM estadistica
UNION ALL
SELECT 'retraso_acumulado' AS detalle,
SUM(CASE WHEN id_incidencia = 'INC01' THEN retraso END) AS "INC01",
SUM(CASE WHEN id_incidencia = 'INC02' THEN retraso END) AS "INC02",
SUM(CASE WHEN id_incidencia = 'INC03' THEN retraso END) AS "INC03"
FROM estadistica
UNION ALL
SELECT 'retrasos_causados' AS detalle,
COUNT(CASE WHEN id_incidencia = 'INC01' THEN retraso END) AS "INC01",
COUNT(CASE WHEN id_incidencia = 'INC02' THEN retraso END) AS "INC02",
COUNT(CASE WHEN id_incidencia = 'INC03' THEN retraso END) AS "INC03"
FROM estadistica;

-- Soportar slicing por conductir, unidad, y tipo de servicio (urbano, expreso)
SELECT s.desc_servicio, c.nombre, u.id_unidad, COUNT(h.id_unidad)
FROM hechos h
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN conductor c ON h.rfc = c.rfc
JOIN servicio s ON h.id_servicio = s.id_servicio
WHERE s.id_servicio = 'UR'
GROUP BY s.desc_servicio, c.nombre, u.id_unidad
ORDER BY s.desc_servicio, c.nombre, u.id_unidadLIMIT 5;
SELECT s.desc_servicio, c.nombre, u.id_unidad, COUNT(h.id_unidad)
FROM hechos h
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN conductor c ON h.rfc = c.rfc
JOIN servicio s ON h.id_servicio = s.id_servicio
WHERE s.id_servicio = 'EX'
GROUP BY s.desc_servicio, c.nombre, u.id_unidad
ORDER BY s.desc_servicio, c.nombre, u.id_unidad
LIMIT 5;

-- ¿Cuántos pasajeros hay en promedio en la línea 2 del metro a las 10:00 a.m.?
SELECT ho.desc_hora, l.id_linea, ROUND(AVG(pasajeros), 2) AS pasajeros_promedio
FROM hechos h
JOIN unidad u ON h.id_unidad = u.id_unidad
JOIN ruta r ON u.id_ruta = r.id_ruta
JOIN linea l ON r.id_linea = l.id_linea
JOIN hora ho ON h.id_hora_llegada = ho.id_hora
WHERE l.id_linea = 'TRL02' AND ho.desc_hora = '10:00'
GROUP BY ho.desc_hora, l.id_linea
ORDER BY ho.desc_hora, l.id_linea;


-- Creación de extensión, server y tabla columnar foránea

CREATE EXTENSION cstore_fdw;
CREATE SERVER cstore_server
FOREIGN DATA WRAPPER cstore_fdw;
CREATE FOREIGN TABLE hechos_columnar (
    id_hora_salida BIGINT,
    id_hora_llegada BIGINT NOT NULL,
    id_hora_llegada_est BIGINT NOT NULL,
    id_unidad CHAR(4),
    id_servicio CHAR(2),
    rfc CHAR(13),
    id_incidencia CHAR(5),
    pasajeros INT NOT NULL,
    retraso INT,
    tiempo_viaje INT
)
SERVER cstore_server 
OPTIONS(compression ‘plgz’, stripe_row_count ‘150000’);
INSERT INTO hechos_columnar SELECT * FROM hechos;


-- Comando necesario para eliminación de la base

DROP DATABASE transporte WITH (FORCE);
