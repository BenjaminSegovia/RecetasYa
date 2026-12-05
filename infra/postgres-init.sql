-- Se ejecuta una sola vez, cuando el volumen de Postgres está vacío.
-- Un solo contenedor Postgres con cuatro bases lógicas: menos memoria que
-- cuatro contenedores y sigue aislando los datos por microservicio.
CREATE DATABASE auth_db;
CREATE DATABASE receta_db;
CREATE DATABASE inventory_db;
CREATE DATABASE dispensing_db;
