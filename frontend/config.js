/**
 * Configuración de despliegue del frontend.
 *
 * En local apunta al API Gateway de Docker Compose. En AWS, el script
 * scripts/deploy-frontend.sh genera este mismo archivo con la URL pública
 * del manager de Swarm antes de sincronizar a S3. Así el frontend no tiene
 * la URL hardcodeada en el código y la misma aplicación sirve para ambos
 * ambientes.
 */
window.RECETAYA_CONFIG = {
  API_BASE: "http://localhost:8080/api"
};
