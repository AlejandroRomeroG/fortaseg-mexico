# Datos Intermedios

Carpeta reservada para archivos temporales o intermedios que sean demasiado costosos de reconstruir en una sola corrida, pero que no sean datos crudos ni outputs finales.

El pipeline activo actualmente escribe directamente desde `Datos/raw/` hacia `Datos/processed/`, por lo que esta carpeta no contiene tablas activas.
